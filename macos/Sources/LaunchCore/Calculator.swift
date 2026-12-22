import Foundation

/// Sums typed into the search box. Decimal arithmetic, so 0.1 + 0.2 is 0.3 and long whole numbers stay exact.
public struct Calculator: Sendable {
    let decimal: Character
    let grouping: Character

    public init(locale: Locale = .current) {
        decimal = locale.decimalSeparator == "," ? "," : "."
        grouping = decimal == "," ? "." : ","
    }

    /// The answer, or nil when the text is not a sum. A number alone is not one.
    public func answer(_ text: String) -> Decimal? {
        if text.wholeMatch(of: /\s*\d{4}-\d{1,2}-\d{1,2}\s*/) != nil { return nil }       // a date
        guard let (value, isSum) = parse(text), isSum else { return nil }
        return value
    }

    /// A number or a sum.
    func value(_ text: String) -> Decimal? { parse(text)?.0 }

    private func parse(_ text: String) -> (Decimal, Bool)? {
        guard text.count <= 200, let tokens = tokens(text), !tokens.isEmpty else { return nil }
        var p = Parser(tokens: tokens)
        guard let v = p.sum(), p.at == tokens.count, !v.value.isNaN else { return nil }
        return (v.value, p.worked)
    }

    enum Token: Equatable { case number(Decimal), op(Character), word(String) }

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
    func number(_ text: String) -> Decimal? {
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
        return Decimal(string: (whole.isEmpty ? "0" : whole) + (fraction.isEmpty ? "" : "." + fraction), locale: Locale(identifier: "en_US_POSIX"))
    }

    private struct Value { var value: Decimal; var percent = false }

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
                let amount = right.percent && !left.percent ? left.value * right.value : right.value
                left = Value(value: plus ? left.value + amount : left.value - amount, percent: left.percent && right.percent)
            }
        }

        mutating func product() -> Value? {
            guard var left = signed() else { return nil }
            while true {
                if take("*") {
                    guard let right = signed() else { return nil }
                    left = Value(value: left.value * right.value)
                } else if take("/") {
                    guard let right = signed(), !right.value.isZero else { return nil }
                    left = Value(value: left.value / right.value)
                } else if at < tokens.count, tokens[at] == .op("(") || tokens[at] == .word("pi") || tokens[at] == .word("sqrt") {     // 2(3 + 4), 2π
                    guard let right = signed() else { return nil }
                    left = Value(value: left.value * right.value)
                } else { return left }
                worked = true
            }
        }

        mutating func signed() -> Value? {
            var minus = false
            while true { if take("-") { minus.toggle() } else if !take("+") { break } }
            guard var v = power() else { return nil }
            if minus { v.value = -v.value }
            return v
        }

        mutating func power() -> Value? {
            guard var base = primary() else { return nil }
            while take("%") { base = Value(value: base.value / 100, percent: true) }
            guard take("^") else { return base }
            depth += 1
            defer { depth -= 1 }
            guard depth < 60, let exponent = signed() else { return nil }       // 2^3^2 is 2^9
            worked = true
            guard let v = Self.raise(base.value, exponent.value) else { return nil }
            return Value(value: v)
        }

        mutating func primary() -> Value? {
            guard at < tokens.count else { return nil }
            defer { at += 1 }
            switch tokens[at] {
            case .number(let n): return Value(value: n)
            case .op("("):
                at += 1
                guard let v = sum(), at < tokens.count, tokens[at] == .op(")") else { return nil }
                return Value(value: v.value)
            case .word("pi"): return Value(value: Decimal.pi)
            case .word(let name):
                at += 1
                depth += 1
                defer { depth -= 1 }
                guard depth < 60, let v = primary() else { return nil }
                at -= 1
                worked = true
                return Self.function(name, v.value).map { Value(value: $0) }
            default: return nil
            }
        }

        static func function(_ name: String, _ x: Decimal) -> Decimal? {
            switch name {
            case "abs": return abs(x)
            case "round":
                var from = x, to = Decimal()
                NSDecimalRound(&to, &from, 0, .plain)
                return to
            case "sqrt": return x < 0 ? nil : fromDouble(x.double.squareRoot())
            case "ln": return x <= 0 ? nil : fromDouble(log(x.double))
            case "log": return x <= 0 ? nil : fromDouble(log10(x.double))
            default: return nil
            }
        }

        static func raise(_ base: Decimal, _ exponent: Decimal) -> Decimal? {
            if let n = Int(exactly: exponent.double), abs(n) <= 1000, Decimal(n) == exponent {
                if base.isZero, n < 0 { return nil }
                let v = Foundation.pow(base, abs(n))
                guard !v.isNaN else { return nil }
                return n < 0 ? 1 / v : v
            }
            return fromDouble(Foundation.pow(base.double, exponent.double))
        }

        static func fromDouble(_ d: Double) -> Decimal? {
            guard d.isFinite else { return nil }
            return Decimal(string: String(format: "%.15g", locale: Locale(identifier: "en_US_POSIX"), d), locale: Locale(identifier: "en_US_POSIX"))
        }
    }

    /// For showing and for copying; the copied one has no grouping, so other apps can read it.
    public func format(_ value: Decimal, digits: Int = 12, grouped: Bool) -> String {
        var from = value, whole = Decimal()
        NSDecimalRound(&whole, &from, 0, .plain)
        let exact = whole == value && abs(value) < Decimal(sign: .plus, exponent: 21, significand: 1)
        var shown = value
        if !exact, !value.isZero {
            // Keep `digits` significant digits
            let magnitude = Int(floor(log10(abs(value.double))))
            if magnitude >= 21 || magnitude < -9 {
                let s = String(format: "%.\(digits - 1)e", locale: Locale(identifier: "en_US_POSIX"), value.double).lowercased()
                let parts = s.split(separator: "e")
                var m = String(parts[0])
                while m.contains("."), m.hasSuffix("0") || m.hasSuffix(".") { m.removeLast() }
                return m.replacingOccurrences(of: ".", with: String(decimal)) + "e" + String(Int(parts[1]) ?? 0)
            }
            NSDecimalRound(&shown, &from, digits - 1 - magnitude, .plain)
        }
        var s = NSDecimalNumber(decimal: shown).description(withLocale: Locale(identifier: "en_US_POSIX"))
        let minus = s.hasPrefix("-")
        if minus { s.removeFirst() }
        let halves = s.split(separator: ".")
        var whole10 = String(halves[0])
        if grouped, whole10.count > 3 {
            whole10 = stride(from: whole10.count, to: 0, by: -3).map { end -> String in
                let c = Array(whole10)
                return String(c[max(0, end - 3)..<end])
            }.reversed().joined(separator: String(grouping))
        }
        return (minus ? "-" : "") + whole10 + (halves.count == 2 ? String(decimal) + halves[1] : "")
    }
}

extension Decimal { var double: Double { NSDecimalNumber(decimal: self).doubleValue } }
