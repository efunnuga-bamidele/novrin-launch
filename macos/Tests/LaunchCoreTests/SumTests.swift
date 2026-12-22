import Foundation
import Testing
@testable import LaunchCore

private let english = Locale(identifier: "en_NG"), german = Locale(identifier: "de_DE")

@Suite struct SumTests {
    @Test(arguments: [
        ("2+3*4", "14"), ("(2+3)*4", "20"), ("2^3^2", "512"), ("-2^2", "-4"), ("0.1+0.2", "0.3"), ("1/3*3", "1"), ("10/4", "2.5"), ("1/3", "0.333333333333"),
        ("200+10%", "220"), ("200-10%", "180"), ("15% of 80", "12"), ("5%*100", "5"), ("1,250 × 4", "5,000"), ("2(3+4)", "14"), ("3 x 4", "12"), ("10 ÷ 4", "2.5"),
        ("sqrt(16)", "4"), ("√2", "1.41421356237"), ("2pi", "6.28318530718"), ("9007199254740993+1", "9,007,199,254,740,994"), ("2^64", "18,446,744,073,709,551,616"),
        ("2^100", "1.26765060023e30"), ("2^-2", "0.25"), ("5--3", "8"), ("log(1000)", "3"), ("1-0.9", "0.1"), ("9^0.5", "3"), ("7*-2", "-14"), ("1/1000000", "0.000001"),
    ])
    func answers(_ sum: String, _ expected: String) throws {
        let c = Calculator(locale: english)
        #expect(c.format(try #require(c.answer(sum)), grouped: true) == expected)
    }

    @Test(arguments: ["", "12", "15%", "pi", "1/0", "5/(3-3)", "0^-1", "2+", "(2+3", "2+3)", "7-zip", "a-b", "3d", "0803-555-1234", "2026-12-22", "1,25+1", "1.2.3+1", "sqrt(-1)", "10^5000", "x", "of", "c++", "1 2", "()", "2^^3"])
    func notASum(_ text: String) { #expect(Calculator(locale: english).answer(text) == nil) }

    @Test func deepOnesAreRefusedNotCrashed() {
        let c = Calculator(locale: english)
        #expect(c.answer(String(repeating: "(", count: 90) + "1+1" + String(repeating: ")", count: 90)) == nil)
        #expect(c.answer(String(repeating: "2^", count: 99) + "2") == nil)
        #expect(c.answer(String(repeating: "1+", count: 5000) + "1") == nil)
    }

    @Test func commaDecimals() throws {
        let c = Calculator(locale: german)
        #expect(c.format(try #require(c.answer("1.250,5*2")), grouped: true) == "2.501")
        #expect(c.format(try #require(c.answer("2,5+2.5")), grouped: true) == "5")
        #expect(c.format(try #require(c.answer("1.250*2,001")), grouped: true) == "2.501,25")
        #expect(c.format(try #require(c.answer("1.250*2,001")), grouped: false) == "2501,25")
    }
}

@Suite struct UnitTests {
    @Test(arguments: [
        ("10 km in miles", "6.213711922", "miles"), ("72 f to c", "22.22222222", "°C"), ("-40c to f", "-40", "°F"), ("0 K in celsius", "-273.15", "°C"), ("5 ft 6 in to cm", "167.64", "centimetres"),
        ("5'6\" in cm", "167.64", "centimetres"), ("10 in in cm", "25.4", "centimetres"), ("2.54 cm in in", "1", "inch"), ("convert 1 mi to km", "1.609344", "kilometres"), ("100 km/h to mph", "62.13711922", "mph"),
        ("1 GB in MiB", "953.6743164", "MiB"), ("2*3 kg to lb", "13.22773573", "pounds"), ("1,500 g to kg", "1.5", "kilograms"), ("1 acre in m2", "4,046.856422", "square metres"), ("90 min in hours", "1.5", "hours"),
        ("5 kwh to kj", "18,000", "kilojoules"), ("1 uk gallon in litres", "4.54609", "litres"),
    ])
    func converts(_ text: String, _ value: String, _ unit: String) throws {
        let a = try #require(Units(locale: english).answer(text))
        #expect(Calculator(locale: english).format(a.value, grouped: true) == value)
        #expect(a.unit == unit)
    }
    @Test(arguments: ["10 km in kg", "km in miles", "log in", "sign in to mac", "10 km", "in", "notes to self", "5 ft 6 kg to cm", " to ", "1 c 2 f to k"])
    func leavesTheRest(_ text: String) { #expect(Units(locale: english).answer(text) == nil) }
}
