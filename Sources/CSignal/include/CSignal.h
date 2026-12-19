// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.

#ifndef CSIGNAL_H
#define CSIGNAL_H

/// The most listeners one signal can have at once.
#define CSIGNAL_MAX_LISTENERS 16

/// Adds `fd` as a listener for `signo`. The first listener for a signal installs the
/// handler and saves the previous action, which the handler then chains to (unless it
/// was SIG_DFL or SIG_IGN). Returns 0, or an errno value: EINVAL for a bad signal
/// number, ENOSPC when the signal has CSIGNAL_MAX_LISTENERS listeners, or the error
/// from sigaction.
int csignal_add(int signo, int fd);

/// Removes `fd` as a listener for `signo`, then waits until no handler is still running,
/// so the caller may close `fd` afterwards. Does nothing if `fd` was not a listener.
/// The handler stays installed, as in signal-hook-registry.
void csignal_remove(int signo, int fd);

#endif
