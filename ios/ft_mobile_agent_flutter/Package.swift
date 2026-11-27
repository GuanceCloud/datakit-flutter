// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "ft_mobile_agent_flutter",
    platforms: [
        .iOS(.v15)
    ],
    products: [
        .library(
            name: "ft-mobile-agent-flutter",
            targets: ["ft_mobile_agent_flutter"]
        )
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        .package(
            url: "https://github.com/GuanceCloud/datakit-ios.git",
            exact: "1.6.10-alpha.1"
        )
    ],
    targets: [
        .target(
            name: "ft_mobile_agent_flutter",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                "ft_mobile_agent_flutter_impl"
            ],
            publicHeadersPath: "include",
            cSettings: [
                .headerSearchPath("include/ft_mobile_agent_flutter")
            ]
        ),
        .target(
            name: "ft_mobile_agent_flutter_impl",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                .product(name: "GuanceSDK", package: "datakit-ios"),
                "ft_mobile_agent_flutter_bridge"
            ]
        ),
        .target(
            name: "ft_mobile_agent_flutter_bridge",
            dependencies: [.product(name: "GuanceSDK", package: "datakit-ios")],
            publicHeadersPath: "include"
        )
    ]
)
