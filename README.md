# swift-signal

POSIX signals as an `AsyncSequence` for Swift concurrency. It's translated from the Rust [`async-signal`](https://crates.io/crates/async-signal) crate and built on [swift-net](https://github.com/bare-swift/swift-net). It's Sendable and Foundation-free, and it doesn't use Dispatch.

## Install

```swift
.package(url: "https://github.com/bare-swift/swift-signal.git", from: "0.1.0")
```

```swift
.product(name: "AsyncSignal", package: "swift-signal")
```

## Use

```swift
import AsyncSignal

// Graceful shutdown: wait for SIGTERM or Control-C.
let signals = try Signals([.term, .int])
for try await signal in signals {
    print("received \(signal), shutting down")
    break
}
```

- `Signals` listens for a set of signals. `add` and `remove` change the set, and `close()` (or deinit) stops listening and ends iteration.
- `next()` waits for one signal. Cancelling the waiting task throws `SignalError.cancelled` and leaves the `Signals` value usable.
- Several `Signals` values may listen for the same signal; each receives every delivery.
- A handler that was installed before (by another library, say) is still called.

## Things to know

- **Default actions are replaced.** Listening for a signal replaces its default action for the whole process, and that stays so after `close()`. This matches `signal-hook-registry`.
- **Forbidden signals.** `SIGKILL`, `SIGSTOP`, `SIGILL`, `SIGFPE` and `SIGSEGV` throw `SignalError.forbidden`.
- **Signals can merge.** The kernel merges repeats of a pending signal, and a full socket buffer drops deliveries. A received signal means "at least once".
- **Use `kill(getpid(), …)` from async code.** `raise` targets the calling thread, and Swift concurrency's worker threads block signals.

## How it works

The handler is a small C target (`CSignal`), so no Swift code (allocation, reference counting, exclusivity checks) runs in signal context. It writes the signal number to each listener's socket pair and then chains to the previous handler. `Signals.next()` reads from the other end through swift-net's reactor. See [RFC-0049](https://github.com/bare-swift/bare-swift/blob/main/rfcs/0049-async-signals.md).

## Scope

Unix only (Linux and macOS). The crate's Windows `SIGINT` emulation is out of scope.

## License

Apache 2.0 with LLVM exceptions. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
