// swift-tools-version: 5.9
import PackageDescription
var targets: [Target] = [.binaryTarget(name: "llama", path: "llama.xcframework")]
for v in ["Dev", "PR", "New"] {
  targets.append(.target(name: "LI\(v)", dependencies: ["llama"]))
  targets.append(.target(name: "App\(v)", dependencies: [.byName(name: "LI\(v)"),
    .product(name: "KeyVoxStyleRewrite", package: "KeyVoxStyleRewrite"),
    .product(name: "KeyVoxLinguistics", package: "KeyVoxLinguistics"),
    .product(name: "KeyVoxVibesAdapters", package: "KeyVoxVibesAdapters")]))
}
targets.append(.target(name: "LIExp", dependencies: ["llama"]))
targets.append(.executableTarget(name: "vibebench", dependencies: ["LIDev","LIPR","LINew","LIExp","AppDev","AppPR","AppNew","llama"], linkerSettings: [.linkedFramework("Metal"), .unsafeFlags(["-Xlinker","-rpath","-Xlinker","@executable_path"])]))
let package = Package(name: "vibebench", defaultLocalization: "en", platforms: [.macOS("15.0")], dependencies: [
  .package(path: "../src-develop/Packages/KeyVoxStyleRewrite"),
  .package(path: "../src-develop/Packages/KeyVoxLinguistics"),
  .package(path: "../src-develop/Packages/KeyVoxVibesAdapters")], targets: targets)
