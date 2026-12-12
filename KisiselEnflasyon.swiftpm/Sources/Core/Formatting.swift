import Foundation

/// Türkçe sayı, yüzde ve para biçimleri.
enum Fmt {
    /// Platformdan bağımsız Türkçe sayı biçimi: 1249.9 → "1.249,90"
    static func number(_ value: Double, digits: Int = 2) -> String {
        guard value.isFinite else { return "—" }
        let raw = String(format: "%.\(max(digits, 0))f", abs(value))
        let parts = raw.split(separator: ".", maxSplits: 1)
        var intPart = String(parts[0])
        var grouped = ""
        while intPart.count > 3 {
            grouped = "." + intPart.suffix(3) + grouped
            intPart = String(intPart.dropLast(3))
        }
        grouped = intPart + grouped
        let sign = value < 0 && raw.contains(where: { $0 != "0" && $0 != "." }) ? "-" : ""
        return sign + grouped + (parts.count > 1 ? "," + parts[1] : "")
    }

    /// 0.2973 → "%29,7"
    static func percent(_ fraction: Double?, digits: Int = 1) -> String {
        guard let fraction, fraction.isFinite else { return "—" }
        let v = fraction * 100
        return (v < 0 ? "-%" : "%") + number(abs(v), digits: digits)
    }

    /// 0.031 → "+%3,1"
    static func signedPercent(_ fraction: Double?, digits: Int = 1) -> String {
        guard let fraction, fraction.isFinite else { return "—" }
        return (fraction > 0 ? "+" : "") + percent(fraction, digits: digits)
    }

    /// Yüzde puan farkı: 0.042 → "4,2 puan"
    static func points(_ fraction: Double) -> String {
        number(abs(fraction * 100), digits: 1) + " puan"
    }

    static func tl(_ value: Double?) -> String {
        guard let value else { return "—" }
        return number(value) + " TL"
    }

    static func unitPrice(_ value: Double?, unit: UnitKind) -> String {
        guard let value else { return "—" }
        return number(value) + " TL/" + unit.label
    }

    /// Paket büyüklüğü: 0.5 kg → "500 g", 1.5 L → "1,5 L", 30 adet → "30 adet"
    static func size(_ amount: Double, unit: UnitKind) -> String {
        switch unit {
        case .kg: return amount < 1 ? trimmed(amount * 1000) + " g" : trimmed(amount) + " kg"
        case .litre: return amount < 1 ? trimmed(amount * 1000) + " ml" : trimmed(amount) + " L"
        case .adet: return trimmed(amount) + " adet"
        }
    }

    static func quantity(_ q: Double, weighed: Bool, unit: UnitKind) -> String {
        weighed ? trimmed(q, maxDigits: 3) + " " + unit.label : trimmed(q) + " adet"
    }

    /// Gereksiz sıfırları atar: 2.0 → "2", 0.765 → "0,765"
    static func trimmed(_ v: Double, maxDigits: Int = 2) -> String {
        var text = number(v, digits: maxDigits)
        if text.contains(",") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(",") { text.removeLast() }
        }
        return text
    }

    static func date(_ d: Date) -> String {
        let c = Calendar.turkey.dateComponents([.day, .month, .year], from: d)
        return "\(c.day ?? 1) \(MonthKey.longNames[(c.month ?? 1) - 1]) \(c.year ?? 2000)"
    }

    static func shortDate(_ d: Date) -> String {
        let c = Calendar.turkey.dateComponents([.day, .month, .year], from: d)
        return String(format: "%02d.%02d.%04d", c.day ?? 1, c.month ?? 1, c.year ?? 2000)
    }
}
