import Configuration
import Foundation

#if canImport(FoundationXML)
    import FoundationXML
#endif

// The fork and Apple's library read the same JSON file, property list or Base64 text, and every value
// that a secrets specifier sees, every lookup and every description is compared.

struct Document {
    enum Kind: String { case json, xml, binary, base64 }
    var kind: Kind
    var bytes: [UInt8]
    /// The bytes before they were damaged.
    var whole: [UInt8]?
}

// MARK: - What a reading gives

final class Seen: @unchecked Sendable {
    var values: [String: String] = [:]
}

/// A value as a secrets specifier sees it, with the casts it can make.
func describe(_ value: Any) -> String {
    if let dictionary = value as? [String: Any] {
        let members = dictionary.keys.sorted().map { "\($0.debugDescription): \(describe(dictionary[$0]!))" }
        return "{\(members.joined(separator: ", "))}"
    }
    if let array = value as? [Any] {
        return "[\(array.map(describe).joined(separator: ", "))]"
    }
    let casts = "S=\((value as? String).map { $0.debugDescription } ?? "-") I=\((value as? Int).map(String.init) ?? "-")"
        + " D=\((value as? Double).map(String.init(describing:)) ?? "-") B=\((value as? Bool).map(String.init(describing:)) ?? "-")"
    return "(\(value) \(casts) data=\((value as? Data).map { Array($0).description } ?? "-"))"
}

let types: [ConfigType] = [
    .string, .int, .double, .bool, .bytes, .stringArray, .intArray, .doubleArray, .boolArray, .byteChunkArray,
]

func look(_ snapshot: some ConfigSnapshot, _ seen: Seen) -> String {
    var lines: [String] = []
    for key in seen.values.keys.sorted() {
        lines.append("\(key.debugDescription) = \(seen.values[key]!)")
        let components = key.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        for type in types {
            do {
                let result = try snapshot.value(forKey: AbsoluteConfigKey(components), type: type)
                lines.append("  \(type): \(result.value.map { "\($0.content) secret \($0.isSecret)" } ?? "none")")
            } catch {
                lines.append("  \(type): refused \(error)")
            }
        }
    }
    return lines.joined(separator: "\n")
}

func secrets(_ seen: Seen) -> SecretsSpecifier<String, any Sendable> {
    .dynamic { key, value in
        seen.values[key] = describe(value)
        return key.hasPrefix("s")
    }
}

func readJSON(_ bytes: [UInt8]) throws -> String {
    let seen = Seen()
    let snapshot = try JSONSnapshot(
        data: bytes.span.bytes,
        providerName: "same",
        parsingOptions: .init(secretsSpecifier: secrets(seen))
    )
    return "\(snapshot.debugDescription)\n\(look(snapshot, seen))"
}

func readPropertyList(_ bytes: [UInt8]) throws -> String {
    let seen = Seen()
    let snapshot = try PropertyListSnapshot(
        data: bytes.span.bytes,
        providerName: "same",
        parsingOptions: .init(secretsSpecifier: secrets(seen))
    )
    return "\(snapshot.debugDescription)\n\(look(snapshot, seen))"
}

func read(_ document: Document) throws -> String {
    switch document.kind {
    case .json: return try readJSON(document.bytes)
    case .xml, .binary: return try readPropertyList(document.bytes)
    case .base64:
        let text = String(decoding: document.bytes, as: UTF8.self)
        guard let bytes = ConfigBytesFromBase64StringDecoder().decode(text) else { return "no bytes" }
        return "\(bytes)"
    }
}

// MARK: - Inputs

let keys = ["a", "b", "key", "s", "secret", "", "é", "a b", "A"]
let words = ["", "Hello", "bWFnaWM=", "AQID", "a,b", "é✓", "1", "true", "😀", "tab\there", "quote\"d", "back\\slash", "\u{0}", "</string>", "a&b<c"]
let numbers = [
    "0", "1", "-1", "-0", "42", "1.0", "-0.0", "3.14", "0.1", "1e2", "1E-2", "1e400", "1E-400", "9007199254740993",
    "9223372036854775807", "9223372036854775808", "-9223372036854775808", "-9223372036854775809",
    "18446744073709551615", "18446744073709551616", "123456789012345678901234567890", "0.1000000000000000055511151231257827",
    "1.7976931348623157e308", "4.9e-324", "01", "1.", ".5", "+1", "NaN", "Infinity", "0x1F", " 5 ",
]

func escaped(_ text: String, _ random: inout Random) -> String {
    var result = "\""
    for scalar in text.unicodeScalars {
        switch scalar {
        case "\"": result += "\\\""
        case "\\": result += "\\\\"
        case _ where scalar.value < 32: result += String(format: "\\u%04x", scalar.value)
        case _ where random.chance(10):
            for unit in String(scalar).utf16 { result += String(format: "\\u%04x", unit) }
        default: result.unicodeScalars.append(scalar)
        }
    }
    if random.chance(2) { result += random.pick(["\\ud800", "\\x41", "\\/", "\u{1}"]) }
    return result + "\""
}

func space(_ random: inout Random) -> String {
    random.chance(70) ? "" : random.pick([" ", "\n", "\t", "\r\n", "  "])
}

func json(_ random: inout Random, _ depth: Int) -> String {
    let choice = depth > 2 ? random.number(0...3) : random.number(0...6)
    switch choice {
    case 0: return escaped(random.pick(words), &random)
    case 1: return random.chance(80) ? String(random.number(0...1000)) : random.pick(numbers)
    case 2: return random.pick(["true", "false", "null"])
    case 3: return String(random.number(0...1000))
    case 4:
        let elements = (0..<random.number(0...3)).map { _ in space(&random) + json(&random, 3) }
        return "[\(elements.joined(separator: ","))\(random.chance(3) && !elements.isEmpty ? "," : "")]"
    case 5:
        let element = random.number(0...3)
        let elements = (0..<random.number(1...3)).map { _ in
            switch element {
            case 0: return escaped(random.pick(words), &random)
            case 1: return random.pick(numbers)
            case 2: return random.pick(["true", "false"])
            default: return json(&random, 3)
            }
        }
        return "[\(elements.joined(separator: ","))]"
    default: return object(&random, depth + 1)
    }
}

func object(_ random: inout Random, _ depth: Int) -> String {
    let members = (0..<random.number(0...4)).map { _ in
        "\(space(&random))\(escaped(random.pick(keys), &random))\(space(&random)):\(space(&random))\(json(&random, depth))"
    }
    return "{\(members.joined(separator: ","))\(random.chance(3) && !members.isEmpty ? "," : "")\(space(&random))}"
}

func broken(_ bytes: [UInt8], _ random: inout Random) -> [UInt8] {
    var result = bytes
    guard !result.isEmpty else { return result }
    switch random.number(0...3) {
    case 0: result.removeLast(random.number(1...min(8, result.count)))
    case 1: result[random.number(0...(result.count - 1))] = UInt8(random.number(0...255))
    case 2: result.remove(at: random.number(0...(result.count - 1)))
    default: result.insert(random.pick(Array("{}[]<>,:\"/".utf8)), at: random.number(0...result.count))
    }
    return result
}

func jsonDocument(_ random: inout Random) -> Document {
    var text = random.chance(4) ? json(&random, 0) : object(&random, 0)
    if random.chance(3) { text = space(&random) + text + random.pick(["x", "{}", " ", "\n"]) }
    var bytes = Array(text.utf8)
    if random.chance(5) { bytes = [0xEF, 0xBB, 0xBF] + bytes }
    if random.chance(3) {
        let encoding: String.Encoding = random.pick([.utf16, .utf16LittleEndian, .utf16BigEndian, .utf32LittleEndian])
        bytes = Array(text.data(using: encoding)!)
    }
    if random.chance(2) {
        let depth = random.pick([100, 510, 511, 512, 513, 600])
        bytes = Array("{\"a\":\(String(repeating: "[", count: depth))\(String(repeating: "]", count: depth))}".utf8)
    }
    if random.chance(10) { bytes = broken(bytes, &random) }
    return Document(kind: .json, bytes: bytes)
}

func xmlText(_ text: String, _ random: inout Random) -> String {
    let clean = text.replacingOccurrences(of: "\u{0}", with: "")
    if random.chance(5) && !clean.contains("]]>") { return "<![CDATA[\(clean)]]>" }
    var result = clean.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
    if random.chance(5) { result += random.pick(["&#65;", "&#x1F600;", "&quot;", "&apos;", "<!-- c -->", "\r\n", "  "]) }
    return result
}

func xmlValue(_ random: inout Random, _ depth: Int) -> String {
    switch depth > 2 ? random.number(0...5) : random.number(0...7) {
    case 0: return random.chance(5) ? "<string/>" : "<string>\(xmlText(random.pick(words), &random))</string>"
    case 1:
        let integers = [
            "0", "1", "-1", "+5", "0x1F", "-0x10", "007", " 5 ", "\n5\n", "9223372036854775807", "9223372036854775808",
            "-9223372036854775808", "18446744073709551615", "18446744073709551616", "1.5", "", "abc",
        ]
        return "<integer>\(random.chance(70) ? "7" : random.pick(integers))</integer>"
    case 2:
        let reals = [
            "0", "1", "1.0", "-0.0", "3.14", "1e2", "1E400", "nan", "NaN", "inf", "+infinity", "-inf", " 2.5 ",
            "0x1p4", ".5", "5.", "", "abc",
        ]
        return "<real>\(random.chance(70) ? "2.5" : random.pick(reals))</real>"
    case 3: return random.pick(["<true/>", "<false/>", "<true></true>", "<false />"])
    case 4:
        let data = ["", "AQID", "AQI=", "AQ==", "bWFn\n\taWM=", " A Q I D ", "AQI", "AQ=", "AQ!D", "AQJ=", "AQID="]
        return random.chance(5) ? "<data/>" : "<data>\(random.chance(60) ? "AQID" : random.pick(data))</data>"
    case 5:
        if random.chance(85) { return "<string>\(xmlText(random.pick(words), &random))</string>" }
        return random.pick([
            "<date>2001-01-01T00:00:00Z</date>", "<date>bad</date>", "<null/>", "<uid>1</uid>", "<String>x</String>",
        ])
    case 6:
        if random.chance(5) { return "<array/>" }
        let element = random.number(0...2)
        let elements = (0..<random.number(0...3)).map { _ in
            switch element {
            case 0: return "<string>\(xmlText(random.pick(words), &random))</string>"
            case 1: return random.pick(["<integer>1</integer>", "<real>2.5</real>", "<true/>", "<false/>"])
            default: return xmlValue(&random, 3)
            }
        }
        return "<array>\(elements.joined(separator: space(&random)))</array>"
    default: return random.chance(5) ? "<dict/>" : xmlDictionary(&random, depth + 1)
    }
}

func xmlDictionary(_ random: inout Random, _ depth: Int) -> String {
    let members = (0..<random.number(0...4)).map { _ in
        let key = random.pick(keys)
        let element = key.isEmpty && random.chance(50) ? "<key/>" : "<key>\(xmlText(key, &random))</key>"
        return "\(space(&random))\(element)\(space(&random))\(xmlValue(&random, depth))"
    }
    return "<dict>\(members.joined())\(space(&random))</dict>"
}

let declaration = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
let doctype = "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">"

func xmlDocument(_ random: inout Random) -> Document {
    var head = declaration
    if random.chance(10) {
        head = random.pick([
            "", "<?xml version=\"1.0\"?>", "<?xml version=\"1.0\" encodin=\"UTF-8\"?>",
            "<?xml version='1.0' encoding='utf-8' standalone='no'?>",
        ])
    }
    let type = random.chance(80) ? doctype : ""
    let top = random.chance(4) ? xmlValue(&random, 2) : xmlDictionary(&random, 0)
    let attribute = random.chance(90) ? " version=\"1.0\"" : ""
    var text = "\(head)\(space(&random))\(type)\(space(&random))<plist\(attribute)>\(space(&random))\(top)\(space(&random))</plist>"
    if random.chance(3) { text = text + random.pick(["x", "<a/>", "\n", "<!-- end -->"]) }
    var bytes = Array(text.utf8)
    if random.chance(4) { bytes = [0xEF, 0xBB, 0xBF] + bytes }
    if random.chance(2) { bytes = Array(text.replacingOccurrences(of: "UTF-8", with: "UTF-16").data(using: .utf16)!) }
    var whole: [UInt8]?
    if random.chance(8) {
        whole = bytes
        bytes = broken(bytes, &random)
    }
    if random.chance(2) {
        whole = nil
        bytes = Array(random.pick(["{a = b;}", "{ a = (1, 2); }", "\"a\" = \"b\";", "a = 1;", "{}", "(a)", ""]).utf8)
    }
    return Document(kind: .xml, bytes: bytes, whole: whole)
}

enum Item {
    case string(String)
    case integer(Int)
    case real(Double)
    case bool(Bool)
    case data([UInt8])
    case date
    case array([Item])
    case dictionary([(String, Item)])
}

func binaryValue(_ random: inout Random, _ depth: Int) -> Item {
    switch depth > 2 ? random.number(0...5) : random.number(0...7) {
    case 0: return .string(random.pick(words))
    case 1: return .integer(random.pick([0, 1, -1, 127, 128, 255, 256, 65535, 65536, Int.max, Int.min]))
    case 2: return .real(random.pick([0.5, 1.0, -0.0, 3.14, 1e300, Double.infinity]))
    case 3: return .bool(random.chance(50))
    case 4: return .data((0..<random.number(0...20)).map { _ in UInt8(random.number(0...255)) })
    case 5: return random.chance(90) ? .string(random.pick(words)) : .date
    case 6:
        let element = random.number(0...3)
        return .array(
            (0..<random.number(0...3)).map { _ -> Item in
                switch element {
                case 0: return .string(random.pick(words))
                case 1: return .integer(random.pick([1, 2, 300]))
                case 2: return .data([UInt8(random.number(0...255))])
                default: return binaryValue(&random, 3)
                }
            }
        )
    default: return binaryDictionary(&random, depth + 1)
    }
}

func binaryDictionary(_ random: inout Random, _ depth: Int) -> Item {
    var members: [(String, Item)] = []
    for _ in 0..<random.number(0...4) {
        let key = random.pick(keys)
        let value = binaryValue(&random, depth)
        if !members.contains(where: { $0.0 == key }) { members.append((key, value)) }
    }
    return .dictionary(members)
}

/// A property list in the binary format.
func binary(_ root: Item) -> [UInt8] {
    var objects: [[UInt8]] = []
    func sized(_ marker: UInt8, _ count: Int) -> [UInt8] {
        if count < 15 { return [marker | UInt8(count)] }
        return [marker | 0x0F, 0x11, UInt8(count >> 8), UInt8(count & 0xFF)]
    }
    func big(_ value: UInt64, _ size: Int) -> [UInt8] {
        (0..<size).reversed().map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }
    }
    func add(_ item: Item) -> Int {
        let index = objects.count
        objects.append([])
        let object: [UInt8]
        switch item {
        case .string(let string):
            object =
                string.utf8.allSatisfy { $0 < 128 }
                ? sized(0x50, string.utf8.count) + Array(string.utf8)
                : sized(0x60, string.utf16.count) + string.utf16.flatMap { big(UInt64($0), 2) }
        case .integer(let value): object = [0x13] + big(UInt64(bitPattern: Int64(value)), 8)
        case .real(let value): object = [0x23] + big(value.bitPattern, 8)
        case .bool(let value): object = [value ? 0x09 : 0x08]
        case .data(let bytes): object = sized(0x40, bytes.count) + bytes
        case .date: object = [0x33] + big(Double(0).bitPattern, 8)
        case .array(let elements):
            let references = elements.map(add)
            object = sized(0xA0, references.count) + references.flatMap { big(UInt64($0), 2) }
        case .dictionary(let members):
            let keyReferences = members.map { add(.string($0.0)) }
            let valueReferences = members.map { add($0.1) }
            object = sized(0xD0, members.count) + (keyReferences + valueReferences).flatMap { big(UInt64($0), 2) }
        }
        objects[index] = object
        return index
    }
    _ = add(root)
    var bytes = Array("bplist00".utf8)
    var offsets: [Int] = []
    for object in objects {
        offsets.append(bytes.count)
        bytes += object
    }
    let table = bytes.count
    for offset in offsets { bytes += big(UInt64(offset), 4) }
    bytes += [0, 0, 0, 0, 0, 0, 4, 2] + big(UInt64(objects.count), 8) + big(0, 8) + big(UInt64(table), 8)
    return bytes
}

func binaryDocument(_ random: inout Random) -> Document {
    var bytes = binary(random.chance(4) ? binaryValue(&random, 2) : binaryDictionary(&random, 0))
    // A file with no reference in it, whose size of a reference is any byte.
    if random.chance(1) {
        bytes = binary(.dictionary([]))
        bytes[bytes.count - 25] = random.pick([0, 9, 123])
    }
    if random.chance(2) { bytes[7] = random.pick(Array("1256A".utf8)) }
    if random.chance(8) { bytes = broken(bytes, &random) }
    return Document(kind: .binary, bytes: bytes)
}

func base64Document(_ random: inout Random) -> Document {
    let alphabet = Array("ABCDRQIJ/+=")
    let odd = Array(" \n-_!.")
    var text = String((0..<random.number(0...12)).map { _ in random.chance(3) ? random.pick(odd) : random.pick(alphabet) })
    if random.chance(50) {
        let data = Data((0..<random.number(0...9)).map { _ in UInt8(random.number(0...255)) })
        text = data.base64EncodedString()
        if random.chance(20) { text += random.pick(["=", "A", "\n", "==", " "]) }
    }
    return Document(kind: .base64, bytes: Array(text.utf8))
}

// MARK: - Causes of the accepted differences

/// UTF-16 or UTF-32 text in UTF-8.
func inUTF8(_ document: Document) -> Document {
    guard document.kind != .base64, document.kind != .binary, document.bytes.count >= 4 else { return document }
    let start = Array(document.bytes.prefix(4))
    let encoding: String.Encoding
    if start[0] == 0xFF && start[1] == 0xFE || start[0] == 0xFE && start[1] == 0xFF {
        encoding = .utf16
    } else if start[1] == 0 && start[2] == 0 {
        encoding = .utf32LittleEndian
    } else if start[1] == 0 {
        encoding = .utf16LittleEndian
    } else if start[0] == 0 {
        encoding = .utf16BigEndian
    } else {
        return document
    }
    guard let text = String(data: Data(document.bytes), encoding: encoding) else { return document }
    var result = document
    result.bytes = Array(text.replacingOccurrences(of: "UTF-16", with: "UTF-8").utf8)
    return result
}

func withoutTrailingCommas(_ document: Document) -> Document {
    guard document.kind == .json else { return document }
    var result: [UInt8] = []
    var inString = false
    var isEscaped = false
    for byte in document.bytes {
        if inString {
            if isEscaped {
                isEscaped = false
            } else if byte == UInt8(ascii: "\\") {
                isEscaped = true
            } else if byte == UInt8(ascii: "\"") {
                inString = false
            }
        } else if byte == UInt8(ascii: "\"") {
            inString = true
        } else if byte == UInt8(ascii: "}") || byte == UInt8(ascii: "]") {
            if let last = result.lastIndex(where: { ![9, 10, 13, 32].contains($0) }), result[last] == UInt8(ascii: ",") {
                result.remove(at: last)
            }
        }
        result.append(byte)
    }
    var changed = document
    changed.bytes = result
    return changed
}

func padded(_ text: String) -> String {
    var body = text.replacingOccurrences(of: "=", with: "")
    if body.utf8.count % 4 == 1 { body.removeLast() }
    return body + String(repeating: "=", count: (4 - body.utf8.count % 4) % 4)
}

/// Base64 with its padding where RFC 4648 puts it: the text itself, or each such string of a JSON file.
func withPaddingInPlace(_ document: Document) -> Document {
    var result = document
    let text = String(decoding: document.bytes, as: UTF8.self)
    switch document.kind {
    case .base64:
        if text.contains("=") { result.bytes = Array(padded(text).utf8) }
    case .json:
        var parts = text.components(separatedBy: "\"")
        let alphabet = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=")
        for index in parts.indices where parts[index].contains("=") {
            if parts[index].unicodeScalars.allSatisfy(alphabet.contains) { parts[index] = padded(parts[index]) }
        }
        if parts.count > 1 { result.bytes = Array(parts.joined(separator: "\"").utf8) }
    default: break
    }
    return result
}

/// Numbers with more digits than a `Double` holds, written with the digits it holds.
func withTheDigitsOfADouble(_ document: Document) -> Document {
    guard document.kind == .json else { return document }
    var result: [UInt8] = []
    var number: [UInt8] = []
    var inString = false
    var isEscaped = false
    func close() {
        let text = String(decoding: number, as: UTF8.self)
        if number.count > 17, text.contains("."), !text.contains("e"), !text.contains("E"), let value = Double(text) {
            result += Array(String(format: "%.15g", value).utf8)
        } else {
            result += number
        }
        number = []
    }
    for byte in document.bytes {
        if !inString && Array("0123456789.-+eE".utf8).contains(byte) {
            number.append(byte)
            continue
        }
        close()
        if inString {
            if isEscaped {
                isEscaped = false
            } else if byte == UInt8(ascii: "\\") {
                isEscaped = true
            } else if byte == UInt8(ascii: "\"") {
                inString = false
            }
        } else if byte == UInt8(ascii: "\"") {
            inString = true
        }
        result.append(byte)
    }
    close()
    var changed = document
    changed.bytes = result
    return changed
}

/// A number too large for a `Double`, made a small one.
func withoutAnOverflow(_ document: Document) -> Document {
    guard document.kind == .json else { return document }
    let text = String(decoding: document.bytes, as: UTF8.self)
    var result = document
    result.bytes = Array(text.replacingOccurrences(of: "1e400", with: "1").utf8)
    return result
}

/// An XML property list in UTF-8 with its text changed.
func inXML(_ document: Document, _ change: (String) -> String) -> Document {
    guard document.kind == .xml, let text = String(validating: document.bytes, as: UTF8.self) else { return document }
    var result = document
    result.bytes = Array(change(text).utf8)
    return result
}

/// A damaged file that is no longer XML, as it was before the damage.
func withoutDamageToTheXML(_ document: Document) -> Document {
    let parser = XMLParser(data: Data(document.bytes))
    // Its answer alone is not enough: on Linux it reads over some errors and only records them.
    guard document.kind == .xml, let whole = document.whole, !parser.parse() || parser.parserError != nil else {
        return document
    }
    var result = document
    result.bytes = whole
    return result
}

/// A binary property list whose size of an object reference no reader can use, with the size it had.
func withAReferenceSize(_ document: Document) -> Document {
    guard document.kind == .binary, document.bytes.count > 40 else { return document }
    var result = document
    let place = result.bytes.count - 25
    if !(1...8).contains(result.bytes[place]) { result.bytes[place] = 2 }
    return result
}

func withoutCarriageReturns(_ document: Document) -> Document {
    inXML(document) { $0.replacingOccurrences(of: "\r\n", with: "\n") }
}

func withAWholeDeclaration(_ document: Document) -> Document {
    inXML(document) { text in
        guard let start = text.range(of: "<?xml"), let end = text.range(of: "?>"), start.lowerBound < end.lowerBound
        else { return text }
        return text.replacingCharacters(in: start.lowerBound..<end.upperBound, with: declaration)
    }
}

func withoutWhatFollows(_ document: Document) -> Document {
    inXML(document) { text in
        guard let end = text.range(of: "</plist>") else { return text }
        return String(text[..<end.upperBound])
    }
}

func withoutComments(_ document: Document) -> Document {
    inXML(document) { $0.replacingOccurrences(of: "<!--.*?-->", with: "", options: .regularExpression) }
}

func withAnEndTagForEmptyData(_ document: Document) -> Document {
    inXML(document) { $0.replacingOccurrences(of: "<data/>", with: "<data></data>") }
}

func isBase64(_ text: Substring) -> Bool {
    let body = text.filter { !$0.isWhitespace }
    let padding = body.reversed().prefix { $0 == "=" }.count
    return body.count % 4 == 0 && padding <= 2
        && body.dropLast(padding).allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "+" || $0 == "/") }
}

/// Each `<data>` whose text RFC 4648 does not give, with a text that it does.
func withBase64Data(_ document: Document) -> Document {
    inXML(document) { text in
        var parts = text.components(separatedBy: "<data>")
        for index in parts.indices.dropFirst() {
            guard let end = parts[index].range(of: "</data>"), !isBase64(parts[index][..<end.lowerBound]) else { continue }
            parts[index] = "AQID" + parts[index][end.lowerBound...]
        }
        return parts.joined(separator: "<data>")
    }
}

Same(
    make: { random in
        switch random.number(0...9) {
        case 0...3: return jsonDocument(&random)
        case 4...6: return xmlDocument(&random)
        case 7...8: return binaryDocument(&random)
        default: return base64Document(&random)
        }
    },
    show: { document in
        "\(document.kind.rawValue) \(String(decoding: document.bytes, as: UTF8.self).debugDescription) \(document.bytes.prefix(64))"
    },
    causes: [
        ("damage that leaves no XML", withoutDamageToTheXML),
        ("another encoding", inUTF8),
        ("a trailing comma", withoutTrailingCommas),
        ("padding out of place", withPaddingInPlace),
        ("more digits than a Double holds", withTheDigitsOfADouble),
        ("a number too large for a Double", withoutAnOverflow),
        ("a CR LF line break", withoutCarriageReturns),
        ("a damaged XML declaration", withAWholeDeclaration),
        ("content after the plist element", withoutWhatFollows),
        ("a comment inside a value", withoutComments),
        ("an empty data tag", withAnEndTagForEmptyData),
        ("data that is not Base64", withBase64Data),
        ("an object reference of no size", withAReferenceSize),
    ],
    operations: [("read", { document in try read(document) })]
).run()
