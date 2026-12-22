import NovrinUI

extension Emblem {
    static let launch = Emblem(light: 0xB5E2FF, middle: 0x2A7FDC, dark: 0x0F2C7A, body: Emblem.circle, marks: [
        .init("M176 68L60 114l42 18 58-46-42 56 38 26Z"),
        .init("M102 146v32l20-20Z", opacity: 0.8),
    ])
    static let actions = Emblem(light: 0xFFE3A5, middle: 0xD26A1D, dark: 0x6B2409, body: Emblem.diamond, marks: [
        .init("M132 66L84 128h30l-8 48 50-64h-32Z"),
    ])
}
