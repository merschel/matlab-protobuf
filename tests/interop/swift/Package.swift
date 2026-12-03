// swift-tools-version:5.9
// Interop program of swift-protobuf for the tests of matlab-protobuf. protoc
// writes the generated code into Sources/Interop/Generated (see ../run.sh).
import PackageDescription

let package = Package(
    name: "Interop",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/apple/swift-protobuf.git", exact: "1.42.1"),
    ],
    targets: [
        .executableTarget(
            name: "Interop",
            dependencies: [.product(name: "SwiftProtobuf", package: "swift-protobuf")]
        ),
    ]
)
