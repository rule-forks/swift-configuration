// swift-tools-version: 6.4

import PackageDescription
let package = Package(
    name: "swift-configuration",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "Configuration", targets: ["Configuration"]),
        .library(name: "ConfigurationTesting", targets: ["ConfigurationTesting"]),
    ],
    traits: [
        .trait(name: "Logging", description: "Adds support for swift-log integration."),
        .trait(name: "JSON", description: "Adds support for parsing JSON configuration files."),
        .trait(
            name: "Reloading",
            description: "Adds support for reloading built-in provider variants, such as ReloadingFileProvider.",
            enabledTraits: ["Logging"]
        ),
        .trait(name: "CommandLineArguments", description: "Adds support for parsing command line arguments."),
        .trait(name: "YAML", description: "Adds support for parsing YAML configuration files."),
        .trait(name: "PropertyList", description: "Adds support for parsing property list configuration files."),
        .default(enabledTraits: ["JSON"]),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/byte", branch: "main"),
        .package(url: "https://github.com/rule-codes/buffer", branch: "main", traits: ["Ring", "Sharing"]),
        .package(url: "https://github.com/rule-codes/deque", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-4648", branch: "main"),
        .package(url: "https://github.com/rule-codes/json", branch: "main"),
        .package(url: "https://github.com/rule-codes/link", branch: "main"),
        .package(url: "https://github.com/rule-codes/memory", branch: "main"),
        .package(url: "https://github.com/rule-codes/plist", branch: "main"),
        .package(url: "https://github.com/rule-codes/storage", branch: "main"),
        .package(url: "https://github.com/rule-codes/store", branch: "main"),
        .package(url: "https://github.com/rule-forks/jpsim-Yams", branch: "main"),
        .package(url: "https://github.com/rule-forks/swift-async-algorithms", branch: "main"),
        .package(url: "https://github.com/rule-forks/swift-log", branch: "main"),
        .package(url: "https://github.com/rule-forks/swift-metrics", branch: "main"),
        .package(url: "https://github.com/rule-forks/swift-server-swift-service-lifecycle", branch: "main"),
        .package(url: "https://github.com/rule-forks/swift-system", branch: "main"),
    ],
    targets: [

        // Configuration library
        .target(
            name: "Configuration",
            dependencies: [
                .product(
                    name: "SystemPackage",
                    package: "swift-system"
                ),
                .product(
                    name: "AsyncAlgorithms",
                    package: "swift-async-algorithms",
                    condition: .when(traits: ["Reloading"])
                ),
                .product(name: "Deque", package: "deque"),
                .product(name: "Byte", package: "byte"),
                .product(name: "IETF RFC 4648", package: "ietf-rfc-4648"),
                .product(name: "JSON", package: "json", condition: .when(traits: ["JSON"])),
                .product(name: "Link", package: "link"),
                .product(name: "Buffer", package: "buffer"),
                .product(name: "Buffer Ring", package: "buffer"),
                .product(name: "Buffer Sharing", package: "buffer"),
                .product(name: "Memory", package: "memory"),
                .product(name: "Plist", package: "plist", condition: .when(traits: ["PropertyList"])),
                .product(name: "Storage", package: "storage"),
                .product(name: "Store", package: "store"),
                .product(
                    name: "Logging",
                    package: "swift-log",
                    condition: .when(traits: ["Logging"])
                ),
                .product(
                    name: "Metrics",
                    package: "swift-metrics",
                    condition: .when(traits: ["Reloading"])
                ),
                .product(
                    name: "ServiceLifecycle",
                    package: "swift-server-swift-service-lifecycle",
                    condition: .when(traits: ["Reloading"])
                ),
                .product(
                    name: "UnixSignals",
                    package: "swift-server-swift-service-lifecycle",
                    condition: .when(traits: ["Reloading"])
                ),
                .product(
                    name: "Yams",
                    package: "jpsim-Yams",
                    condition: .when(traits: ["YAML"])
                ),
            ],
            exclude: [
                "ConfigReader+methods.swift.gyb",
                "ConfigSnapshotReader+methods.swift.gyb",
            ]
        ),

        // Unit tests
        .testTarget(
            name: "ConfigurationTests",
            dependencies: [
                .target(name: "Configuration"),
                .target(name: "ConfigurationTestingInternal"),
                .target(name: "ConfigurationTesting"),
                .product(name: "AsyncAlgorithms", package: "swift-async-algorithms"),
                .product(
                    name: "MetricsTestKit",
                    package: "swift-metrics",
                    condition: .when(traits: ["Reloading"])
                ),
            ],
            exclude: [
                "ConfigReaderTests/ConfigReaderMethodTestsGet1.swift.gyb",
                "ConfigReaderTests/ConfigReaderMethodTestsGet2.swift.gyb",
                "ConfigReaderTests/ConfigReaderMethodTestsGet3.swift.gyb",
                "ConfigReaderTests/ConfigReaderMethodTestsGet4.swift.gyb",
                "ConfigReaderTests/ConfigReaderMethodTestsGet5.swift.gyb",
                "ConfigReaderTests/ConfigReaderMethodTestsFetch1.swift.gyb",
                "ConfigReaderTests/ConfigReaderMethodTestsFetch2.swift.gyb",
                "ConfigReaderTests/ConfigReaderMethodTestsFetch3.swift.gyb",
                "ConfigReaderTests/ConfigReaderMethodTestsFetch4.swift.gyb",
                "ConfigReaderTests/ConfigReaderMethodTestsFetch5.swift.gyb",
                "ConfigReaderTests/ConfigReaderMethodTestsWatch1.swift.gyb",
                "ConfigReaderTests/ConfigReaderMethodTestsWatch2.swift.gyb",
                "ConfigReaderTests/ConfigReaderMethodTestsWatch3.swift.gyb",
                "ConfigReaderTests/ConfigReaderMethodTestsWatch4.swift.gyb",
                "ConfigReaderTests/ConfigReaderMethodTestsWatch5.swift.gyb",
                "ConfigReaderTests/ConfigSnapshotReaderMethodTestsGet1.swift.gyb",
                "ConfigReaderTests/ConfigSnapshotReaderMethodTestsGet2.swift.gyb",
                "ConfigReaderTests/ConfigSnapshotReaderMethodTestsGet3.swift.gyb",
            ]
        ),

        // Testing (a public library)
        .target(
            name: "ConfigurationTesting",
            dependencies: [
                .target(name: "Configuration"),
                .target(name: "ConfigurationTestingInternal"),
            ]
        ),

        // Internals
        .target(
            name: "ConfigurationTestingInternal",
            dependencies: [
                .target(name: "Configuration"),
                .product(name: "ServiceLifecycle", package: "swift-server-swift-service-lifecycle"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets {
    var settings = target.swiftSettings ?? []

    // Require `any` for existential types.
    settings.append(.enableUpcomingFeature("ExistentialAny"))

    // https://github.com/swiftlang/swift-evolution/blob/main/proposals/0444-member-import-visibility.md
    settings.append(.enableUpcomingFeature("MemberImportVisibility"))

    // https://github.com/swiftlang/swift-evolution/blob/main/proposals/0409-access-level-on-imports.md
    settings.append(.enableUpcomingFeature("InternalImportsByDefault"))

    // https://docs.swift.org/compiler/documentation/diagnostics/nonisolated-nonsending-by-default/
    settings.append(.enableUpcomingFeature("NonisolatedNonsendingByDefault"))

    settings.append(
        .enableExperimentalFeature(
            "AvailabilityMacro=Configuration 1.0:macOS 15.0, iOS 18.0, watchOS 11.0, tvOS 18.0, visionOS 2.0"
        )
    )

    target.swiftSettings = settings
}
