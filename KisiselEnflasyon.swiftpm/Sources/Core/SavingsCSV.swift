import Foundation

/// Birikimleri CSV olarak dışa/içe aktarma. Excel'de (Türkçe) açılır: ayraç ";" ondalık ",".
enum SavingsCSV {
    static let header = "Varlık;Ad;Miktar;Birim maliyet (TL);Tarih;Not"

    struct ImportResult: Equatable {
        var holdings: [SavingsHolding]
        /// Okunamayan satır sayısı.
        var invalid: Int
    }

    private static func formatter(_ calendar: Calendar) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }

    static func export(_ holdings: [SavingsHolding], calendar: Calendar = .turkey) -> String {
        let f = formatter(calendar)
        f.dateFormat = "dd.MM.yyyy"
        var rows = [header]
        for h in holdings.sorted(by: { $0.date < $1.date }) {
            rows.append([
                CSVExport.text(h.asset.title), CSVExport.text(h.name), Fmt.editable(h.quantity), Fmt.editable(h.unitCost),
                f.string(from: h.date), CSVExport.text(h.note),
            ].joined(separator: ";"))
        }
        return rows.joined(separator: "\n")
    }

    /// CSV metnini okur. Başlık satırı zorunlu değildir; ilk hücresi bir varlık adı değilse başlık sayılır.
    static func parse(_ text: String, calendar: Calendar = .turkey) -> ImportResult {
        var body = text
        if body.hasPrefix("\u{FEFF}") { body.removeFirst() }
        let lines = body.split(whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }).map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let first = lines.first else { return ImportResult(holdings: [], invalid: 0) }
        let delimiter: Character = first.filter { $0 == ";" }.count >= first.filter { $0 == "," }.count ? ";" : ","
        var result: [SavingsHolding] = []
        var invalid = 0
        for (index, line) in lines.enumerated() {
            let cells = split(line, delimiter: delimiter)
            if index == 0, asset(from: cells.first ?? "") == nil { continue } // başlık
            guard cells.count >= 5,
                  let asset = asset(from: cells[0]),
                  let quantity = Money.parse(cells[2]), quantity > 0,
                  let cost = Money.parse(cells[3]), cost >= 0,
                  let date = parseDate(cells[4], calendar: calendar) else {
                invalid += 1
                continue
            }
            result.append(SavingsHolding(asset: asset, name: cells[1], quantity: quantity, unitCost: cost, date: date,
                                         note: cells.count > 5 ? cells[5] : ""))
        }
        return ImportResult(holdings: result, invalid: invalid)
    }

    /// Dışa aktarmada formül koruması için eklenen baştaki ' işaretini geri alır.
    private static func clean(_ cell: String) -> String {
        var s = cell.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("'"), let second = s.dropFirst().first, "=+-@\t".contains(second) { s.removeFirst() }
        return s
    }

    static func asset(from text: String) -> SavingsAsset? {
        let key = TextNormalizer.fold(clean(text))
        guard !key.isEmpty else { return nil }
        return SavingsAsset.allCases.first { TextNormalizer.fold($0.title) == key || TextNormalizer.fold($0.rawValue) == key }
    }

    static func parseDate(_ text: String, calendar: Calendar) -> Date? {
        let s = text.trimmingCharacters(in: .whitespaces)
        for format in ["dd.MM.yyyy", "d.M.yyyy", "yyyy-MM-dd", "dd/MM/yyyy"] {
            let f = formatter(calendar)
            f.dateFormat = format
            if let d = f.date(from: s) { return calendar.date(bySettingHour: 12, minute: 0, second: 0, of: d) ?? d }
        }
        return nil
    }

    /// Tırnaklı alanları ("a;b", "" ile kaçış) destekleyen basit ayırıcı.
    static func split(_ line: String, delimiter: Character) -> [String] {
        var cells: [String] = []
        var current = ""
        var inQuotes = false
        var iterator = line.makeIterator()
        var pending: Character?
        while let ch = pending ?? iterator.next() {
            pending = nil
            if inQuotes {
                if ch == "\"" {
                    if let next = iterator.next() {
                        if next == "\"" { current.append("\"") } else { inQuotes = false; pending = next }
                    } else {
                        inQuotes = false
                    }
                } else {
                    current.append(ch)
                }
            } else if ch == "\"" {
                inQuotes = true
            } else if ch == delimiter {
                cells.append(clean(current))
                current = ""
            } else {
                current.append(ch)
            }
        }
        cells.append(clean(current))
        return cells
    }
}

extension Ledger {
    /// İçe aktarılan birikimleri ekler. Aynı varlık, miktar, maliyet ve gün zaten varsa tekrar eklenmez.
    /// Eklenen ve atlanan (tekrar) sayısını döner.
    @discardableResult
    mutating func importHoldings(_ incoming: [SavingsHolding], calendar: Calendar = .turkey) -> (added: Int, duplicates: Int) {
        var added = 0
        var duplicates = 0
        for h in incoming {
            let same = holdings.contains {
                $0.asset == h.asset && $0.quantity == h.quantity && $0.unitCost == h.unitCost
                    && calendar.isDate($0.date, inSameDayAs: h.date)
            }
            if same { duplicates += 1; continue }
            holdings.append(h)
            added += 1
        }
        return (added, duplicates)
    }
}
