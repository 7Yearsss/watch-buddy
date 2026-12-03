// swift-tools-version: 5.7
// Vendored copy of Pow 1.0.6 (https://github.com/EmergeTools/Pow, MIT, see LICENSE). Only change: the
// preview-only dependency on SnapshotPreviews-iOS is removed, because the version upstream pins (0.10.21) no longer
// resolves after that repository moved to getsentry/SnapshotPreviews. Replace with the upstream package once fixed.
import PackageDescription

let package = Package(
    name: "Pow",
    platforms: [.iOS(.v15), .macOS(.v12), .macCatalyst(.v15), .tvOS(.v15)],
    products: [.library(name: "Pow", targets: ["Pow"])],
    targets: [.target(name: "Pow", resources: [.process("Assets.xcassets")])],
    swiftLanguageVersions: [.v5]
)
