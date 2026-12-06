import Foundation

struct Texts {
    let language: String
    let locale: Locale
    private let table: [String: String]
    private let fallback: [String: String]

    init(language: String, table: [String: String], fallback: [String: String]) {
        self.language = language
        locale = Locale(identifier: language)
        self.table = table
        self.fallback = fallback
    }

    static func language(preferred: [String]) -> String {
        preferred.first.map { $0.hasPrefix("ru") } == true ? "ru" : "en"
    }

    static func parse(_ text: String) -> [String: String] {
        var out: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.drop(while: { $0 == " " || $0 == "\t" })
            guard let first = trimmed.first, first != "#", first != "!", let cut = trimmed.firstIndex(of: "=") else { continue }
            let key = trimmed[..<cut].trimmingCharacters(in: .whitespaces)
            out[key] = String(trimmed[trimmed.index(after: cut)...].drop(while: { $0 == " " || $0 == "\t" }))
        }
        return out
    }

    func get(_ key: String) -> String { table[key] ?? fallback[key] ?? key }

    func format(_ key: String, _ args: String...) -> String { Texts.apply(get(key), args) }

    func number(_ value: Double, digits: Int = 2) -> String {
        String(format: "%.\(digits)f", locale: locale, value)
    }

    static func apply(_ template: String, _ args: [String]) -> String {
        var out = template
        for (index, arg) in args.enumerated() {
            out = out.replacingOccurrences(of: "{\(index)}", with: arg)
        }
        return out
    }
}
