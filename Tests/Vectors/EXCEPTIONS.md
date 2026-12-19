# Test-parity exceptions

Per [RFC-0002](https://github.com/bare-swift/bare-swift/blob/main/rfcs/0002-test-parity-policy.md), this file records how the tests differ from upstream.

## Source: `async-signal` 0.2.15 (smol-rs/async-signal)

All three tests are ported in `SignalTests.swift`: `test_sigint` (`sigint.rs`), and `endurance` and `distanced` (`unix_signals.rs`).

Differences:
- **How signals are sent.** Upstream calls `raise`, which targets the calling thread and runs the handler before returning. Swift concurrency runs tests on worker threads that block every signal, so a `raise` there stays pending forever. `sigint` and `endurance` send with `kill(getpid(), …)` instead, and wait for each signal before sending the next, because the kernel merges a signal that is already pending. `distanced` keeps `raise`, on a dedicated pthread with signals unblocked, as upstream uses a second thread.
- **`poll_once` is none.** Upstream checks that `next()` is not ready before raising. The port checks that nothing is pending with a short wait that is then cancelled (`expectNothingPending`), at the start of `sigint` and the end of `distanced`. `endurance` does not repeat it 100,000 times.
- **`distanced` sleeps** with `usleep` for 1–4 ms on a coin flip, where upstream uses `async_io::Timer` and `fastrand`.
- All tests are in one serialized suite, because signals are process-wide.

Not ported:
- **Windows.** `channel.rs` and `windows_registry.rs` emulate `SIGINT` on Windows, which is out of scope.

## Source: `signal-hook-registry` 1.4.9

Its behaviour is ported in `CSignal`, not its tests, which exercise its internal half-lock and `register_sigaction` API that this package does not expose. The rules it sets are covered by added tests below.

## Added tests (RFC-0049 S2)

- `forbiddenSignalsThrow`: the forbidden list matches `signal-hook-registry`'s `FORBIDDEN`.
- `twoListenersBothReceive`, `removeStopsDelivery`, `addingTwiceIsANoOp`.
- `previousHandlerStillRuns`: a handler installed before is chained to.
- `closeWakesWaiter`, `cancelledWaitLeavesSignalsUsable`, `iterationEndsOnClose`.
- `rawValuesMatchThePlatform`.
