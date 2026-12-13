// swift-tools-version:5.9
import PackageDescription

let version = "1.16.1"
// checksums are updated automatically by ./faiss.sh build
let checksum = "0f164fba8eaeed0bbf9bfc59f2b43ec0424250dac0499d42cd8eba1b9541be36"
let checksum_c = "d6d7052f02d8f2a22b1b844f84918f8a98e8a0006432b9181e90805408f858d6"

let package = Package(
    name: "FAISS",
    platforms: [
        .macOS(.v12),
        .iOS(.v15),
        .tvOS(.v15),
        .watchOS(.v9),
        .visionOS(.v1)
    ],
    products: [
        .library(
            name: "FAISS",
            targets: ["FAISS"]),
        .library(
            name: "FAISS_C",
            targets: ["FAISS_C"]),
    ],
    dependencies: [],
    targets: [
        .binaryTarget(
            name: "FAISS",
            url: "https://github.com/DeveloperMindset-com/faiss-mobile/releases/download/v\(version)/faiss.xcframework.zip",
            checksum: checksum
        ),
        .binaryTarget(
            name: "FAISS_C",
            url: "https://github.com/DeveloperMindset-com/faiss-mobile/releases/download/v\(version)/faiss_c.xcframework.zip",
            checksum: checksum_c
        )
    ]
)