import Foundation
import Testing
@testable import LaunchCore

private let english = Locale(identifier: "en_NG"), german = Locale(identifier: "de_DE")

@Suite struct SumTests {
    @Test(arguments: [
        ("2+3*4", "14"), ("(2+3)*4", "20"), ("2^3^2", "512"), ("-2^2", "-4"), ("0.1+0.2", "0.3"), ("1/3*3", "≈ 1"), ("10/4", "2.5"), ("1/3", "≈ 0.333333333333"),
        ("200+10%", "220"), ("200-10%", "180"), ("15% of 80", "12"), ("5%*100", "5"), ("1,250 × 4", "5,000"), ("2(3+4)", "14"), ("3 x 4", "12"), ("10 ÷ 4", "2.5"),
        ("sqrt(16)", "4"), ("√2", "≈ 1.41421356237"), ("2pi", "≈ 6.28318530718"), ("9007199254740993+1", "9,007,199,254,740,994"), ("2^64", "18,446,744,073,709,551,616"),
        ("2^100", "≈ 1.26765060023e30"), ("2^-2", "0.25"), ("5--3", "8"), ("log(1000)", "3"), ("1-0.9", "0.1"), ("9^0.5", "3"), ("7*-2", "-14"), ("1/1000000", "0.000001"),
        ("1234567890123.5+1", "1,234,567,890,124.5"), ("123456789012.34+0.01", "123,456,789,012.35"), ("12345678901.25*1", "12,345,678,901.25"), ("sqrt(12345678901234567^2)", "12,345,678,901,234,567"),
        ("9^19.5", "4,052,555,153,018,976,267"), ("0.1^20", "1e-20"), ("0.5^3", "0.125"), ("2/3*3", "≈ 2"), ("10^30", "1e30"), ("7^0.3", "≈ 1.79278996252"), ("ln(2)", "≈ 0.69314718056"), ("log(2)", "≈ 0.301029995664"),
        ("sqrt(614^20)", "≈ 7.61524204118e27"), ("10^39+1-10^39", "1"), ("1/341^20*341^20", "≈ 1"), ("5/86400013^3", "≈ 7.75226447943e-24"), ("10^20/3", "≈ 3.33333333333e19"), ("100-20", "80"), ("round(2.5)", "3"), ("-1/3", "≈ -0.333333333333"), ("0*5", "0"), ("sqrt(9)^2", "9"), ("abs(-3)", "3"),
    ])
    func answers(_ sum: String, _ expected: String) throws {
        let c = Calculator(locale: english)
        #expect(c.show(try #require(c.answer(sum))) == expected)
    }

    @Test(arguments: ["", "12", "15%", "pi", "1/0", "5/(3-3)", "0^-1", "2+", "(2+3", "2+3)", "7-zip", "a-b", "3d", "0803-555-1234", "2026-12-22", "1,25+1", "1.2.3+1", "sqrt(-1)", "10^5000", "x", "of", "c++", "1 2", "()", "2^^3", "2^-9223372036854775808", "0.1^200", "0.5^400", "0.001^50", "1-1/3*3", "2024-2025", "sqrt 25%", "log 10^2", "ln 2^3", "555-1234", "555-123-4567", "10^200/10^199"])
    func notASum(_ text: String) { #expect(Calculator(locale: english).answer(text) == nil) }

    @Test func deepOnesAreRefusedNotCrashed() {
        let c = Calculator(locale: english)
        #expect(c.answer(String(repeating: "(", count: 90) + "1+1" + String(repeating: ")", count: 90)) == nil)
        #expect(c.answer(String(repeating: "2^", count: 99) + "2") == nil)
        #expect(c.answer(String(repeating: "1+", count: 5000) + "1") == nil)
    }

    @Test func commaDecimals() throws {
        let c = Calculator(locale: german)
        #expect(c.show(try #require(c.answer("1.250,5*2"))) == "2.501")
        #expect(c.show(try #require(c.answer("2,5+2.5"))) == "5")
        #expect(c.show(try #require(c.answer("1.250*2,001"))) == "2.501,25")
        #expect(c.copy(try #require(c.answer("1.250*2,001"))) == "2501,25")
    }
}

@Suite struct UnitTests {
    @Test(arguments: [
        ("10 km in miles", "≈ 6.21371192237", "miles"), ("72 f to c", "≈ 22.2222222222", "°C"), ("-40c to f", "-40", "°F"), ("0 K in celsius", "-273.15", "°C"), ("5 ft 6 in to cm", "167.64", "centimetres"),
        ("5'6\" in cm", "167.64", "centimetres"), ("10 in in cm", "25.4", "centimetres"), ("2.54 cm in in", "1", "inch"), ("convert 1 mi to km", "1.609344", "kilometres"), ("100 km/h to mph", "≈ 62.1371192237", "mph"),
        ("1 GB in MiB", "953.67431640625", "MiB"), ("2*3 kg to lb", "≈ 13.2277357311", "pounds"), ("1,500 g to kg", "1.5", "kilograms"), ("1 acre in m2", "4,046.8564224", "square metres"), ("90 min in hours", "1.5", "hours"),
        ("5 kwh to kj", "18,000", "kilojoules"), ("1 uk gallon in litres", "4.54609", "litres"),
        ("1 TiB to bytes", "1,099,511,627,776", "bytes"), ("12345678901 m to cm", "1,234,567,890,100", "centimetres"), ("100 Mb to MB", "12.5", "MB"), ("100 MB to Mb", "800", "Mbit"), ("200 Cal to kJ", "836.8", "kilojoules"),
        ("200 cal to kj", "0.8368", "kilojoules"), ("98.6 F to C", "37", "°C"), ("1 ft to in", "12", "inches"), ("36 km/h to m/s", "10", "metres per second"), ("1 Gb 500 Mb to MB", "187.5", "MB"), ("1 GB 500 Mb to MB", "1,062.5", "MB"), ("10 knots to km/h", "18.52", "km/h"), ("0 f to f", "0", "°F"), ("32 f to c", "0", "°C"), ("10 KM IN M", "10,000", "metres"),
    ])
    func converts(_ text: String, _ value: String, _ unit: String) throws {
        let a = try #require(Units(locale: english).answer(text))
        #expect(Calculator(locale: english).show(a.value) == value)
        #expect(a.unit == unit)
    }
    @Test func saysWhichPint() throws {
        #expect(try #require(Units(locale: english).answer("1 pint in ml")).asked == "1 US pint")
        #expect(try #require(Units(locale: english).answer("2 gallons in litres")).asked == "2 US gallons")
        #expect(try #require(Units(locale: english).answer("2 gal 1 pint in litres")).asked == "2 US gallons 1 US pint")
    }
    @Test(arguments: ["10 km in kg", "km in miles", "log in", "sign in to mac", "10 km", "in", "notes to self", "5 ft 6 kg to cm", " to ", "1 c 2 f to k", "5 Mg to kg", "1 g 500 Mg to kg", "1-1/3*3 c to f", "5 ft 13 in to cm"])
    func leavesTheRest(_ text: String) { #expect(Units(locale: english).answer(text) == nil) }
}
