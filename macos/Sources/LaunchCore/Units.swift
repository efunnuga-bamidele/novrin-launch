import Foundation

/// "10 km in miles", "72 f to c", "5 ft 6 in to cm". Factors are the exact legal ones.
public struct Units: Sendable {
    /// (value + offset) × times ÷ by gives the kind's base unit.
    struct Unit: Sendable { let kind: String; let times, by, offset: Number; let one, many: String }
    public struct Answer: Equatable, Sendable { public let value: Number; public let unit, asked: String }

    private let calculator: Calculator
    public init(locale: Locale = .current) { calculator = Calculator(locale: locale) }

    public func answer(_ text: String) -> Answer? {
        var t = " " + text.split(whereSeparator: \.isWhitespace).joined(separator: " ") + " "
        if t.lowercased().hasPrefix(" convert ") { t.removeFirst(8) }
        guard t.count <= 120 else { return nil }
        for word in [" to ", " in ", " as ", "=", "→"] {
            // From the last one back: in "10 in in cm" the first "in" is inches, in "10 cm in in" the last one is
            var end = t.endIndex
            while let r = t.range(of: word, options: [.backwards, .caseInsensitive], range: t.startIndex..<end) {
                if let answer = convert(String(t[..<r.lowerBound]), to: String(t[r.upperBound...])) { return answer }
                end = t.index(before: r.upperBound)
            }
        }
        return nil
    }

    private func convert(_ from: String, to: String) -> Answer? {
        guard let target = Self.unit(to), let from = amount(from.trimmingCharacters(in: .whitespaces)), from.kind == target.kind,
              // One division, at the end, so that what comes out even is exact
              let up = Number.multiply(from.times, target.by), let down = Number.multiply(from.by, target.times), let whole = Number.divide(up, down),
              let value = Number.add(whole, .negated(target.offset)), value.isExact || value.trusted != nil else { return nil }
        return Answer(value: value, unit: value == Number(1) ? target.one : target.many, asked: from.asked)
    }

    /// `times` ÷ `by` is the amount in the base unit. `asked` has the units in full: "1 pint" becomes "1 US pint".
    private struct Amount { let times, by: Number; let kind, asked: String }

    private func amount(_ text: String) -> Amount? {
        // The longest ending that is a unit, after a number or a sum
        for i in text.indices {
            if let unit = Self.unit(String(text[i...])), let v = calculator.value(String(text[..<i])) { return amount(v, unit) }
        }
        // 5 ft 6 in
        guard let m = text.wholeMatch(of: /([\d.,]+) ?([A-Za-z']+) ?([\d.,]+) ?([A-Za-z"]+)/),
              let big = Self.unit(String(m.2)), let small = Self.unit(String(m.4)), big.kind == small.kind, big.kind != "temperature",
              let a = calculator.number(String(m.1)).flatMap({ amount($0, big) }), let b = calculator.number(String(m.3)).flatMap({ amount($0, small) }),
              let first = Number.multiply(a.times, b.by), let second = Number.multiply(b.times, a.by), let one = Number.multiply(big.times, b.by),
              Digits.add(second.value, -one.value).value.negative,           // 5 ft 13 in is a slip
              let sum = Number.add(first, second), let by = Number.multiply(a.by, b.by) else { return nil }
        return Amount(times: sum, by: by, kind: big.kind, asked: a.asked + " " + b.asked)
    }

    private func amount(_ n: Number, _ unit: Unit) -> Amount? {
        guard n.isExact || n.trusted != nil, let times = Number.add(n, unit.offset).flatMap({ Number.multiply($0, unit.times) }) else { return nil }
        return Amount(times: times, by: unit.by, kind: unit.kind, asked: calculator.show(n) + " " + (n == Number(1) ? unit.one : unit.many))
    }

    /// Capitals only matter where they change the meaning: Mb is megabits, Cal is a food calorie.
    static func unit(_ name: String) -> Unit? {
        let n = name.trimmingCharacters(in: .whitespaces)
        if ["Mm", "Mg", "Ms", "Pa.", "Mpa"].contains(n) { return nil }
        return exact[n] ?? table[n.lowercased()]
    }
    private static let exact: [String: Unit] = {
        var t = ["Cal": table["kcal"]!]
        for (i, p) in ["K", "M", "G", "T", "P"].enumerated() {
            let u = Unit(kind: "data", times: Number("1e\(3 * (i + 1))")!, by: Number(8), offset: Number(0), one: p + "bit", many: p + "bit")
            t[p + "b"] = u
            t[p.lowercased() + "bit"] = u
            t[p + "bit"] = u
        }
        return t
    }()

    static let table: [String: Unit] = {
        var t: [String: Unit] = [:]
        func add(_ kind: String, _ times: String, _ one: String, _ many: String, _ names: String, by: String = "1", offset: String = "0") {
            // Written as text: a Double could not hold most of these exactly
            guard let times = Number(times), let by = Number(by), let offset = Number(offset) else { preconditionFailure(one) }
            let u = Unit(kind: kind, times: times, by: by, offset: offset, one: one, many: many)
            for n in [one.lowercased(), many.lowercased()] + names.split(separator: ",").map(String.init) { t[n] = u }
        }
        add("length", "0.001", "millimetre", "millimetres", "mm,millimeter,millimeters")
        add("length", "0.01", "centimetre", "centimetres", "cm,centimeter,centimeters")
        add("length", "1", "metre", "metres", "m,meter,meters")
        add("length", "1000", "kilometre", "kilometres", "km,kms,kilometer,kilometers")
        add("length", "0.0254", "inch", "inches", "in,\"")
        add("length", "0.3048", "foot", "feet", "ft,'")
        add("length", "0.9144", "yard", "yards", "yd,yds")
        add("length", "1609.344", "mile", "miles", "mi")
        add("length", "1852", "nautical mile", "nautical miles", "nmi")
        add("mass", "0.000001", "milligram", "milligrams", "mg")
        add("mass", "0.001", "gram", "grams", "g")
        add("mass", "1", "kilogram", "kilograms", "kg,kgs,kilo,kilos")
        add("mass", "1000", "tonne", "tonnes", "t")
        add("mass", "0.028349523125", "ounce", "ounces", "oz")
        add("mass", "0.45359237", "pound", "pounds", "lb,lbs")
        add("mass", "6.35029318", "stone", "stone", "st")
        add("temperature", "1", "°C", "°C", "c,celsius,degrees celsius,centigrade", offset: "273.15")
        add("temperature", "5", "°F", "°F", "f,fahrenheit,degrees fahrenheit", by: "9", offset: "459.67")
        add("temperature", "1", "kelvin", "kelvin", "k")
        add("volume", "0.001", "millilitre", "millilitres", "ml,milliliter,milliliters")
        add("volume", "1", "litre", "litres", "l,liter,liters")
        add("volume", "1000", "cubic metre", "cubic metres", "m3,m³,cubic meter,cubic meters")
        add("volume", "0.00492892159375", "US teaspoon", "US teaspoons", "tsp,teaspoon,teaspoons")
        add("volume", "0.01478676478125", "US tablespoon", "US tablespoons", "tbsp,tablespoon,tablespoons")
        add("volume", "0.2365882365", "US cup", "US cups", "cup,cups")
        add("volume", "0.0295735295625", "US fluid ounce", "US fluid ounces", "fl oz,floz,fluid ounce,fluid ounces")
        add("volume", "0.473176473", "US pint", "US pints", "pint,pints")
        add("volume", "3.785411784", "US gallon", "US gallons", "gal,gallon,gallons")
        add("volume", "0.56826125", "UK pint", "UK pints", "imperial pint,imperial pints")
        add("volume", "4.54609", "UK gallon", "UK gallons", "imperial gallon,imperial gallons")
        add("area", "0.0001", "square centimetre", "square centimetres", "cm2,cm²,sq cm")
        add("area", "1", "square metre", "square metres", "m2,m²,sqm,sq m,square meter,square meters")
        add("area", "1000000", "square kilometre", "square kilometres", "km2,km²,sq km")
        add("area", "10000", "hectare", "hectares", "ha")
        add("area", "4046.8564224", "acre", "acres", "ac")
        add("area", "0.09290304", "square foot", "square feet", "ft2,ft²,sqft,sq ft")
        add("area", "2589988.110336", "square mile", "square miles", "mi2,mi²,sq mi")
        add("speed", "1", "metre per second", "metres per second", "m/s,mps")
        add("speed", "10", "km/h", "km/h", "kph,kmh,kmph", by: "36")
        add("speed", "0.44704", "mph", "mph", "mi/h,miles per hour")
        add("speed", "1852", "knot", "knots", "kn,kt", by: "3600")
        add("time", "0.001", "millisecond", "milliseconds", "ms")
        add("time", "1", "second", "seconds", "s,sec,secs")
        add("time", "60", "minute", "minutes", "min,mins")
        add("time", "3600", "hour", "hours", "h,hr,hrs")
        add("time", "86400", "day", "days", "d")
        add("time", "604800", "week", "weeks", "wk,wks")
        add("data", "0.125", "bit", "bits", "")
        add("data", "1", "byte", "bytes", "")
        for (i, p) in ["k", "m", "g", "t", "p"].enumerated() {
            add("data", "1e\(3 * (i + 1))", p.uppercased() + "B", p.uppercased() + "B", "")
            add("data", String(1 << (10 * (i + 1))), p.uppercased() + "iB", p.uppercased() + "iB", "")
        }
        add("energy", "1", "joule", "joules", "j")
        add("energy", "1000", "kilojoule", "kilojoules", "kj")
        add("energy", "4.184", "calorie", "calories", "cal")
        add("energy", "4184", "kilocalorie", "kilocalories", "kcal")
        add("energy", "3600", "watt-hour", "watt-hours", "wh")
        add("energy", "3600000", "kWh", "kWh", "kilowatt hour,kilowatt hours,units of electricity")
        add("power", "1", "watt", "watts", "w")
        add("power", "1000", "kilowatt", "kilowatts", "kw")
        add("power", "745.69987158227022", "horsepower", "horsepower", "hp")
        add("pressure", "1", "pascal", "pascals", "pa")
        add("pressure", "1000", "kilopascal", "kilopascals", "kpa")
        add("pressure", "100000", "bar", "bar", "bars")
        add("pressure", "4.4482216152605", "psi", "psi", "", by: "0.00064516")
        add("pressure", "101325", "atmosphere", "atmospheres", "atm")
        return t
    }()
}
