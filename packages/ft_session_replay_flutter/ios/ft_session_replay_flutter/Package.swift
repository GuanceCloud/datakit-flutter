// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "ft_session_replay_flutter",
    platforms: [
        .iOS(.v15)
    ],
    products: [
        .library(
            name: "ft-session-replay-flutter",
            targets: ["ft_session_replay_flutter"]
        )
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        .package(
            url: "https://github.com/TrueWatchTech/datakit-ios.git",
            exact: "1.6.9"
        )
    ],
    targets: [
        .target(
            name: "ft_session_replay_flutter",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                "ft_session_replay_flutter_bridge"
            ]
        ),
        .target(
            name: "ft_session_replay_flutter_bridge",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                .product(name: "TrueWatchSDK", package: "datakit-ios"),
                .product(name: "TrueWatchSessionReplay", package: "datakit-ios")
            ],
            publicHeadersPath: "include",
            cSettings: [
                .headerSearchPath("include/ft_session_replay_flutter_bridge")
            ]
        )
    ]
)
