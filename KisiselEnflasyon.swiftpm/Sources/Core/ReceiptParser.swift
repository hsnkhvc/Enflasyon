import Foundation

/// OCR'dan gelen bir metin kutusu (Vision koordinatları: 0-1, orijin sol alt).
struct OCRTextBox: Sendable {
    var text: String
    var minX: Double
    var midY: Double
    var height: Double
}

enum OCRLineGrouper {
    /// Aynı satırdaki kutuları birleştirir; fişlerde ürün adı ve fiyat çoğu zaman ayrı kutu olarak okunur.
    static func lines(from boxes: [OCRTextBox]) -> [String] {
        let sorted = boxes.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
            .sorted { $0.midY > $1.midY }
        var rows: [[OCRTextBox]] = []
        for box in sorted {
            if var last = rows.last, let anchor = last.first {
                let tolerance = min(anchor.height, box.height) * 0.6
                if abs(anchor.midY - box.midY) <= tolerance {
                    last.append(box)
                    rows[rows.count - 1] = last
                    continue
                }
            }
            rows.append([box])
        }
        return rows.map { row in
            row.sorted { $0.minX < $1.minX }.map(\.text).joined(separator: "  ")
        }
    }
}

struct ParsedItem: Equatable, Sendable {
    var rawText: String
    /// Paket adedi veya tartılan üründe kg.
    var quantity: Double
    var unitPrice: Double?
    var totalPrice: Double
    var isWeighed: Bool
    /// Miktar × birim fiyat, satır tutarıyla uyuşmuyor: fişte bir sayı yanlış okunmuş olabilir.
    var priceMismatch: Bool = false
}

struct ParsedReceipt: Equatable, Sendable {
    var market: String?
    var date: Date?
    var total: Double?
    var items: [ParsedItem]

    var itemsTotal: Double { items.reduce(0) { $0 + $1.totalPrice } }
}

/// Türk yazar kasa (ÖKC) fişlerini satır satır çözer.
///
/// Tipik biçim:
/// ```
/// MIGROS TICARET A.S.
/// TARIH: 12.12.2026   SAAT: 14:32
/// 2 X 17,25
/// PINAR SUT 1 LT        %1   *34,50
/// 0,765 KG X 60,00
/// DOMATES KG            %1   *45,90
/// TOPKDV                     *0,79
/// TOPLAM                    *80,40
/// ```
enum ReceiptParser {
    static let knownMarkets: [(name: String, keys: [String])] = [
        ("BİM", ["BIM BIRLESIK", "BIM A.S", "BIM AS", " BIM "]),
        ("A101", ["A101", "A 101", "YENI MAGAZACILIK"]),
        ("ŞOK", ["SOK MARKETLER", " SOK "]),
        ("Migros", ["MIGROS", "MACROCENTER"]),
        ("CarrefourSA", ["CARREFOURSA", "CARREFOUR"]),
        ("Hakmar", ["HAKMAR"]),
        ("File", ["FILE MARKET", " FILE "]),
        ("Metro", ["METRO GROSMARKET", "METRO "]),
        ("Tarım Kredi", ["TARIM KREDI"]),
        ("Bizim Toptan", ["BIZIM TOPTAN"]),
    ]

    private static let amountRegex = try! NSRegularExpression(
        pattern: #"([\*\-]?)\s*(\d{1,3}(?:[.\s]\d{3})*[.,]\d{2}|\d+[.,]\d{2})\s*$"#)
    private static let quantityRegex = try! NSRegularExpression(
        pattern: #"^\s*(\d+(?:[.,]\d{1,3})?)\s*([A-Z]{1,4})?\.?\s*[X\*]\s*(\d+(?:[.,]\d{1,2})?)"#)
    private static let dateRegex = try! NSRegularExpression(
        pattern: #"(\d{2})[./-](\d{2})[./-](\d{4}|\d{2})"#)
    private static let timeRegex = try! NSRegularExpression(pattern: #"(\d{2}):(\d{2})"#)
    private static let vatRegex = try! NSRegularExpression(pattern: #"%\s?\d{1,2}\b"#)

    private static let skipKeys = ["KDV", "FIS NO", "FIS", "TARIH", "SAAT", "VKN", "V.D", "VD.", "VERGI", "MERSIS",
                                   "TEL", "ADRES", "KASIYER", "KASA", "NAKIT", "KREDI", "KART", "PARA USTU", "Z NO",
                                   "EKU", "ONAY", "BANKA", "POS", "TERMINAL", "TESEKKUR", "IADE", "BELGE", "ETTN",
                                   "MAGAZA", "SUBE", "NO:", "PUAN", "MONEY", "BONUS", "WORLD", "MAXIMUM", "PARAF"]

    static func parse(lines rawLines: [String], calendar: Calendar = .turkey) -> ParsedReceipt {
        var result = ParsedReceipt(market: nil, date: nil, total: nil, items: [])
        let lines = rawLines.map { TextNormalizer.fold($0) }.filter { !$0.isEmpty }

        result.market = detectMarket(lines)
        result.date = detectDate(lines, calendar: calendar)

        var items: [ParsedItem] = []
        var itemHasQuantity: [Bool] = []
        var pending: (qty: Double, unitPrice: Double, weighed: Bool)?
        var reachedTotals = false

        for line in lines {
            // Toplam satırları: ürün listesinin sonu.
            if let key = totalKey(in: line) {
                if !reachedTotals { reachedTotals = !items.isEmpty }
                if key == "TOPLAM", !line.contains("ARA"), !line.contains("KDV"),
                   let amount = trailingAmount(in: line)?.value {
                    result.total = amount
                    reachedTotals = true
                }
                continue
            }
            if reachedTotals { continue }

            // Miktar satırı: "2 X 17,25" veya "0,765 KG X 60,00"
            if let q = quantityLine(line) {
                if let lastIndex = items.indices.last, !itemHasQuantity[lastIndex],
                   matches(q.qty * q.unitPrice, items[lastIndex].totalPrice),
                   pending == nil {
                    items[lastIndex].quantity = q.qty
                    items[lastIndex].unitPrice = q.unitPrice
                    items[lastIndex].isWeighed = q.weighed
                    itemHasQuantity[lastIndex] = true
                } else {
                    pending = q
                }
                continue
            }

            guard let amount = trailingAmount(in: line) else { continue }
            var name = String(line.prefix(amount.location))
            name = vatRegex.stringByReplacingMatches(in: name, range: NSRange(location: 0, length: (name as NSString).length), withTemplate: " ")
            name = name.replacingOccurrences(of: "*", with: " ")
                .split(separator: " ").joined(separator: " ")
                .trimmingCharacters(in: CharacterSet(charactersIn: " .:-"))

            name = strippingVatMarker(name)

            // İndirim satırı: bir önceki ürüne uygulanır.
            if isDiscount(name) || amount.negative {
                if let lastIndex = items.indices.last {
                    items[lastIndex].totalPrice = max(0, items[lastIndex].totalPrice - amount.value)
                }
                continue
            }

            let letters = name.filter { $0.isLetter }.count
            guard letters >= 2 else { continue }
            if skipKeys.contains(where: { name.contains($0) }) && letters < 25 && isMetadata(name) { continue }

            var item = ParsedItem(rawText: name, quantity: 1, unitPrice: nil, totalPrice: amount.value, isWeighed: false)
            var hasQty = false
            if let p = pending {
                item.quantity = p.qty
                item.unitPrice = p.unitPrice
                item.isWeighed = p.weighed
                hasQty = true
                pending = nil
            }
            items.append(item)
            itemHasQuantity.append(hasQty)
        }

        for i in items.indices {
            if let unit = items[i].unitPrice,
               abs(items[i].quantity * unit - items[i].totalPrice) > max(0.05, items[i].totalPrice * 0.002) {
                items[i].priceMismatch = true
            }
        }
        result.items = items
        return result
    }

    /// OCR bazen "%1" yerine "X1", "Z1", "7.1" okur; ad sonunda kalan KDV işaretini atar.
    private static let vatRates: Set<Int> = [1, 8, 10, 18, 20]
    static func strippingVatMarker(_ name: String) -> String {
        var words = name.split(separator: " ").map(String.init)
        guard words.count > 1, let last = words.last else { return name }
        let digits = last.drop(while: { !$0.isNumber })
        let prefix = last.prefix(while: { !$0.isNumber })
        if prefix.count == 1, ["X", "Z", "7", "#", "&"].contains(String(prefix)),
           let rate = Int(digits), vatRates.contains(rate) {
            words.removeLast()
        }
        return words.joined(separator: " ")
    }

    /// Satırdaki kelimeler (harf/rakam dizileri). "TEL:0212" → ["TEL", "0212"], "KASIYER01" → ["KASIYER"].
    private static func words(_ text: String) -> [String] {
        text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map { word in
            let w = String(word)
            let trimmed = w.prefix { !$0.isNumber }
            return trimmed.isEmpty ? w : String(trimmed)
        }
    }

    /// Toplam satırı mı? "TUTAR" yalnızca satırın başındaysa sayılır; "INDIRIM TUTARI" gibi satırlar
    /// ürün listesinin ortasında da çıkabilir.
    private static func totalKey(in line: String) -> String? {
        if let key = ["TOPLAM", "TOPKDV", "TOP KDV"].first(where: { line.contains($0) }) { return key }
        return words(line).first == "TUTAR" ? "TUTAR" : nil
    }

    /// İndirim satırı mı? "IND" yalnızca tek başına bir kelimeyse indirim kısaltmasıdır ("INDOMIE" değil).
    private static func isDiscount(_ name: String) -> Bool {
        if name.contains("INDIRIM") { return true }
        let first = words(name).first ?? ""
        return ["IND", "INDR", "INDIR"].contains(first)
    }

    /// Ürün adı gibi görünmeyen bilgi satırları. Anahtarlar tam kelime olarak aranır; böylece
    /// "KASAR PEYNIRI" (KASA), "KARTON BARDAK" (KART) veya "POSET" (POS) ürün olarak kalır.
    private static func isMetadata(_ name: String) -> Bool {
        let metaOnly = ["KDV", "FIS NO", "TARIH", "SAAT", "VKN", "V.D", "VERGI", "MERSIS", "TEL", "KASIYER", "NAKIT",
                        "KREDI KARTI", "KART", "PARA USTU", "Z NO", "EKU", "ONAY", "BANKA", "POS", "PUAN", "MONEY",
                        "BONUS", "WORLD", "MAXIMUM", "PARAF", "BELGE", "IADE", "KASA", "TERMINAL", "ETTN"]
        // Bu anahtarlarla başlayan ürün adı olmadığından bitişik yazımlar da yakalanır ("PUANINIZ", "BONUSKART").
        let prefixKeys = ["KDV", "VERGI", "MERSIS", "KASIYER", "NAKIT", "PUAN", "MONEY", "BONUS", "WORLD", "MAXIMUM",
                          "TERMINAL", "ETTN"]
        let wordList = words(name)
        let wordSet = Set(wordList)
        // "KASA POSETI" bir üründür; "KASA" tek başına kasa numarası satırıdır.
        if !wordSet.isDisjoint(with: ["POSET", "POSETI", "TORBA", "CANTA"]) { return false }
        if wordList.contains(where: { w in prefixKeys.contains { w.hasPrefix($0) } }) { return true }
        return metaOnly.contains { key in
            key.contains(where: { !$0.isLetter }) ? name.contains(key) : wordSet.contains(key)
        }
    }

    private static func matches(_ a: Double, _ b: Double) -> Bool {
        abs(a - b) <= max(0.06, b * 0.01)
    }

    static func detectMarket(_ foldedLines: [String]) -> String? {
        let head = foldedLines.prefix(10).map { " \($0) " }
        let all = foldedLines.map { " \($0) " }
        for scope in [head, all] {
            for market in knownMarkets {
                if scope.contains(where: { line in market.keys.contains { line.contains($0) } }) {
                    return market.name
                }
            }
        }
        return nil
    }

    static func detectDate(_ foldedLines: [String], calendar: Calendar) -> Date? {
        for line in foldedLines {
            let ns = line as NSString
            guard let m = dateRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
                  let d = Int(ns.substring(with: m.range(at: 1))),
                  let mo = Int(ns.substring(with: m.range(at: 2))),
                  var y = Int(ns.substring(with: m.range(at: 3))),
                  (1...31).contains(d), (1...12).contains(mo) else { continue }
            if y < 100 { y += 2000 }
            var comps = DateComponents(year: y, month: mo, day: d, hour: 12)
            if let t = timeRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
               let h = Int(ns.substring(with: t.range(at: 1))), let mi = Int(ns.substring(with: t.range(at: 2))),
               h < 24, mi < 60 {
                comps.hour = h
                comps.minute = mi
            }
            return calendar.date(from: comps)
        }
        return nil
    }

    static func parseNumber(_ s: String) -> Double? {
        var text = s.replacingOccurrences(of: " ", with: "")
        // Son ayraç ondalık ayraçtır; öncekiler binlik.
        if let lastSep = text.lastIndex(where: { $0 == "," || $0 == "." }) {
            let intPart = text[..<lastSep].filter { $0.isNumber }
            let frac = text[text.index(after: lastSep)...]
            text = "\(intPart).\(frac)"
        }
        return Double(text)
    }

    private static func trailingAmount(in line: String) -> (value: Double, location: Int, negative: Bool)? {
        let ns = line as NSString
        guard let m = amountRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
              let value = parseNumber(ns.substring(with: m.range(at: 2))) else { return nil }
        let sign = ns.substring(with: m.range(at: 1))
        return (value, m.range.location, sign == "-")
    }

    private static func quantityLine(_ line: String) -> (qty: Double, unitPrice: Double, weighed: Bool)? {
        let ns = line as NSString
        guard let m = quantityRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { return nil }
        // Satırda harf ağırlıklı bir ürün adı varsa bu bir miktar satırı değildir.
        let rest = ns.substring(from: m.range.location + m.range.length)
        if rest.filter({ $0.isLetter }).count > 3 { return nil }
        let qtyText = ns.substring(with: m.range(at: 1))
        guard let qty = parseNumber(qtyText.contains(",") || qtyText.contains(".") ? qtyText : qtyText + ",0"),
              let price = parseNumber(ns.substring(with: m.range(at: 3))), qty > 0, price > 0 else { return nil }
        let unit = m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : ""
        let weighed = unit == "KG" || unit == "LT" || unit == "L" || unit == "KO" || qty != qty.rounded()
        return (qty, price, weighed)
    }
}

/// Ürün olarak alınmayan ama tutar içeren fiş satırı (ör. adı bir üst satıra taşmış ürün).
struct SkippedLine: Identifiable, Hashable, Sendable {
    var id = UUID()
    /// Üstteki tutarsız satırdan tahmin edilen ürün adı; yoksa boş.
    var name: String
    var amount: Double
    /// Fişteki satırın okunan metni.
    var rawText: String
}

extension ReceiptParser {
    /// Ürün listesinde atlanan tutar satırlarını bulur: yalnızca tutar içeren ("*45,90") satırlar.
    /// Uzun ürün adları fişte iki satıra bölünür; adı üstteki tutarsız satırdan tahmin edilir.
    /// KDV, toplam, indirim ve bilgi satırları dahil edilmez.
    static func skippedLines(rawLines: [String], parsed: ParsedReceipt, calendar: Calendar = .turkey) -> [SkippedLine] {
        let lines = rawLines.map { TextNormalizer.fold($0) }.filter { !$0.isEmpty }
        var result: [SkippedLine] = []
        var lastNameOnly: String?
        var seenItem = false
        let known = Set(parsed.items.map(\.rawText))

        for line in lines {
            if totalKey(in: line) != nil {
                if seenItem { break }
                continue
            }
            if quantityLine(line) != nil { continue }

            guard let amount = trailingAmount(in: line) else {
                // Tutarsız satır: ürün adının devamı olabilir.
                let letters = line.filter { $0.isLetter }.count
                let digits = line.filter { $0.isNumber }.count
                if letters >= 4, digits <= letters, !isMetadata(line), detectDate([line], calendar: calendar) == nil {
                    lastNameOnly = line
                } else {
                    lastNameOnly = nil
                }
                continue
            }

            var name = String(line.prefix(amount.location))
            name = vatRegex.stringByReplacingMatches(in: name, range: NSRange(location: 0, length: (name as NSString).length), withTemplate: " ")
            name = name.replacingOccurrences(of: "*", with: " ")
                .split(separator: " ").joined(separator: " ")
                .trimmingCharacters(in: CharacterSet(charactersIn: " .:-"))

            name = strippingVatMarker(name)
            if isDiscount(name) || amount.negative { lastNameOnly = nil; continue }
            let letters = name.filter { $0.isLetter }.count
            if letters >= 2 {
                // Normal ürün (ya da bilgi satırı): zaten ayrıştırıldı.
                if known.contains(name) { seenItem = true }
                lastNameOnly = nil
                continue
            }
            guard amount.value > 0 else { continue }
            result.append(SkippedLine(name: lastNameOnly ?? "", amount: amount.value, rawText: line))
            lastNameOnly = nil
        }
        return result
    }
}
