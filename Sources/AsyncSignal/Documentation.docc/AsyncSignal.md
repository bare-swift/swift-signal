# ``AsyncSignal``

POSIX signals as an `AsyncSequence`, translated from the Rust `async-signal` crate.

## Overview

`AsyncSignal` lets async code wait for signals such as `SIGTERM` and `SIGINT`, with no
Foundation and no Dispatch. It is built on swift-net's reactor (RFC-0049).

```swift
import AsyncSignal

let signals = try Signals([.term, .int])
for try await signal in signals {
    print("shutting down on", signal)
    break
}
```

### How it works

The signal handler is written in C, so no Swift code runs in signal context. For each
delivery it writes the signal number to the socket pair of every ``Signals`` value that
listens for that signal, then calls the handler that was installed before, if any.
``Signals/next()`` reads the number from the other end of the pair through the swift-net
reactor.

### Things to know

- Listening for a signal replaces its default action for the whole process, and that stays
  so after the ``Signals`` value is closed. After `Signals([.int])`, Control-C no longer
  ends the program; your code decides what to do.
- `SIGKILL`, `SIGSTOP`, `SIGILL`, `SIGFPE` and `SIGSEGV` cannot be listened for
  (``Signal/isForbidden``).
- The kernel merges repeats of a signal that is already pending, and if signals arrive
  faster than they are read and the socket buffer fills, more are dropped. Treat a signal
  as "this happened at least once".
- `raise` sends a signal to the calling thread. Swift concurrency's worker threads block
  signals, so from async code use `kill(getpid(), signal)` instead.

## Topics

### Listening

- ``Signals``
- ``Signal``

### Errors

- ``SignalError``
