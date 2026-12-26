// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "aerospace-sidebar",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "AerospaceSidebar", targets: ["AerospaceSidebar"]),
        .executable(name: "aerospace-sidebar", targets: ["AerospaceSidebarCLI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.8.2"),
        .package(url: "https://github.com/dduan/TOMLDecoder", from: "0.4.5"),
        .package(url: "https://github.com/mattt/swift-toml", from: "2.3.1"),
        .package(url: "https://github.com/nalexn/ViewInspector", from: "0.10.5"),
        .package(url: "https://github.com/jaywcjlove/PermissionFlow", from: "3.1.0"),
        .package(url: "https://github.com/Clipy/Magnet", from: "3.5.0"),
    ],
    targets: [
        .target(name: "SidebarProtocol"),
        .target(
            name: "SidebarKit",
            dependencies: [
                "SidebarProtocol",
                .product(name: "TOMLDecoder", package: "TOMLDecoder"),
                .product(name: "TOML", package: "swift-toml"),
                .product(name: "PermissionFlow", package: "PermissionFlow"),
                .product(name: "Magnet", package: "Magnet"),
            ],
            exclude: ["Settings/AGENTS.md"]
        ),
        .executableTarget(
            name: "AerospaceSidebar",
            dependencies: ["SidebarKit"]
        ),
        .target(
            name: "SidebarCLI",
            dependencies: [
                "SidebarProtocol",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            exclude: ["AGENTS.md"]
        ),
        .executableTarget(
            name: "AerospaceSidebarCLI",
            dependencies: ["SidebarCLI"]
        ),
        // Photographs the interface for glossary/ (Tools/Glossary/scenes.sh); in no product, so no release holds it.
        .executableTarget(
            name: "GlossaryScenes",
            dependencies: ["SidebarKit"],
            path: "Tools/Glossary",
            exclude: ["scenes.sh"]
        ),
        .testTarget(
            name: "SidebarProtocolTests",
            dependencies: ["SidebarProtocol"]
        ),
        .testTarget(
            name: "SidebarKitTests",
            dependencies: [
                "SidebarKit",
                "AerospaceSidebar",
                .product(name: "ViewInspector", package: "ViewInspector"),
            ]
        ),
        .testTarget(
            name: "SidebarCLITests",
            dependencies: [
                "SidebarCLI",
                "AerospaceSidebarCLI",
            ]
        ),
    ]
)
