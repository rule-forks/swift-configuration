// ===----------------------------------------------------------------------===//
//
// This source file is part of the SwiftConfiguration open source project
//
// Copyright (c) 2025 Apple Inc. and the SwiftConfiguration project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of SwiftConfiguration project authors
//
// SPDX-License-Identifier: Apache-2.0
//
// Modified by rule.codes: Base64 is written by rule.codes' coder.
//
// ===----------------------------------------------------------------------===//

import Synchronization

#if canImport(FoundationEssentials)
    public import FoundationEssentials
#else
    public import Foundation
#endif

@available(Configuration 1.0, *)
public protocol AccessReporter: Sendable {

    func report(_ event: AccessEvent)
}

@available(Configuration 1.0, *)
public struct AccessEvent: Sendable {

    public struct Metadata: Sendable {

        public struct SourceLocation: Sendable, CustomStringConvertible {

            public var fileID: String

            public var line: UInt

            public init(fileID: String, line: UInt) {
                self.fileID = fileID
                self.line = line
            }

            // swift-format-ignore: AllPublicDeclarationsHaveDocumentation
            public var description: String {
                "\(fileID):\(line)"
            }
        }

        @frozen public enum AccessKind: String, Sendable {

            case get

            case fetch

            case watch
        }

        public var accessKind: AccessKind

        public var key: AbsoluteConfigKey

        public var valueType: ConfigType

        public var sourceLocation: SourceLocation

        public var accessTimestamp: Date

        public init(
            accessKind: AccessKind,
            key: AbsoluteConfigKey,
            valueType: ConfigType,
            sourceLocation: SourceLocation,
            accessTimestamp: Date
        ) {
            self.accessKind = accessKind
            self.key = key
            self.valueType = valueType
            self.sourceLocation = sourceLocation
            self.accessTimestamp = accessTimestamp
        }
    }

    public struct ProviderResult: Sendable {

        public var providerName: String

        public var result: Result<LookupResult, any Error>

        public init(
            providerName: String,
            result: Result<LookupResult, any Error>
        ) {
            self.providerName = providerName
            self.result = result
        }
    }

    public var metadata: Metadata

    public var providerResults: [ProviderResult]

    public var conversionError: (any Error)?

    public var result: Result<ConfigValue?, any Error>

    public init(
        metadata: Metadata,
        providerResults: [ProviderResult],
        conversionError: (any Error)? = nil,
        result: Result<ConfigValue?, any Error>
    ) {
        self.metadata = metadata
        self.providerResults = providerResults
        self.conversionError = conversionError
        self.result = result
    }
}

@available(Configuration 1.0, *)
extension AccessEvent: CustomStringConvertible {
    // swift-format-ignore: AllPublicDeclarationsHaveDocumentation
    public var description: String {
        renderedSummary(dateFormatStyle: .accessEventSummary(timeZone: .gmt))
    }
}

@available(Configuration 1.0, *)
extension Date.ISO8601FormatStyle {
    static func accessEventSummary(timeZone: TimeZone) -> Self {
        var formatStyle = Self.iso8601
            .year().month().day().timeZone(separator: .omitted)
            .time(includingFractionalSeconds: true).timeSeparator(.colon)
        formatStyle.timeZone = timeZone
        return formatStyle
    }
}

@available(Configuration 1.0, *)
extension AccessEvent {
    func renderedSummary(dateFormatStyle: Date.ISO8601FormatStyle) -> String {
        let resolvedProvider = providerResults.first(where: { providerResult in
            switch providerResult.result {
            case .success(let value) where value.value != nil:
                return true

            default:
                return false
            }
        })

        let emoji: String
        let valueString: String
        let statusString: String
        switch result {
        case .success(let maybeValue):
            if let maybeValue {
                valueString = maybeValue.isSecret ? "<REDACTED>" : maybeValue.content.renderedDescription
            } else {
                valueString = "<nil>"
            }

            if let resolvedProvider {
                if let conversionError {
                    statusString =
                        "provided by \(resolvedProvider.providerName) but failed to convert: \(conversionError)"
                    emoji = "🟡"
                } else {
                    statusString = "provided by \(resolvedProvider.providerName)"
                    emoji = "✅"
                }
            } else if maybeValue != nil {
                statusString = "all providers returned nil, got the default value"
                emoji = "🟡"
            } else {
                statusString = "all providers returned nil"
                emoji = "🟡"
            }

        case .failure(let error):
            valueString = "<error>"
            statusString = "threw an error: \(error)"
            emoji = "❌"
        }
        let metadataString =
            "\(metadata.accessKind.rawValue.capitalized) \(metadata.valueType) from \(metadata.sourceLocation) at \(metadata.accessTimestamp.formatted(dateFormatStyle))"
        return "\(emoji) \(metadata.key.description) -> \"\(valueString)\" - \(statusString) / \(metadataString)"
    }
}

@available(Configuration 1.0, *)
extension ConfigContent {
    var renderedDescription: String {
        switch self {
        case .string(let string):
            return string

        case .int(let int):
            return "\(int)"

        case .double(let double):
            return "\(double)"

        case .bool(let bool):
            return "\(bool)"

        case .bytes(let bytes):
            return Base64.encode(bytes)

        case .stringArray(let array):
            return array.joined(separator: ",")

        case .intArray(let array):
            return array.map(\.description).joined(separator: ",")

        case .doubleArray(let array):
            return array.map(\.description).joined(separator: ",")

        case .boolArray(let array):
            return array.map(\.description).joined(separator: ",")

        case .byteChunkArray(let array):
            return array.map { Base64.encode($0) }.joined(separator: ",")
        }
    }
}

@available(Configuration 1.0, *)
public struct BroadcastingAccessReporter: Sendable {

    private let upstreams: [any AccessReporter]

    public init(upstreams: [any AccessReporter]) {
        precondition(!upstreams.isEmpty, "BroadcastingAccessReporter upstreams cannot be empty")
        self.upstreams = upstreams
    }
}

@available(Configuration 1.0, *)
extension BroadcastingAccessReporter: AccessReporter {
    // swift-format-ignore: AllPublicDeclarationsHaveDocumentation
    public func report(_ event: AccessEvent) {
        for upstream in upstreams {
            upstream.report(event)
        }
    }
}
