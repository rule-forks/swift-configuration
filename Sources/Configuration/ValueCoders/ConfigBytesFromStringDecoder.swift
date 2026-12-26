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
// Modified by rule.codes: its decoders are in files of their own.
//
// ===----------------------------------------------------------------------===//

#if canImport(FoundationEssentials)
    import FoundationEssentials
#else
    import Foundation
#endif

@available(Configuration 1.0, *)
public protocol ConfigBytesFromStringDecoder: Sendable {

    func decode(_ value: String) -> [UInt8]?
}

@available(Configuration 1.0, *)
extension ConfigBytesFromStringDecoder where Self == ConfigBytesFromBase64StringDecoder {

    public static var base64: Self { .init() }
}

@available(Configuration 1.0, *)
extension ConfigBytesFromStringDecoder where Self == ConfigBytesFromHexStringDecoder {

    public static var hex: Self { .init() }
}
