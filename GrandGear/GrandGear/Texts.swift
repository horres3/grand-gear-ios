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

    private func lookup(_ key: String) -> String? { table[key] ?? fallback[key] }

    func get(_ key: String) -> String { lookup(key) ?? key }

    static func pluralForm(language: String, _ n: Int) -> String {
        let v = abs(n)
        guard language == "ru" else { return v == 1 ? "one" : "other" }
        if v % 10 == 1, v % 100 != 11 { return "one" }
        if (2...4).contains(v % 10), !(12...14).contains(v % 100) { return "few" }
        return "many"
    }

    func plural(_ key: String, _ n: Int) -> String {
        let template = lookup("\(key)_\(Texts.pluralForm(language: language, n))") ?? lookup("\(key)_other") ?? key
        return Texts.apply(template, [String(n)])
    }

    func format(_ key: String, _ args: String...) -> String { Texts.apply(get(key), args) }

    func number(_ value: Double, digits: Int = 2) -> String {
        String(format: "%.\(digits)f", value).replacingOccurrences(of: ".", with: locale.decimalSeparator ?? ".")
    }

    func integer(_ value: Int) -> String {
        let local = locale.groupingSeparator ?? ","
        let separator = ["\u{00A0}", "\u{202F}"].contains(local) ? " " : local
        var digits = String(abs(value))
        var grouped = ""
        while digits.count > 3 {
            grouped = separator + digits.suffix(3) + grouped
            digits.removeLast(3)
        }
        return (value < 0 ? "-" : "") + digits + grouped
    }

    static func apply(_ template: String, _ args: [String]) -> String {
        var out = template
        for (index, arg) in args.enumerated() {
            out = out.replacingOccurrences(of: "{\(index)}", with: arg)
        }
        return out
    }
}
