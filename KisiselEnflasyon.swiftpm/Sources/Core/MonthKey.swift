import Foundation

extension Calendar {
    /// Tüm ay hesaplarında kullanılan takvim (İstanbul saati).
    static let turkey: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .current
        calendar.locale = Locale(identifier: "tr_TR")
        calendar.firstWeekday = 2
        return calendar
    }()
}

/// Yıl-ay anahtarı. JSON'da "2026-09" biçiminde saklanır.
struct MonthKey: Hashable, Comparable, Codable, Identifiable, Sendable, CustomStringConvertible {
    var year: Int
    var month: Int

    static let shortNames = ["Oca", "Şub", "Mar", "Nis", "May", "Haz", "Tem", "Ağu", "Eyl", "Eki", "Kas", "Ara"]
    static let longNames = ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
                            "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]

    init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    init(_ date: Date, calendar: Calendar = .turkey) {
        let comps = calendar.dateComponents([.year, .month], from: date)
        self.year = comps.year ?? 2000
        self.month = comps.month ?? 1
    }

    init?(string: String) {
        let parts = string.split(separator: "-")
        guard parts.count == 2, let y = Int(parts[0]), let m = Int(parts[1]), (1...12).contains(m) else { return nil }
        self.init(year: y, month: m)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let string = try container.decode(String.self)
        guard let key = MonthKey(string: string) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Geçersiz ay: \(string)")
        }
        self = key
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }

    var id: String { description }

    var description: String { String(format: "%04d-%02d", year, month) }

    private var ordinal: Int { year * 12 + (month - 1) }

    static func < (lhs: MonthKey, rhs: MonthKey) -> Bool { lhs.ordinal < rhs.ordinal }

    func adding(_ months: Int) -> MonthKey {
        let total = ordinal + months
        let y = Int((Double(total) / 12).rounded(.down))
        return MonthKey(year: y, month: total - y * 12 + 1)
    }

    /// `other` ile bu ay arasındaki ay farkı (other - self).
    func distance(to other: MonthKey) -> Int { other.ordinal - ordinal }

    var shortLabel: String { "\(MonthKey.shortNames[month - 1]) \(year % 100)" }
    var longLabel: String { "\(MonthKey.longNames[month - 1]) \(year)" }

    /// Ayın 15'i, grafikler için.
    var midDate: Date {
        Calendar.turkey.date(from: DateComponents(year: year, month: month, day: 15, hour: 12)) ?? Date()
    }

    var startDate: Date {
        Calendar.turkey.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date()
    }

    static func range(from start: MonthKey, through end: MonthKey) -> [MonthKey] {
        guard start <= end else { return [] }
        return (0...start.distance(to: end)).map { start.adding($0) }
    }
}
