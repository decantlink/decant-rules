// swift-tools-version: 6.0
import Foundation
import PackageDescription

// Builds against a local decant-core checkout at the version under test; CI passes the one at
// CORE_REF. A path dependency's package identity is its directory name.
guard let corePath = Context.environment["DECANT_CORE_PATH"] else {
  fatalError("set DECANT_CORE_PATH to a decant-core checkout")
}

let package = Package(
  name: "verify-bundle",
  platforms: [.macOS("26.0")],
  dependencies: [.package(path: corePath)],
  targets: [
    .executableTarget(
      name: "verify-bundle",
      dependencies: [
        .product(name: "DecantCore", package: URL(fileURLWithPath: corePath).lastPathComponent),
        .product(name: "DecantCoreFoundation", package: URL(fileURLWithPath: corePath).lastPathComponent),
      ]
    )
  ]
)
