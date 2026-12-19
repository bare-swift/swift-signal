// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import AsyncSignal
import Synchronization
import Testing

/// Every test raises process-wide signals, so they run one at a time.
@Suite(.serialized) struct SignalTests {
    // MARK: Ported from async-signal 0.2.15 tests/sigint.rs

    @Test func sigint() async throws {
        let signals = try Signals([.int])
        defer { signals.close() }
        try await expectNothingPending(signals)
        send(SIGINT)
        #expect(try await signals.next() == .int)
    }

    // MARK: Ported from async-signal 0.2.15 tests/unix_signals.rs

    @Test func endurance() async throws {
        let userSignals: [Signal] = [.usr1, .usr2]
        let signals = try Signals(userSignals)
        defer { signals.close() }
        for index in 0..<100_000 {
            let signal = userSignals[index % 2]
            send(signal.rawValue)
            let received = try await signals.next()
            if received != signal {
                Issue.record("iteration \(index): expected \(signal), got \(received)")
                return
            }
        }
    }

    @Test func distanced() async throws {
        let signals = try Signals([.alarm])
        defer { signals.close() }
        // As upstream, a second thread raises the signal. `raise` there runs the handler
        // before it returns, so no two deliveries coalesce.
        let raiser = DedicatedThread {
            var rng = SystemRandomNumberGenerator()
            for _ in 0..<1_000 {
                raise(SIGALRM)
                if Bool.random(using: &rng) {
                    usleep(UInt32.random(in: 1_000..<5_000, using: &rng))
                }
            }
        }
        for _ in 0..<1_000 {
            #expect(try await signals.next() == .alarm)
        }
        raiser.join()
        try await expectNothingPending(signals)
    }

    // MARK: Added tests (RFC-0049 S2)

    @Test func forbiddenSignalsThrow() throws {
        for signal in Signal.allCases where signal.isForbidden {
            #expect(throws: SignalError.forbidden(signal)) { try Signals([signal]) }
        }
        #expect(Signal.allCases.filter(\.isForbidden) == [.ill, .fpe, .kill, .segv, .stop])
    }

    @Test func twoListenersBothReceive() async throws {
        let a = try Signals([.usr1])
        let b = try Signals([.usr1])
        defer { a.close(); b.close() }
        send(SIGUSR1)
        #expect(try await a.next() == .usr1)
        #expect(try await b.next() == .usr1)
    }

    @Test func removeStopsDelivery() async throws {
        let signals = try Signals([.usr1, .usr2])
        defer { signals.close() }
        signals.remove([.usr1])
        #expect(signals.registered == [.usr2])
        // .usr1 keeps our handler installed (as upstream), so raising it is harmless.
        send(SIGUSR1)
        send(SIGUSR2)
        #expect(try await signals.next() == .usr2)
        try await expectNothingPending(signals)
    }

    @Test func addingTwiceIsANoOp() async throws {
        let signals = try Signals([.usr2])
        defer { signals.close() }
        try signals.add([.usr2, .usr2])
        send(SIGUSR2)
        #expect(try await signals.next() == .usr2)
        try await expectNothingPending(signals)
    }

    @Test func previousHandlerStillRuns() async throws {
        var action = sigaction()
        #if canImport(Darwin)
        action.__sigaction_u.__sa_handler = { _ in winchCount.add(1, ordering: .relaxed) }
        #else
        action.__sigaction_handler.sa_handler = { _ in winchCount.add(1, ordering: .relaxed) }
        #endif
        sigemptyset(&action.sa_mask)
        #expect(sigaction(SIGWINCH, &action, nil) == 0)

        let signals = try Signals([.winch])
        defer { signals.close() }
        let before = winchCount.load(ordering: .relaxed)
        send(SIGWINCH)
        #expect(try await signals.next() == .winch)
        // The previous handler runs right after the write, on the signalled thread.
        for _ in 0..<100 where winchCount.load(ordering: .relaxed) == before {
            try await Task.sleep(for: .milliseconds(1))
        }
        #expect(winchCount.load(ordering: .relaxed) == before + 1)
    }

    @Test func closeWakesWaiter() async throws {
        let signals = try Signals([.hup])
        let waiter = Task { try await signals.next() }
        try await Task.sleep(for: .milliseconds(20))
        signals.close()
        await #expect(throws: SignalError.closed) { try await waiter.value }
        await #expect(throws: SignalError.closed) { try await signals.next() }
        #expect(throws: SignalError.closed) { try signals.add([.usr1]) }
        signals.close()
    }

    @Test func cancelledWaitLeavesSignalsUsable() async throws {
        let signals = try Signals([.usr1])
        defer { signals.close() }
        let waiter = Task { try await signals.next() }
        try await Task.sleep(for: .milliseconds(20))
        waiter.cancel()
        await #expect(throws: SignalError.cancelled) { try await waiter.value }
        send(SIGUSR1)
        #expect(try await signals.next() == .usr1)
    }

    @Test func iterationEndsOnClose() async throws {
        let signals = try Signals([.usr2])
        send(SIGUSR2)
        var received: [Signal] = []
        for try await signal in signals {
            received.append(signal)
            if received.count == 2 { signals.close() } else { send(SIGUSR2) }
        }
        #expect(received == [.usr2, .usr2])
    }

    @Test func rawValuesMatchThePlatform() {
        #expect(Signal.term.rawValue == SIGTERM)
        #expect(Signal(rawValue: SIGINT) == .int)
        #expect(Signal(rawValue: 0) == nil)
        #expect(Set(Signal.allCases.map(\.rawValue)).count == Signal.allCases.count)
        #expect(Signal.term.description == "SIGTERM")
    }
}

let winchCount = Atomic<Int>(0)

/// Sends `signal` to this process.
///
/// Upstream's tests call `raise`, which targets the calling thread. Swift concurrency runs
/// tests on worker threads that block every signal, so a raised signal would stay pending
/// there forever. `kill(getpid(), …)` targets the process, and the kernel delivers it to a
/// thread that does not block it.
/// Standard signals sent this way coalesce while pending, so tests send one, then wait
/// for it, before sending the next.
func send(_ signal: Int32) {
    kill(getpid(), signal)
}

/// A plain pthread with every signal unblocked, for `raise` to be synchronous on it.
final class DedicatedThread: @unchecked Sendable {
    private let body: () -> Void
    #if canImport(Darwin)
    private var thread: pthread_t?
    #else
    private var thread = pthread_t()
    #endif

    init(_ body: @escaping () -> Void) {
        self.body = body
        let context = Unmanaged.passRetained(self).toOpaque()
        let result = pthread_create(&thread, nil, { context in
            // The parameter is optional on Linux and not on Darwin.
            let raw: UnsafeMutableRawPointer? = context
            let me = Unmanaged<DedicatedThread>.fromOpaque(raw!).takeRetainedValue()
            var all = sigset_t()
            sigfillset(&all)
            pthread_sigmask(SIG_UNBLOCK, &all, nil)
            me.body()
            return nil
        }, context)
        precondition(result == 0, "pthread_create failed")
    }

    func join() {
        #if canImport(Darwin)
        pthread_join(thread!, nil)
        #else
        pthread_join(thread, nil)
        #endif
    }
}

/// Checks that no signal is waiting, by cancelling a `next()` after a short wait.
func expectNothingPending(_ signals: Signals) async throws {
    let probe = Task { try await signals.next() }
    try await Task.sleep(for: .milliseconds(30))
    probe.cancel()
    await #expect(throws: SignalError.cancelled) { try await probe.value }
}
