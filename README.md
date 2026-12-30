# swift-configuration

A fork of [apple/swift-configuration](https://github.com/apple/swift-configuration) 1.6.0: its API over rule.codes' packages. Not affiliated with apple.

The original is the work of apple, under the Apache 2.0 licence, and is available at the link above. Its code in this fork keeps that licence and its notice (`LICENSE-APACHE` and `NOTICE`). rule.codes' own code is under the AGPL 3.0 only, so the package as a whole is under the AGPL 3.0 (`LICENSE`), or under the [commercial licence](https://rule.codes/licence), which is not on sale yet.

The API of Apple's [swift-configuration](https://github.com/apple/swift-configuration) 1.6.0, over rule.codes' packages. Code written against Apple's library builds against this one when its manifest changes the lines below. The modules are still `Configuration` and `ConfigurationTesting`, and Apple's tests pass against it, unchanged.

## What gives what

| Apple's library uses | What gives it here |
|---|---|
| Yams for YAML files | the fork [jpsim-Yams](https://github.com/rule-forks/jpsim-Yams) |
| `DequeModule` of swift-collections | rule.codes' [deque](https://github.com/rule-codes/deque) |
| swift-system, swift-log, swift-metrics, swift-service-lifecycle, swift-async-algorithms | the forks of them in rule-forks |
| `JSONSerialization` for JSON files | rule.codes' [json](https://github.com/rule-codes/json) |
| `PropertyListSerialization` for property lists | rule.codes' [plist](https://github.com/rule-codes/plist) |
| Foundation's Base64 | rule.codes' [ietf-rfc-4648](https://github.com/rule-codes/ietf-rfc-4648) |

The reader, its keys and values, the providers and the access reporters are Apple's code: they are this library's own model. Dotenv files and command line arguments are still read as Apple's library reads them, with Foundation and Apple's code.

`Tests/Same Input` gives Apple's library and this one the same generated JSON files, property lists and Base64 texts, and compares what they read.

## What differs from apple/swift-configuration

- input `another encoding`: a JSON file in UTF-16 or UTF-32 is refused. RFC 8259 section 8.1 requires UTF-8. A UTF-8 byte order mark is still ignored.
- input `a trailing comma`: a JSON object or array with a comma before its end is refused, as RFC 8259 sections 4 and 5 give no such form.
- input `padding out of place`: Base64 with `=` where RFC 4648 section 4 puts none, such as `AQID=` or `AB=C`, is refused, as text and as a string of a file read for bytes.
- input `a number no Double holds`: a JSON number is rounded to the nearest `Double`, where Foundation gives the one beside it for some long numbers, such as `0.1000000000000000055511151231257827`. A file with a number too large for a `Double`, such as `1e400`, is refused, as RFC 8259 section 6 allows, also where a later member of the same name replaces it. Foundation on Linux reads that file.
- input `a CR LF line break`: a property list in XML reads a CR LF line break in a text as a line feed, as XML 1.0 section 2.11 requires. Foundation on Linux keeps both.
- input `a damaged XML declaration`: a property list with a declaration such as `encodin="UTF-8"` is refused, as XML 1.0 section 2.8 gives no such form.
- input `content after the plist element`: text or a second element after `</plist>` is refused, as XML 1.0 section 2.1 allows one root element.
- input `a comment inside a value`: a comment inside `<key>`, `<string>` or another value is read over, as XML 1.0 section 2.5 allows it. Foundation on Linux refuses the file.
- input `an empty data tag`: `<data/>` is read as empty data, as XML 1.0 section 3.1 gives it the meaning of `<data></data>`. Foundation on Linux refuses it.
- input `data that is not Base64`: `<data>` without its padding, with characters outside Base64 or with `=` inside is refused, as RFC 4648 sections 3.2 and 3.3 require. Foundation reads some of it by dropping what does not fit.
- input `damage that leaves no XML`: a property list in XML that is not well formed, such as one with an end tag too many, a control character or bytes that are no UTF-8, is refused, as XML 1.0 sections 2.1, 2.2 and 4.3.3 require. Foundation on Linux reads some of them.
- input `an object reference of no size`: a binary property list that gives the size of its object references as 0 or more than 8 bytes is refused, as no file can use such a size. Foundation reads one that holds no reference.
- input `another message`: where both libraries refuse an input, the words of the error differ.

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

- `Sources/Configuration`: the reader, providers, keys, access reporters and the dotenv, command line and YAML handling are this library's own model.
- `Sources/ConfigurationTesting`: the tests of a provider are part of that model.
- `Sources/ConfigurationTestingInternal`: support for Apple's own tests.

## Notice

The names, tests, documentation and the code marked above as Apple's are Apple's and the SwiftConfiguration project authors', under the Apache 2.0 licence in `LICENSE-APACHE`, with their notice in `NOTICE`. Each file that comes from the upstream keeps its header, and a changed one says so.

## License

- rule.codes' own code: the AGPL 3.0 only (`LICENSE`), or the [commercial licence](https://rule.codes/licence), which is not on sale yet.
- The original's code: the Apache 2.0 licence (`LICENSE-APACHE` and `NOTICE`).
