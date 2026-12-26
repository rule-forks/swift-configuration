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
// Modified by rule.codes: Base64 is read by rule.codes' coder.
//
// ===----------------------------------------------------------------------===//

#if canImport(FoundationEssentials)
    import FoundationEssentials
#else
    import Foundation
#endif

@available(Configuration 1.0, *)
public struct ConfigBytesFromBase64StringDecoder: Sendable {

    public init() {}
}

@available(Configuration 1.0, *)
extension ConfigBytesFromBase64StringDecoder: ConfigBytesFromStringDecoder {
    // swift-format-ignore: AllPublicDeclarationsHaveDocumentation
    public func decode(_ value: String) -> [UInt8]? {
        Base64.decode(value)
    }
}
