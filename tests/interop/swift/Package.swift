// swift-tools-version:5.9
// Interop program of swift-protobuf for the tests of matlab-protobuf. protoc
// writes the generated code into Sources/Interop/Generated (see ../run.sh).
//
// Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
import PackageDescription

let package = Package(
    name: "Interop",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/apple/swift-protobuf.git", exact: "1.43.0"),
    ],
    targets: [
        .executableTarget(
            name: "Interop",
            dependencies: [.product(name: "SwiftProtobuf", package: "swift-protobuf")]
        ),
    ]
)
