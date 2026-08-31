// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "BooksAndMe",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "BooksAndMe",
            targets: ["BooksAndMeApp"]
        )
    ],
    targets: [
        .executableTarget(
            name: "BooksAndMeApp"
        ),
        .testTarget(
            name: "BooksAndMeAppTests",
            dependencies: ["BooksAndMeApp"]
        )
    ]
)
