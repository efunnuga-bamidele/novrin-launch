import Foundation

/// "10 km in miles", "72 f to c", "5 ft 6 in to cm". Factors are the exact legal ones.
public struct Units: Sendable {
    struct Unit: Sendable { let kind: String; let factor: Double; let offset: Double; let one, many: String }
    public struct Answer: Equatable, Sendable { public let value: Decimal; public let unit: String; public let asked: String }

    private let calculator: Calculator
    public init(locale: Locale = .current) { calculator = Calculator(locale: locale) }

    public func answer(_ text: String) -> Answer? {
        var t = " " + text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ") + " "
        if t.hasPrefix(" convert ") { t.removeFirst(8) }
        guard t.count <= 120 else { return nil }
        for word in [" to ", " in ", " as ", "=", "→"] {
            // From the last one back: in "10 in in cm" the first "in" is inches, in "10 cm in in" the last one is
            var end = t.endIndex
            while let r = t.range(of: word, options: .backwards, range: t.startIndex..<end) {
                if let answer = convert(String(t[..<r.lowerBound]), to: String(t[r.upperBound...])) { return answer }
                end = t.index(before: r.upperBound)
            }
        }
        return nil
    }

    private func convert(_ from: String, to: String) -> Answer? {
        let from = from.trimmingCharacters(in: .whitespaces)
        guard let target = Self.table[to.trimmingCharacters(in: .whitespaces)], let (value, unit) = amount(from), unit.kind == target.kind else { return nil }
        let result = (value * unit.factor + unit.offset - target.offset) / target.factor
        let posix = Locale(identifier: "en_US_POSIX")
        guard result.isFinite, let d = Decimal(string: String(format: "%.10g", locale: posix, result), locale: posix) else { return nil }
        return Answer(value: d, unit: d == 1 ? target.one : target.many, asked: from)
    }

    private func amount(_ text: String) -> (Double, Unit)? {
        // The longest ending that is a unit, after a number or a sum
        for i in text.indices {
            let name = text[i...].trimmingCharacters(in: .whitespaces)
            if let unit = Self.table[name], let v = calculator.value(String(text[..<i])) { return (v.double, unit) }
        }
        // 5 ft 6 in
        guard let m = text.wholeMatch(of: /([\d.,]+) ?([a-z']+) ?([\d.,]+) ?([a-z"]+)/),
              let big = Self.table[String(m.2)], let small = Self.table[String(m.4)], big.kind == small.kind, big.kind != "temperature", big.factor > small.factor,
              let a = calculator.number(String(m.1)), let b = calculator.number(String(m.3)) else { return nil }
        return (a.double + b.double * small.factor / big.factor, big)
    }

    static let table: [String: Unit] = {
        var t: [String: Unit] = [:]
        func add(_ kind: String, _ factor: Double, _ one: String, _ many: String, _ names: String, offset: Double = 0) {
            let u = Unit(kind: kind, factor: factor, offset: offset, one: one, many: many)
            for n in [one.lowercased(), many.lowercased()] + names.split(separator: ",").map(String.init) { t[n] = u }
        }
        add("length", 0.001, "millimetre", "millimetres", "mm,millimeter,millimeters")
        add("length", 0.01, "centimetre", "centimetres", "cm,centimeter,centimeters")
        add("length", 1, "metre", "metres", "m,meter,meters")
        add("length", 1000, "kilometre", "kilometres", "km,kms,kilometer,kilometers")
        add("length", 0.0254, "inch", "inches", "in,\"")
        add("length", 0.3048, "foot", "feet", "ft,'")
        add("length", 0.9144, "yard", "yards", "yd,yds")
        add("length", 1609.344, "mile", "miles", "mi")
        add("length", 1852, "nautical mile", "nautical miles", "nmi")
        add("mass", 1e-6, "milligram", "milligrams", "mg")
        add("mass", 0.001, "gram", "grams", "g")
        add("mass", 1, "kilogram", "kilograms", "kg,kgs,kilo,kilos")
        add("mass", 1000, "tonne", "tonnes", "t")
        add("mass", 0.028349523125, "ounce", "ounces", "oz")
        add("mass", 0.45359237, "pound", "pounds", "lb,lbs")
        add("mass", 6.35029318, "stone", "stone", "st")
        add("temperature", 1, "°C", "°C", "c,celsius,degrees celsius,centigrade", offset: 273.15)
        add("temperature", 5.0 / 9, "°F", "°F", "f,fahrenheit,degrees fahrenheit", offset: 459.67 * 5 / 9)
        add("temperature", 1, "kelvin", "kelvin", "k")
        add("volume", 0.001, "millilitre", "millilitres", "ml,milliliter,milliliters")
        add("volume", 1, "litre", "litres", "l,liter,liters")
        add("volume", 1000, "cubic metre", "cubic metres", "m3,m³,cubic meter,cubic meters")
        add("volume", 0.00492892159375, "US teaspoon", "US teaspoons", "tsp,teaspoon,teaspoons")
        add("volume", 0.01478676478125, "US tablespoon", "US tablespoons", "tbsp,tablespoon,tablespoons")
        add("volume", 0.2365882365, "US cup", "US cups", "cup,cups")
        add("volume", 0.0295735295625, "US fluid ounce", "US fluid ounces", "fl oz,floz,fluid ounce,fluid ounces")
        add("volume", 0.473176473, "US pint", "US pints", "pint,pints")
        add("volume", 3.785411784, "US gallon", "US gallons", "gal,gallon,gallons")
        add("volume", 0.56826125, "UK pint", "UK pints", "imperial pint,imperial pints")
        add("volume", 4.54609, "UK gallon", "UK gallons", "imperial gallon,imperial gallons")
        add("area", 0.0001, "square centimetre", "square centimetres", "cm2,cm²,sq cm")
        add("area", 1, "square metre", "square metres", "m2,m²,sqm,sq m,square meter,square meters")
        add("area", 1e6, "square kilometre", "square kilometres", "km2,km²,sq km")
        add("area", 10_000, "hectare", "hectares", "ha")
        add("area", 4046.8564224, "acre", "acres", "ac")
        add("area", 0.09290304, "square foot", "square feet", "ft2,ft²,sqft,sq ft")
        add("area", 2_589_988.110336, "square mile", "square miles", "mi2,mi²,sq mi")
        add("speed", 1, "metre per second", "metres per second", "m/s,mps")
        add("speed", 1 / 3.6, "km/h", "km/h", "kph,kmh,kmph")
        add("speed", 0.44704, "mph", "mph", "mi/h,miles per hour")
        add("speed", 1852.0 / 3600, "knot", "knots", "kn,kt")
        add("time", 0.001, "millisecond", "milliseconds", "ms")
        add("time", 1, "second", "seconds", "s,sec,secs")
        add("time", 60, "minute", "minutes", "min,mins")
        add("time", 3600, "hour", "hours", "h,hr,hrs")
        add("time", 86_400, "day", "days", "d")
        add("time", 604_800, "week", "weeks", "wk,wks")
        add("data", 0.125, "bit", "bits", "")
        add("data", 1, "byte", "bytes", "")
        for (i, p) in ["k", "m", "g", "t", "p"].enumerated() {
            add("data", Foundation.pow(1000, Double(i + 1)), p.uppercased() + "B", p.uppercased() + "B", "")
            add("data", Foundation.pow(1024, Double(i + 1)), p.uppercased() + "iB", p.uppercased() + "iB", "")
        }
        add("energy", 1, "joule", "joules", "j")
        add("energy", 1000, "kilojoule", "kilojoules", "kj")
        add("energy", 4.184, "calorie", "calories", "cal")
        add("energy", 4184, "kilocalorie", "kilocalories", "kcal")
        add("energy", 3600, "watt-hour", "watt-hours", "wh")
        add("energy", 3.6e6, "kWh", "kWh", "kilowatt hour,kilowatt hours,units of electricity")
        add("power", 1, "watt", "watts", "w")
        add("power", 1000, "kilowatt", "kilowatts", "kw")
        add("power", 745.69987158227022, "horsepower", "horsepower", "hp")
        add("pressure", 1, "pascal", "pascals", "pa")
        add("pressure", 1000, "kilopascal", "kilopascals", "kpa")
        add("pressure", 100_000, "bar", "bar", "bars")
        add("pressure", 6894.757293168361, "psi", "psi", "")
        add("pressure", 101_325, "atmosphere", "atmospheres", "atm")
        return t
    }()
}
