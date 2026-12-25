// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "portdeck",
    platforms: [
        .macOS("12.0")
    ],
    products: [
        .library(name: "portdeck", targets: ["portdeck"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "portdeck",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ]
        )
    ],
    cxxLanguageStandard: .cxx17
)
