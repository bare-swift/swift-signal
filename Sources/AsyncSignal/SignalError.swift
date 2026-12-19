// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.

import Net

/// An error from ``Signals``.
///
/// This enum is not frozen: new cases may be added in a minor release, so a `switch` over
/// it needs a `default:` case.
public enum SignalError: Error, Sendable, Equatable {
    /// The signal cannot be listened for. See ``Signal/isForbidden``.
    case forbidden(Signal)
    /// A system call failed.
    case system(errno: Int32, operation: String)
    /// The underlying socket failed.
    case net(NetError)
    /// The ``Signals`` value was closed.
    case closed
    /// The waiting task was cancelled. The ``Signals`` value is still usable.
    case cancelled
}
