import Foundation

/// Sums typed into the search box. An answer is exact or marked as rounded; when neither is certain there is none.
public struct Calculator: Sendable {
    let decimal: Character
    let grouping: Character

    public init(locale: Locale = .current) {
        decimal = locale.decimalSeparator == "," ? "," : "."
        grouping = decimal == "," ? "." : ","
    }

    /// The answer, or nil when the text is not a sum. A number alone is not one.
    public func answer(_ text: String) -> Number? {
        // Dates, years ("2024-2025") and phone numbers
        if text.wholeMatch(of: /\s*(\d{4}-\d{1,2}-\d{1,2}|(19|20)\d\d-(19|20)\d\d|\d{3}-\d{4}|\d{3,}(-\d{3,}){2,})\s*/) != nil { return nil }
        guard let (value, isSum) = parse(text), isSum, value.trusted != nil || value.isExact else { return nil }
        return value
    }

    /// A number or a sum.
    func value(_ text: String) -> Number? { parse(text)?.0 }

    private func parse(_ text: String) -> (Number, Bool)? {
        guard text.count <= 200, let tokens = tokens(text), !tokens.isEmpty else { return nil }
        var p = Parser(tokens: tokens)
        guard let v = p.sum(), p.at == tokens.count else { return nil }
        return (v.number, p.worked)
    }

    enum Token: Equatable { case number(Number), op(Character), word(String) }

    private func tokens(_ text: String) -> [Token]? {
        var out: [Token] = []
        let c = Array(text)
        var i = 0
        while i < c.count {
            switch c[i] {
            case let s where s.isWhitespace: i += 1
            case let d where d.isASCII && d.isNumber || (d == decimal || d == ".") && i + 1 < c.count && c[i + 1].isASCII && c[i + 1].isNumber:
                let start = i
                while i < c.count, c[i].isASCII, c[i].isNumber || c[i] == "." || c[i] == "," { i += 1 }
                guard let n = number(String(c[start..<i])) else { return nil }
                out.append(.number(n))
            case "+", "(", ")", "^", "%", "/", "*": out.append(.op(c[i])); i += 1
            case "-", "−", "–": out.append(.op("-")); i += 1
            case "×", "·": out.append(.op("*")); i += 1
            case "÷": out.append(.op("/")); i += 1
            case "√": out.append(.word("sqrt")); i += 1
            case "π": out.append(.word("pi")); i += 1
            case let l where l.isASCII && l.isLetter:
                let start = i
                while i < c.count, c[i].isASCII, c[i].isLetter { i += 1 }
                let word = String(c[start..<i]).lowercased()
                switch word {
                case "x", "times": out.append(.op("*"))
                case "plus": out.append(.op("+"))
                case "minus": out.append(.op("-"))
                case "of": out.append(.op("*"))
                case "sqrt", "abs", "round", "ln", "log", "pi": out.append(.word(word))
                default: return nil
                }
            default: return nil
            }
        }
        return out
    }

    /// "1,250.5" and, where the comma is the decimal sign, "1.250,5". Unclear numbers are refused, never guessed.
    func number(_ text: String) -> Number? {
        let halves = text.split(separator: decimal, omittingEmptySubsequences: false)
        guard halves.count <= 2 else { return nil }
        var whole = String(halves[0])
        let fraction = halves.count == 2 ? String(halves[1]) : ""
        guard !fraction.contains(grouping) else { return nil }
        if whole.contains(grouping) {
            let groups = whole.split(separator: grouping, omittingEmptySubsequences: false)
            if (1...3).contains(groups[0].count), groups.dropFirst().allSatisfy({ $0.count == 3 }) {
                whole = groups.joined()
            } else if grouping == ".", groups.count == 2, halves.count == 1 {
                return number(whole.replacingOccurrences(of: ".", with: String(decimal)))   // 2.5 typed on a comma-decimal Mac
            } else { return nil }
        }
        // 0803… is a phone number or a code, not an amount
        guard !(whole.count > 1 && whole.hasPrefix("0")), whole.count + fraction.count <= 30, !(whole + fraction).isEmpty else { return nil }
        return Number(whole + "." + fraction)
    }

    private struct Value { var number: Number; var percent = false }

    private struct Parser {
        let tokens: [Token]
        var at = 0
        var worked = false
        var depth = 0

        mutating func take(_ op: Character) -> Bool {
            guard at < tokens.count, tokens[at] == .op(op) else { return false }
            at += 1
            return true
        }

        mutating func sum() -> Value? {
            depth += 1
            defer { depth -= 1 }
            guard depth < 60, var left = product() else { return nil }
            while true {
                let plus = take("+")
                guard plus || take("-") else { return left }
                guard let right = product() else { return nil }
                worked = true
                // 200 + 10% adds ten per cent of 200
                guard let amount = right.percent && !left.percent ? Number.multiply(left.number, right.number) : right.number,
                      let total = Number.add(left.number, plus ? amount : .negated(amount)) else { return nil }
                left = Value(number: total, percent: left.percent && right.percent)
            }
        }

        mutating func product() -> Value? {
            guard var left = signed() else { return nil }
            while true {
                let divide = take("/")
                // 2(3 + 4) and 2π multiply too
                let joined = at < tokens.count && [.op("("), .word("pi"), .word("sqrt")].contains(tokens[at])
                guard divide || take("*") || joined else { return left }
                guard let right = signed(), let n = divide ? Number.divide(left.number, right.number) : Number.multiply(left.number, right.number) else { return nil }
                left = Value(number: n)
                worked = true
            }
        }

        mutating func signed() -> Value? {
            var minus = false
            while true { if take("-") { minus.toggle() } else if !take("+") { break } }
            guard var v = power() else { return nil }
            if minus { v.number = .negated(v.number) }
            return v
        }

        mutating func power() -> Value? {
            guard var base = primary() else { return nil }
            while take("%") {
                guard let n = Number.divide(base.number, Number(100)) else { return nil }
                base = Value(number: n, percent: true)
            }
            guard take("^") else { return base }
            depth += 1
            defer { depth -= 1 }
            guard depth < 60, let exponent = signed(), let n = Number.power(base.number, exponent.number) else { return nil }      // 2^3^2 is 2^9
            worked = true
            return Value(number: n)
        }

        mutating func primary() -> Value? {
            guard at < tokens.count else { return nil }
            let token = tokens[at]
            at += 1
            switch token {
            case .number(let n): return Value(number: n)
            case .op("("):
                guard let v = sum(), take(")") else { return nil }
                return Value(number: v.number)
            case .word("pi"): return Value(number: .pi)
            case .word(let name):
                depth += 1
                defer { depth -= 1 }
                let bracketed = at < tokens.count && tokens[at] == .op("(")
                guard depth < 60, let x = primary()?.number else { return nil }
                // √25% and log 10^2 can be read two ways
                if !bracketed, at < tokens.count, tokens[at] == .op("^") || tokens[at] == .op("%") { return nil }
                worked = true
                let result: Number? = switch name {
                case "abs": x.value.negative ? .negated(x) : x
                case "round": .rounded(x)
                case "sqrt": .root(x)
                case "ln": .logarithm(x, base10: false)
                case "log": .logarithm(x, base10: true)
                default: nil
                }
                return result.map { Value(number: $0) }
            default: return nil
            }
        }
    }

    /// For showing. "≈" says the answer is rounded.
    public func show(_ n: Number) -> String {
        let (text, rounded) = text(n, grouped: true)
        return (rounded ? "≈ " : "") + text
    }
    /// For the clipboard: digits only, so other apps can read it.
    public func copy(_ n: Number) -> String { text(n, grouped: false).0 }

    private func text(_ n: Number, grouped: Bool) -> (String, Bool) {
        let v = n.value
        if v.isZero { return ("0", !n.isExact) }
        let first = v.top - 1               // the place of the first digit: 0 for units
        if n.isExact, v.count <= 25, (-10..<25).contains(first) { return (plain(v, grouped: grouped), false) }
        let digits = n.trusted ?? 3
        let short = v.rounded(to: v.top - digits)
        // Never fill up with zeros digits that are not known
        if (-10..<digits).contains(first) { return (plain(short, grouped: grouped), true) }
        let all = short.text
        return ((v.negative ? "-" : "") + all.prefix(1) + (all.count > 1 ? String(decimal) + all.dropFirst() : "") + "e\(short.top - 1)", !n.isExact || short != v)
    }

    private func plain(_ v: Digits, grouped: Bool) -> String {
        let all = String(repeating: "0", count: max(0, 1 - v.top)) + v.text + String(repeating: "0", count: max(0, v.bottom))
        let places = max(0, -v.bottom)
        var whole = Array(all.dropLast(places))
        if grouped { for i in stride(from: whole.count - 3, to: 0, by: -3) { whole.insert(grouping, at: i) } }
        return (v.negative ? "-" : "") + String(whole) + (places > 0 ? String(decimal) + all.suffix(places) : "")
    }
}
