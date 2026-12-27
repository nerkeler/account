// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "AccountNative", platforms: [.macOS(.v14)], products: [
    .executable(name: "AccountNative", targets: ["AccountNative"]),
    .executable(name: "AccountBridge", targets: ["AccountBridge"])
], targets: [
    .target(name: "CArgon2", publicHeadersPath: "include", cSettings: [.headerSearchPath("."), .define("ARGON2_NO_THREADS")]),
    .systemLibrary(name: "CSQLite"),
    .target(name: "VaultCore", dependencies: ["CArgon2", "CSQLite"]),
    .executableTarget(name: "AccountNative", dependencies: ["VaultCore"]),
    .executableTarget(name: "AccountBridge", dependencies: []),
    .executableTarget(name: "VaultSelfTest", dependencies: ["VaultCore"], path: "Tests/VaultCoreTests")
])
