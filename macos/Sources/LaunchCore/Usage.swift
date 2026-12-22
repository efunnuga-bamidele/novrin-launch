import Foundation

/// What was opened, how often, and after typing what. Kept on this Mac to put likely things first.
public struct Usage: Codable, Equatable, Sendable {
    struct Use: Codable, Equatable, Sendable { var count: Int; var last: Date }
    var uses: [String: Use] = [:]
    var picks: [String: String] = [:]
    var pickOrder: [String] = []
    public init() {}
    public var isEmpty: Bool { uses.isEmpty }

    static let maximum = 400

    mutating func record(_ id: String, query: String, at now: Date) {
        uses[id] = Use(count: (uses[id]?.count ?? 0) + 1, last: now)
        if uses.count > Self.maximum, let oldest = uses.min(by: { $0.value.last < $1.value.last })?.key { uses[oldest] = nil }
        let key = SearchName(query).joined
        guard !key.isEmpty, key.count <= 60 else { return }
        picks[key] = id
        pickOrder.removeAll { $0 == key }
        pickOrder.append(key)
        if pickOrder.count > Self.maximum { picks[pickOrder.removeFirst()] = nil }
    }

    mutating func forget(_ id: String) {
        uses[id] = nil
        picks = picks.filter { $0.value != id }
        pickOrder.removeAll { picks[$0] == nil }
    }

    /// 0 to 1. Halves about every three weeks without use.
    func weight(_ id: String, at now: Date) -> Double {
        guard let u = uses[id] else { return 0 }
        return min(1, log2(1 + Double(u.count)) / 5) * exp(-max(0, now.timeIntervalSince(u.last)) / (30 * 86_400))
    }

    func ranked(at now: Date) -> [String] { uses.keys.sorted { (weight($0, at: now), $1) > (weight($1, at: now), $0) } }
}
