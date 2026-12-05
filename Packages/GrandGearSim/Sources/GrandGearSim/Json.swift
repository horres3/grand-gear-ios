public indirect enum JsonValue: Equatable {
    case object([String: JsonValue])
    case array([JsonValue])
    case string(String)
    case number(Double)
    case bool(Bool)
    case null

    public var object: [String: JsonValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    public var array: [JsonValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    public var string: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var number: Double? {
        if case .number(let value) = self { return value }
        return nil
    }

    public var bool: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    public var isNull: Bool { self == .null }
}

public enum Json {
    public static func parse(_ text: String) throws -> JsonValue {
        var parser = Parser(Array(text.unicodeScalars))
        let value = try parser.value()
        parser.skipWhitespace()
        try require(parser.atEnd, "trailing characters at \(parser.pos)")
        return value
    }

    private struct Parser {
        let s: [Unicode.Scalar]
        var pos = 0

        init(_ scalars: [Unicode.Scalar]) {
            s = scalars
        }

        var atEnd: Bool { pos >= s.count }

        mutating func skipWhitespace() {
            while pos < s.count && s[pos].properties.isWhitespace { pos += 1 }
        }

        func peek() throws -> Unicode.Scalar {
            try require(pos < s.count, "unexpected end")
            return s[pos]
        }

        mutating func take() throws -> Unicode.Scalar {
            let c = try peek()
            pos += 1
            return c
        }

        func isDigit(_ c: Unicode.Scalar) -> Bool { c >= "0" && c <= "9" }

        mutating func value() throws -> JsonValue {
            skipWhitespace()
            let c = try peek()
            switch c {
            case "{": return try object()
            case "[": return try array()
            case "\"": return .string(try string())
            case "t": return try literal("true", .bool(true))
            case "f": return try literal("false", .bool(false))
            case "n": return try literal("null", .null)
            default:
                if c == "-" || isDigit(c) { return .number(try number()) }
                throw SimError("unexpected '\(c)' at \(pos)")
            }
        }

        private mutating func literal(_ word: String, _ value: JsonValue) throws -> JsonValue {
            let scalars = Array(word.unicodeScalars)
            try require(pos + scalars.count <= s.count && Array(s[pos..<(pos + scalars.count)]) == scalars, "bad literal at \(pos)")
            pos += scalars.count
            return value
        }

        private mutating func number() throws -> Double {
            let start = pos
            while pos < s.count && (isDigit(s[pos]) || "+-.eE".unicodeScalars.contains(s[pos])) { pos += 1 }
            var text = String.UnicodeScalarView()
            text.append(contentsOf: s[start..<pos])
            guard let value = Double(String(text)) else { throw SimError("bad number at \(start)") }
            return value
        }

        private mutating func string() throws -> String {
            pos += 1
            var out = String.UnicodeScalarView()
            var units: [UInt16] = []
            func flush(_ units: inout [UInt16], _ out: inout String.UnicodeScalarView) {
                if units.isEmpty { return }
                out.append(contentsOf: String(decoding: units, as: UTF16.self).unicodeScalars)
                units.removeAll()
            }
            while true {
                try require(pos < s.count, "unterminated string")
                let c = try take()
                if c == "\"" {
                    flush(&units, &out)
                    return String(out)
                }
                if c != "\\" {
                    flush(&units, &out)
                    out.append(c)
                    continue
                }
                let n = try take()
                if n == "u" {
                    try require(pos + 4 <= s.count, "bad unicode escape at \(pos)")
                    var hex = String.UnicodeScalarView()
                    hex.append(contentsOf: s[pos..<(pos + 4)])
                    guard let unit = UInt16(String(hex), radix: 16) else { throw SimError("bad unicode escape at \(pos)") }
                    units.append(unit)
                    pos += 4
                    continue
                }
                flush(&units, &out)
                switch n {
                case "n": out.append("\n")
                case "t": out.append("\t")
                case "r": out.append("\r")
                case "b": out.append("\u{08}")
                case "f": out.append("\u{0C}")
                default: out.append(n)
                }
            }
        }

        private mutating func array() throws -> JsonValue {
            pos += 1
            var out: [JsonValue] = []
            skipWhitespace()
            if try peek() == "]" {
                pos += 1
                return .array(out)
            }
            while true {
                out.append(try value())
                skipWhitespace()
                let c = try take()
                if c == "]" { return .array(out) }
                try require(c == ",", "expected , or ] at \(pos - 1)")
            }
        }

        private mutating func object() throws -> JsonValue {
            pos += 1
            var out: [String: JsonValue] = [:]
            skipWhitespace()
            if try peek() == "}" {
                pos += 1
                return .object(out)
            }
            while true {
                skipWhitespace()
                try require(try peek() == "\"", "expected key at \(pos)")
                let key = try string()
                skipWhitespace()
                try require(try take() == ":", "expected : at \(pos - 1)")
                out[key] = try value()
                skipWhitespace()
                let c = try take()
                if c == "}" { return .object(out) }
                try require(c == ",", "expected , or } at \(pos - 1)")
            }
        }
    }
}
