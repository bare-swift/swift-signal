// swift-tools-version: 6.4
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.

import PackageDescription

let package = Package(
    name: "swift-signal",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "AsyncSignal", targets: ["AsyncSignal"])
    ],
    dependencies: [
        .package(url: "https://github.com/bare-swift/swift-net.git", from: "0.3.0"),
        .package(url: "https://github.com/swiftlang/swift-docc-plugin.git", from: "1.4.0")
    ],
    targets: [
        // The signal handler and its listener table. It is C so that no Swift code
        // (allocation, reference counting, exclusivity checks) runs in signal context.
        .target(name: "CSignal"),
        .target(
            name: "AsyncSignal",
            dependencies: [
                "CSignal",
                .product(name: "Net", package: "swift-net")
            ]
        ),
        .testTarget(
            name: "AsyncSignalTests",
            dependencies: ["AsyncSignal"]
        )
    ]
)
