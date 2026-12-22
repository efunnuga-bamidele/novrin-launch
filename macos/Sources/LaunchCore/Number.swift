import Foundation

/// A number with a bound on how far off it may be. Zero means exact. Nil results are sums better left unanswered.
public struct Number: Equatable, Sendable {
    let value: Digits
    let error: Double
    var isExact: Bool { error == 0 }

    init(_ value: Digits, error: Double = 0) {
        self.value = value
        self.error = error
    }
    init(_ n: Int) { self.init(Digits(n)) }
    init?(_ text: String) {
        guard let d = Digits(text) else { return nil }
        self.init(d)
    }

    static let pi = Number(Digits("3.14159265358979323846264338327950288419716939937510582097494")!, error: 1e-59)
    static let posix = Locale(identifier: "en_US_POSIX")
    private var size: Double { abs(value.double) }

    /// Keeps to sizes where the bounds, which are Doubles, still mean something. `error` is what the inputs add.
    private static func result(_ r: (value: Digits, exact: Bool), error: Double) -> Number? {
        guard r.value.isZero || (-100...110).contains(r.value.top), error.isFinite else { return nil }
        return Number(r.value, error: error == 0 && r.exact ? 0 : error * 1.01 + (r.exact ? 0 : Foundation.pow(10, Double(r.value.top - Digits.precision + 1))))
    }

    static func negated(_ a: Number) -> Number { Number(-a.value, error: a.error) }
    static func add(_ a: Number, _ b: Number) -> Number? {
        let r = Digits.add(a.value, b.value)
        let lost = r.exact ? 0 : Foundation.pow(10, Double(max(a.value.top, b.value.top) - Digits.precision))
        return result(r, error: a.error + b.error + lost)
    }
    static func multiply(_ a: Number, _ b: Number) -> Number? { result(Digits.multiply(a.value, b.value), error: a.size * b.error + b.size * a.error + a.error * b.error) }
    static func divide(_ a: Number, _ b: Number) -> Number? {
        guard !b.value.isZero, b.error < b.size * 1e-3 else { return nil }
        let r = Digits.divide(a.value, b.value)
        return result(r, error: (a.error + abs(r.value.double) * b.error) / b.size)
    }

    static func power(_ a: Number, _ exponent: Number) -> Number? {
        let e = exponent.value
        guard e.isZero || e.top <= 4 else { return nil }
        if exponent.isExact, e.bottom >= 0 {
            guard let n = Int(exactly: e.double), abs(n) <= 1000 else { return nil }
            if n < 0 { return power(a, Number(-n)).flatMap { divide(Number(1), $0) } }
            var out = Number(1), square = a, left = n
            while left > 0 {
                if left & 1 == 1 { guard let next = multiply(out, square) else { return nil }; out = next }
                left >>= 1
                if left > 0 { guard let next = multiply(square, square) else { return nil }; square = next }
            }
            return out
        }
        // 9^19.5 is √9 to the 39th
        if exponent.isExact, let twice = multiply(exponent, Number(2)), twice.value.bottom >= 0 { return root(a).flatMap { power($0, twice) } }
        guard !a.value.negative, a.size > 0, a.error < a.size * 1e-3 else { return nil }
        let v = Foundation.pow(a.size, e.double)
        return approximate(v, error: v * (abs(e.double) * a.error / a.size * 1.01 + abs(log(a.size)) * exponent.error + 1e-14 * (1 + abs(e.double))))
    }

    static func root(_ a: Number) -> Number? {
        if a.value.isZero { return a.isExact ? a : nil }
        guard !a.value.negative, a.error < a.size * 1e-3, var r = approximate(a.size.squareRoot(), error: 0)?.value else { return nil }
        for _ in 0..<3 { r = Digits.divide(Digits.add(r, Digits.divide(a.value, r).value).value, Digits(2)).value }
        // The steps can leave a few last digits on a root that is a short number
        let short = r.rounded(to: r.top - Digits.precision / 2)
        if a.isExact, Digits.multiply(short, short) == (a.value, true) { return Number(short) }
        return Number(r, error: a.error / a.size.squareRoot() + Foundation.pow(10, Double(r.top - Digits.precision + 3)))
    }

    static func logarithm(_ a: Number, base10: Bool) -> Number? {
        guard !a.value.negative, a.size > 0, a.error < a.size * 1e-3 else { return nil }
        if a.isExact, a.value == Digits(1) { return Number(0) }
        if a.isExact, base10, a.value.count == 1, a.value.text == "1" { return Number(a.value.bottom) }
        let v = base10 ? log10(a.size) : log(a.size)
        return approximate(v, error: abs(v) * 1e-14 + 1e-15 + a.error / a.size * 1.01)
    }

    static func rounded(_ a: Number) -> Number? {
        if a.isExact { return Number(a.value.rounded(to: 0)) }
        guard a.size < 1e14, a.error < 0.1, let slack = Digits(String(format: "%.17g", locale: posix, a.error)) else { return nil }
        let low = Digits.add(a.value, -slack).value.rounded(to: 0), high = Digits.add(a.value, slack).value.rounded(to: 0)
        return low == high ? Number(low) : nil
    }

    private static func approximate(_ d: Double, error: Double) -> Number? {
        guard d.isFinite, d != 0, (1e-100...1e110).contains(abs(d)), let n = Digits(String(format: "%.17g", locale: posix, d)) else { return nil }
        return Number(n, error: error)
    }

    /// How many digits can be trusted, at most 12; nil when fewer than three.
    var trusted: Int? {
        if isExact { return 12 }
        guard size > 0, error < size else { return nil }
        let n = Int(floor(log10(size / error))) - 1
        return n < 3 ? nil : min(n, 12)
    }
}
