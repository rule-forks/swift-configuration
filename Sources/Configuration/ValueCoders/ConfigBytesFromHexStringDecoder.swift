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
// Modified by rule.codes: moved here from ConfigBytesFromStringDecoder.swift.
//
// ===----------------------------------------------------------------------===//

#if canImport(FoundationEssentials)
    import FoundationEssentials
#else
    import Foundation
#endif

@available(Configuration 1.0, *)
public struct ConfigBytesFromHexStringDecoder: Sendable {

    public init() {}
}

@available(Configuration 1.0, *)
extension ConfigBytesFromHexStringDecoder: ConfigBytesFromStringDecoder {
    // swift-format-ignore: AllPublicDeclarationsHaveDocumentation
    public func decode(_ value: String) -> [UInt8]? {
        if value.count % 2 != 0 {
            return nil
        }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(value.count / 2)
        var index = value.startIndex
        while index < value.endIndex {
            let nextIndex = value.index(index, offsetBy: 2)
            let byteString = value[index..<nextIndex]
            guard byteString.allSatisfy({ $0.isHexDigit }),
                let byte = UInt8(byteString, radix: 16)
            else {
                return nil
            }
            bytes.append(byte)
            index = nextIndex
        }
        return bytes
    }
}
