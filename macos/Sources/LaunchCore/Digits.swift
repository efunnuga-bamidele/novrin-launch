import Foundation

/// A decimal number of any length, worked out digit by digit as on paper.
///
/// Foundation's `Decimal` is not used: past its limits, and in some divisions well within them, it drops digits
/// without saying so. Here every result that had to be shortened says it was.
struct Digits: Equatable, Sendable {
    private(set) var negative = false
    /// The lowest first, without zeros at either end. None for zero.
    private(set) var digits: [UInt8] = []
    /// The value is the digits × 10^bottom.
    private(set) var bottom = 0

    static let precision = 60

    init(_ n: Int = 0) { self.init(negative: n < 0, digits: String(n.magnitude).utf8.reversed().map { $0 - 48 }, bottom: 0) }

    private init(negative: Bool, digits: [UInt8], bottom: Int) {
        var d = digits[...]
        while d.last == 0 { d.removeLast() }
        let zeros = d.prefix { $0 == 0 }.count
        self.digits = Array(d.dropFirst(zeros))
        self.negative = negative && !d.isEmpty
        self.bottom = d.isEmpty ? 0 : bottom + zeros
    }

    /// "12", "0.5", "-3.25e-7"
    init?(_ text: String) {
        guard let m = text.wholeMatch(of: /(-?)([0-9]*)(?:\.([0-9]*))?(?:[eE]([-+]?[0-9]{1,4}))?/) else { return nil }
        let fraction = m.3 ?? "", power = Int(m.4 ?? "0") ?? 0
        guard !(m.2 + fraction).isEmpty else { return nil }
        self.init(negative: m.1 == "-", digits: (m.2 + fraction).utf8.reversed().map { $0 - 48 }, bottom: power - fraction.count)
    }

    var isZero: Bool { digits.isEmpty }
    var count: Int { digits.count }
    /// The place just above the first digit: 1 for units, 2 for tens.
    var top: Int { bottom + digits.count }
    var text: String { String(decoding: digits.reversed().map { $0 + 48 }, as: UTF8.self) }
    var double: Double { isZero ? 0 : Double((negative ? "-" : "") + text + "e\(bottom)") ?? .nan }

    static prefix func - (a: Digits) -> Digits { Digits(negative: !a.negative, digits: a.digits, bottom: a.bottom) }

    /// Cut off below 10^place, rounding halves away from zero.
    func rounded(to place: Int) -> Digits {
        guard bottom < place, !isZero else { return self }
        guard place <= top else { return Digits() }
        let drop = place - bottom
        var kept = Array(digits.dropFirst(drop))
        if digits[drop - 1] >= 5 {
            var i = 0
            while i < kept.count, kept[i] == 9 { kept[i] = 0; i += 1 }
            if i < kept.count { kept[i] += 1 } else { kept.append(1) }
        }
        return Digits(negative: negative, digits: kept, bottom: place)
    }

    /// The result in at most `precision` digits, and whether that is all of it.
    private var short: (value: Digits, exact: Bool) { count <= Self.precision ? (self, true) : (rounded(to: top - Self.precision), false) }

    static func add(_ a: Digits, _ b: Digits) -> (value: Digits, exact: Bool) {
        if a.isZero { return (b, true) }
        if b.isZero { return (a, true) }
        // Digits more than 150 places below the first cannot be seen in the result
        let floor = max(a.top, b.top) - 150
        if min(a.bottom, b.bottom) < floor { return (add(a.rounded(to: floor), b.rounded(to: floor)).value, false) }
        let low = min(a.bottom, b.bottom)
        let x = [UInt8](repeating: 0, count: a.bottom - low) + a.digits, y = [UInt8](repeating: 0, count: b.bottom - low) + b.digits
        if a.negative == b.negative {
            var out: [UInt8] = [], carry: UInt8 = 0
            for i in 0..<max(x.count, y.count) {
                let s = (i < x.count ? x[i] : 0) + (i < y.count ? y[i] : 0) + carry
                out.append(s % 10)
                carry = s / 10
            }
            out.append(carry)
            return Digits(negative: a.negative, digits: out, bottom: low).short
        }
        let less = isLess(x, y)
        var out = less ? y : x
        subtract(less ? x : y, from: &out)
        return Digits(negative: less ? b.negative : a.negative, digits: out, bottom: low).short
    }

    static func multiply(_ a: Digits, _ b: Digits) -> (value: Digits, exact: Bool) {
        var out = [Int](repeating: 0, count: a.count + b.count + 1)
        for (i, x) in a.digits.enumerated() { for (j, y) in b.digits.enumerated() { out[i + j] += Int(x) * Int(y) } }
        for i in 0..<(out.count - 1) { out[i + 1] += out[i] / 10; out[i] %= 10 }
        return Digits(negative: a.negative != b.negative, digits: out.map(UInt8.init), bottom: a.bottom + b.bottom).short
    }

    /// Long division. `b` is not zero.
    static func divide(_ a: Digits, _ b: Digits) -> (value: Digits, exact: Bool) {
        if a.isZero { return (a, true) }
        var rest: [UInt8] = [], out: [UInt8] = [], place = a.top, next = a.count - 1
        while out.count < precision + 1 || next >= 0 {
            if next < 0, rest.isEmpty { break }
            rest.insert(next >= 0 ? a.digits[next] : 0, at: 0)
            while rest.last == 0 { rest.removeLast() }
            next -= 1
            place -= 1
            var times: UInt8 = 0
            while !isLess(rest, b.digits) { subtract(b.digits, from: &rest); while rest.last == 0 { rest.removeLast() }; times += 1 }
            if !out.isEmpty || times > 0 { out.append(times) }
        }
        let q = Digits(negative: a.negative != b.negative, digits: out.reversed(), bottom: place - b.bottom).short
        return (q.value, q.exact && rest.isEmpty)
    }

    private static func isLess(_ a: [UInt8], _ b: [UInt8]) -> Bool {
        for i in stride(from: max(a.count, b.count) - 1, through: 0, by: -1) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    /// `a` must not be larger than `b`.
    private static func subtract(_ a: [UInt8], from b: inout [UInt8]) {
        var borrow: UInt8 = 0
        for i in b.indices {
            let take = (i < a.count ? a[i] : 0) + borrow
            if take == 0, i >= a.count { break }
            borrow = b[i] < take ? 1 : 0
            b[i] = b[i] + borrow * 10 - take
        }
    }
}
