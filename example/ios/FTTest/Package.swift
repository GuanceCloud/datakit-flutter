// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "FTTest",
    platforms: [
        .iOS(.v15)
    ],
    products: [
        .library(name: "FTTest", targets: ["FTTest"])
    ],
    dependencies: [
        .package(
            url: "https://github.com/TrueWatchTech/datakit-ios.git",
            exact: "1.6.9"
        )
    ],
    targets: [
        .target(
            name: "FTTest",
            dependencies: [
                .product(name: "TrueWatchSDK", package: "datakit-ios")
            ],
            path: "Classes"
        )
    ]
)
