# swift-configuration

Building this package gives a work under the AGPL 3.0 (`LICENSE`) or under rule.codes' commercial licence, sold at https://rule.codes.

A fork of `apple/swift-configuration`. Not affiliated with `apple`.

The API of Apple's [swift-configuration](https://github.com/apple/swift-configuration) 1.6.0, over rule.codes' packages. Code written against Apple's library builds against this one when its manifest changes the lines below. The modules are still `Configuration` and `ConfigurationTesting`, and Apple's tests pass against it, unchanged.

## What gives what

| Apple's library uses | What gives it here |
|---|---|
| Yams for YAML files | the fork [jpsim-Yams](https://github.com/rule-forks/jpsim-Yams) |
| `DequeModule` of swift-collections | rule.codes' [deque](https://github.com/rule-codes/deque) |
| swift-system, swift-log, swift-metrics, swift-service-lifecycle, swift-async-algorithms | the forks of them in rule-forks |

The reader, its keys and values, the providers and the access reporters are Apple's code: they are this library's own model. JSON files, property lists, dotenv files, command line arguments and Base64 are still read as Apple's library reads them, with Foundation and Apple's code; rule.codes' parsers are not under them yet.

## Use it

```swift
// Apple's package
.package(url: "https://github.com/apple/swift-configuration", from: "1.6.0")
.product(name: "Configuration", package: "swift-configuration")

// This fork
.package(url: "https://github.com/rule-forks/swift-configuration", branch: "main")
.product(name: "Configuration", package: "swift-configuration")
```

On Apple platforms the manifest also declares at least version 27 for each platform it builds for, because this package does:

```swift
platforms: [.macOS("27.0"), .iOS("27.0")]
```

The `package:` name stays, because SwiftPM names a package by the last part of its URL. A scratch package on Linux with Swift 6.4.4 proved these lines on 25 December 2026. Where another dependency still takes Apple's package, the root package needs a SwiftPM mirror from Apple's address to this one; that case is not proven yet.

The traits are Apple's: `JSON` (on by default), `Logging`, `Reloading`, `CommandLineArguments`, `YAML` and `PropertyList`.

Name the branch `main`: there are no version tags until rule.codes' packages have theirs.

## What is kept from Apple's

- `Sources/Configuration`: the reader, providers, keys, access reporters and parsers are this library's own model; rule.codes' parsers are not under them yet.
- `Sources/ConfigurationTesting`: the tests of a provider are part of that model.
- `Sources/ConfigurationTestingInternal`: support for Apple's own tests.

## License

This package's own code is under AGPL 3.0 only, in `LICENSE`. rule.codes sells a commercial licence for it at https://rule.codes. The names, tests, documentation and the code marked above as Apple's are Apple's and the SwiftConfiguration project authors', under the Apache 2.0 licence in `LICENSE-APACHE`, with their notice in `NOTICE`. Each file that comes from the upstream keeps its header, and a changed one says so.
