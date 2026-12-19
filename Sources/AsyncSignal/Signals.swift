// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import CSignal
import Net

/// Waits for a set of POSIX signals.
///
/// Each delivered signal is written by a C signal handler to a socket pair, and
/// ``next()`` reads it from the other end through the swift-net reactor.
///
/// ```swift
/// let signals = try Signals([.term, .int])
/// for try await signal in signals {
///     print("received", signal)
///     break
/// }
/// ```
///
/// Listening for a signal replaces its default action for the whole process: after
/// `Signals([.int])`, Control-C no longer ends the program. That stays so after the
/// value is closed, as in `signal-hook-registry`. A handler that was installed before is
/// still called after each delivery.
///
/// If signals arrive faster than they are read and the socket buffer fills, further
/// deliveries are dropped.
public final class Signals: AsyncSequence, Sendable {
    public typealias Element = Signal
    public typealias Failure = SignalError

    private struct State {
        var registered: Set<Signal> = []
        var pending: [UInt8] = []
        var closed = false
    }

    private let reader: UnixStream
    private let writeDescriptor: Int32
    private let state: Lock<State>

    /// Starts listening for `signals`.
    public init(_ signals: some Sequence<Signal>, reactor: Reactor = .shared) throws(SignalError) {
        var fds: [Int32] = [-1, -1]
        #if canImport(Darwin)
        let type = SOCK_STREAM
        #else
        let type = Int32(SOCK_STREAM.rawValue)
        #endif
        guard socketpair(AF_UNIX, type, 0, &fds) == 0 else {
            throw .system(errno: errno, operation: "socketpair")
        }
        let writeFD = fds[1]
        guard Self.configureWriteEnd(writeFD) else {
            let error = errno
            _ = Glue.close(fds[0])
            _ = Glue.close(writeFD)
            throw .system(errno: error, operation: "fcntl")
        }
        do {
            reader = try UnixStream(adopting: fds[0], reactor: reactor)
        } catch {
            _ = Glue.close(writeFD)
            throw .net(error)
        }
        writeDescriptor = writeFD
        state = Lock(State())
        do {
            try add(signals)
        } catch {
            close()
            throw error
        }
    }

    deinit {
        close()
    }

    /// Starts listening for more signals. A signal already listened for is skipped.
    public func add(_ signals: some Sequence<Signal>) throws(SignalError) {
        try state.withLock { (state) throws(SignalError) in
            guard !state.closed else { throw .closed }
            for signal in signals where !state.registered.contains(signal) {
                guard !signal.isForbidden else { throw .forbidden(signal) }
                let result = csignal_add(signal.rawValue, writeDescriptor)
                guard result == 0 else { throw .system(errno: result, operation: "sigaction") }
                state.registered.insert(signal)
            }
        }
    }

    /// Stops listening for `signals`. A signal not listened for is skipped.
    ///
    /// A signal that was delivered before this call may still be returned by ``next()``.
    public func remove(_ signals: some Sequence<Signal>) {
        state.withLock { state in
            for signal in signals where state.registered.remove(signal) != nil {
                csignal_remove(signal.rawValue, writeDescriptor)
            }
        }
    }

    /// The signals currently listened for.
    public var registered: Set<Signal> {
        state.withLock { $0.registered }
    }

    /// Waits for the next signal.
    ///
    /// Throws ``SignalError/closed`` once the value is closed, and
    /// ``SignalError/cancelled`` if the task is cancelled while waiting. A cancelled wait
    /// consumes nothing.
    public func next() async throws(SignalError) -> Signal {
        let size = MemoryLayout<Int32>.size
        while true {
            let decoded: Signal?? = try state.withLock { (state) throws(SignalError) -> Signal?? in
                guard !state.closed else { throw .closed }
                guard state.pending.count >= size else { return nil }
                var number: Int32 = 0
                withUnsafeMutableBytes(of: &number) { $0.copyBytes(from: state.pending[0..<size]) }
                state.pending.removeFirst(size)
                return .some(Signal(rawValue: number))
            }
            if case .some(.some(let signal)) = decoded { return signal }
            if case .some(.none) = decoded { continue }  // not a known signal number

            let bytes: [UInt8]
            do {
                bytes = try await reader.read(maxLength: 64 * size).array
            } catch .closed {
                throw .closed
            } catch .cancelled {
                throw .cancelled
            } catch {
                throw .net(error)
            }
            if bytes.isEmpty { throw .closed }
            state.withLock { $0.pending.append(contentsOf: bytes) }
        }
    }

    /// Stops listening for every signal and wakes a waiting ``next()`` with
    /// ``SignalError/closed``. Calling it again does nothing.
    public func close() {
        let wasOpen = state.withLock { state in
            guard !state.closed else { return false }
            state.closed = true
            for signal in state.registered {
                csignal_remove(signal.rawValue, writeDescriptor)
            }
            state.registered = []
            return true
        }
        guard wasOpen else { return }
        _ = Glue.close(writeDescriptor)
        reader.close()
    }

    public func makeAsyncIterator() -> Iterator {
        Iterator(signals: self)
    }

    /// Iterates over delivered signals. The sequence ends when the ``Signals`` value is
    /// closed.
    public struct Iterator: AsyncIteratorProtocol {
        public typealias Element = Signal
        public typealias Failure = SignalError

        let signals: Signals

        public mutating func next() async throws(SignalError) -> Signal? {
            do {
                return try await signals.next()
            } catch .closed {
                return nil
            }
        }

        public mutating func next(isolation actor: isolated (any Actor)?) async throws(SignalError) -> Signal? {
            do {
                return try await signals.next()
            } catch .closed {
                return nil
            }
        }
    }

    private static func configureWriteEnd(_ fd: Int32) -> Bool {
        guard fcntl(fd, F_SETFD, FD_CLOEXEC) == 0 else { return false }
        let flags = fcntl(fd, F_GETFL)
        guard flags >= 0, fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0 else { return false }
        #if canImport(Darwin)
        var one: Int32 = 1
        guard setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size)) == 0 else {
            return false
        }
        #endif
        return true
    }
}

/// `close` without clashing with ``Signals/close()``.
enum Glue {
    static func close(_ fd: Int32) -> Int32 {
        #if canImport(Darwin)
        Darwin.close(fd)
        #else
        Glibc.close(fd)
        #endif
    }
}
