// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.
//
// The handler only calls async-signal-safe functions (write, and the previous handler),
// and only reads the table with atomic loads. Registration takes a mutex; the handler
// never does.

#include "CSignal.h"

#include <errno.h>
#include <pthread.h>
#include <sched.h>
#include <signal.h>
#include <stdatomic.h>
#include <string.h>
#include <unistd.h>

#define CSIGNAL_TABLE_SIZE 65

static _Atomic int listeners[CSIGNAL_TABLE_SIZE][CSIGNAL_MAX_LISTENERS];
static struct sigaction previous[CSIGNAL_TABLE_SIZE];
static int installed[CSIGNAL_TABLE_SIZE];
static int initialized;
static _Atomic int running;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;

static void handler(int signo, siginfo_t *info, void *context) {
    atomic_fetch_add(&running, 1);
    int saved = errno;
    if (signo > 0 && signo < CSIGNAL_TABLE_SIZE) {
        int number = signo;
        for (int slot = 0; slot < CSIGNAL_MAX_LISTENERS; slot++) {
            int fd = atomic_load(&listeners[signo][slot]);
            if (fd >= 0) {
                ssize_t ignored = write(fd, &number, sizeof number);
                (void)ignored;
            }
        }
        // `previous` is written once, before this handler is installed, and never again.
        struct sigaction *prior = &previous[signo];
        if (prior->sa_flags & SA_SIGINFO) {
            if (prior->sa_sigaction != NULL) prior->sa_sigaction(signo, info, context);
        } else if (prior->sa_handler != SIG_DFL && prior->sa_handler != SIG_IGN
                   && prior->sa_handler != NULL) {
            prior->sa_handler(signo);
        }
    }
    errno = saved;
    atomic_fetch_sub(&running, 1);
}

static void initialize_locked(void) {
    if (initialized) return;
    for (int signo = 0; signo < CSIGNAL_TABLE_SIZE; signo++) {
        for (int slot = 0; slot < CSIGNAL_MAX_LISTENERS; slot++) {
            atomic_init(&listeners[signo][slot], -1);
        }
    }
    initialized = 1;
}

int csignal_add(int signo, int fd) {
    if (signo <= 0 || signo >= CSIGNAL_TABLE_SIZE || fd < 0) return EINVAL;
    pthread_mutex_lock(&lock);
    initialize_locked();
    int free_slot = -1;
    for (int slot = 0; slot < CSIGNAL_MAX_LISTENERS; slot++) {
        int current = atomic_load(&listeners[signo][slot]);
        if (current == fd) {
            pthread_mutex_unlock(&lock);
            return 0;
        }
        if (current < 0 && free_slot < 0) free_slot = slot;
    }
    if (free_slot < 0) {
        pthread_mutex_unlock(&lock);
        return ENOSPC;
    }
    // Publish the listener before the handler can run, so the first signal is not lost.
    atomic_store(&listeners[signo][free_slot], fd);
    if (!installed[signo]) {
        struct sigaction action;
        memset(&action, 0, sizeof action);
        action.sa_sigaction = handler;
        action.sa_flags = SA_SIGINFO | SA_RESTART;
        sigemptyset(&action.sa_mask);
        // Read the previous action first, so it is complete before the handler can run.
        if (sigaction(signo, NULL, &previous[signo]) != 0
            || sigaction(signo, &action, NULL) != 0) {
            int error = errno;
            atomic_store(&listeners[signo][free_slot], -1);
            pthread_mutex_unlock(&lock);
            return error;
        }
        installed[signo] = 1;
    }
    pthread_mutex_unlock(&lock);
    return 0;
}

void csignal_remove(int signo, int fd) {
    if (signo <= 0 || signo >= CSIGNAL_TABLE_SIZE || fd < 0) return;
    pthread_mutex_lock(&lock);
    if (initialized) {
        for (int slot = 0; slot < CSIGNAL_MAX_LISTENERS; slot++) {
            if (atomic_load(&listeners[signo][slot]) == fd) {
                atomic_store(&listeners[signo][slot], -1);
            }
        }
    }
    pthread_mutex_unlock(&lock);
    // A handler that loaded `fd` before the store above may still be writing to it.
    while (atomic_load(&running) > 0) sched_yield();
}
