// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "Soda",
    defaultLocalization: "zh-Hans",
    platforms: [.iOS("26.0")],
    products: [.executable(name: "Soda", targets: ["Soda"])],
    targets: [.executableTarget(name: "Soda", path: "App")],
    swiftLanguageVersions: [.v5]
)
