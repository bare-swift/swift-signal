// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif

/// A POSIX signal that ``Signals`` can listen for.
///
/// The raw value is the platform's signal number, so `Signal.term.rawValue` is `SIGTERM`
/// on every platform.
public enum Signal: Sendable, Hashable, CaseIterable, RawRepresentable, CustomStringConvertible {
    /// `SIGHUP`
    case hup
    /// `SIGINT`
    case int
    /// `SIGQUIT`
    case quit
    /// `SIGILL`. Cannot be listened for.
    case ill
    /// `SIGTRAP`
    case trap
    /// `SIGABRT`, also called `SIGIOT`
    case abort
    /// `SIGBUS`
    case bus
    /// `SIGFPE`. Cannot be listened for.
    case fpe
    /// `SIGKILL`. Cannot be listened for.
    case kill
    /// `SIGUSR1`
    case usr1
    /// `SIGSEGV`. Cannot be listened for.
    case segv
    /// `SIGUSR2`
    case usr2
    /// `SIGPIPE`
    case pipe
    /// `SIGALRM`
    case alarm
    /// `SIGTERM`
    case term
    /// `SIGCHLD`
    case child
    /// `SIGCONT`
    case cont
    /// `SIGSTOP`. Cannot be listened for.
    case stop
    /// `SIGTSTP`
    case tstp
    /// `SIGTTIN`
    case ttin
    /// `SIGTTOU`
    case ttou
    /// `SIGURG`
    case urg
    /// `SIGXCPU`
    case xcpu
    /// `SIGXFSZ`
    case xfsz
    /// `SIGVTALRM`
    case vtalarm
    /// `SIGPROF`
    case prof
    /// `SIGWINCH`
    case winch
    /// `SIGIO`, also called `SIGPOLL`
    case io
    /// `SIGSYS`
    case sys

    /// The platform's number for this signal.
    public var rawValue: Int32 {
        switch self {
        case .hup: SIGHUP
        case .int: SIGINT
        case .quit: SIGQUIT
        case .ill: SIGILL
        case .trap: SIGTRAP
        case .abort: SIGABRT
        case .bus: SIGBUS
        case .fpe: SIGFPE
        case .kill: SIGKILL
        case .usr1: SIGUSR1
        case .segv: SIGSEGV
        case .usr2: SIGUSR2
        case .pipe: SIGPIPE
        case .alarm: SIGALRM
        case .term: SIGTERM
        case .child: SIGCHLD
        case .cont: SIGCONT
        case .stop: SIGSTOP
        case .tstp: SIGTSTP
        case .ttin: SIGTTIN
        case .ttou: SIGTTOU
        case .urg: SIGURG
        case .xcpu: SIGXCPU
        case .xfsz: SIGXFSZ
        case .vtalarm: SIGVTALRM
        case .prof: SIGPROF
        case .winch: SIGWINCH
        case .io: SIGIO
        case .sys: SIGSYS
        }
    }

    /// The signal with the platform number `rawValue`, or `nil` if it is not one of these.
    public init?(rawValue: Int32) {
        guard let signal = Self.allCases.first(where: { $0.rawValue == rawValue }) else { return nil }
        self = signal
    }

    /// Whether a handler may be installed for this signal.
    ///
    /// `SIGKILL` and `SIGSTOP` cannot be caught, and returning from a handler for `SIGILL`,
    /// `SIGFPE` or `SIGSEGV` is undefined behaviour. This is `signal-hook-registry`'s
    /// forbidden list.
    public var isForbidden: Bool {
        switch self {
        case .kill, .stop, .ill, .fpe, .segv: true
        default: false
        }
    }

    /// The signal's name, such as `SIGTERM`.
    public var description: String {
        switch self {
        case .hup: "SIGHUP"
        case .int: "SIGINT"
        case .quit: "SIGQUIT"
        case .ill: "SIGILL"
        case .trap: "SIGTRAP"
        case .abort: "SIGABRT"
        case .bus: "SIGBUS"
        case .fpe: "SIGFPE"
        case .kill: "SIGKILL"
        case .usr1: "SIGUSR1"
        case .segv: "SIGSEGV"
        case .usr2: "SIGUSR2"
        case .pipe: "SIGPIPE"
        case .alarm: "SIGALRM"
        case .term: "SIGTERM"
        case .child: "SIGCHLD"
        case .cont: "SIGCONT"
        case .stop: "SIGSTOP"
        case .tstp: "SIGTSTP"
        case .ttin: "SIGTTIN"
        case .ttou: "SIGTTOU"
        case .urg: "SIGURG"
        case .xcpu: "SIGXCPU"
        case .xfsz: "SIGXFSZ"
        case .vtalarm: "SIGVTALRM"
        case .prof: "SIGPROF"
        case .winch: "SIGWINCH"
        case .io: "SIGIO"
        case .sys: "SIGSYS"
        }
    }
}
