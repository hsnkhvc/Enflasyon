import Foundation

/// Fiş metinlerini karşılaştırılabilir hale getirir: büyük harf, Türkçe karakterleri sadeleştirme,
/// market kısaltmalarını açma.
enum TextNormalizer {
    private static let turkishLocale = Locale(identifier: "tr_TR")

    private static let foldMap: [Character: Character] = [
        "Ş": "S", "Ğ": "G", "İ": "I", "I": "I", "Ü": "U", "Ö": "O", "Ç": "C",
        "Â": "A", "Î": "I", "Û": "U", "ı": "I",
    ]

    /// Kısaltma sözlüğü (sadeleştirilmiş harflerle). Market bazlı kısaltmalar zamanla eklenebilir.
    static let abbreviations: [String: String] = [
        "LT": "L", "LITRE": "L", "LTR": "L",
        "GR": "G", "GRAM": "G", "GRM": "G",
        "KILO": "KG", "KGM": "KG",
        "MLT": "ML",
        "AD": "ADET", "ADT": "ADET",
        "PNR": "PINAR", "BYZ": "BEYAZ", "BEYZ": "BEYAZ",
        "YOG": "YOGURT", "YGRT": "YOGURT", "YOGRT": "YOGURT",
        "PEY": "PEYNIR", "PYNR": "PEYNIR", "PEYN": "PEYNIR",
        "EKM": "EKMEK", "DOM": "DOMATES", "SALT": "SALATALIK",
        "DET": "DETERJAN", "DETRJ": "DETERJAN", "CMS": "CAMASIR",
        "BUL": "BULASIK", "BLSK": "BULASIK",
        "SMP": "SAMPUAN", "SAMP": "SAMPUAN",
        "TVK": "TAVUK", "TAV": "TAVUK", "ZYT": "ZEYTIN", "ZEYT": "ZEYTIN",
        "AYC": "AYCICEK", "AYCIC": "AYCICEK",
        "MKRN": "MAKARNA", "MAK": "MAKARNA",
        "CIK": "CIKOLATA", "CIKO": "CIKOLATA", "CKLT": "CIKOLATA",
        "TUV": "TUVALET", "KAG": "KAGIDI", "KAGIT": "KAGIDI",
    ]

    /// Eşleştirmede anlamsız sayılan kelimeler.
    static let stopWords: Set<String> = ["VE", "ILE", "PKT", "PAKET", "KUTU", "SISE", "PET", "CAM", "TNK", "TENEKE"]

    /// "Pınar Süt 1 Lt" → "PINAR SUT 1 LT"
    ///
    /// Latin dışı harf içeren kelimeler (OCR'ın ürettiği Kiril karışık çöp: "Залавqıa") atılır.
    static func fold(_ text: String) -> String { fold(text, dropNonLatin: true) }

    private static func fold(_ text: String, dropNonLatin: Bool) -> String {
        let upper = text.uppercased(with: turkishLocale)
        var out = String()
        out.reserveCapacity(upper.count)
        for token in upper.split(whereSeparator: { $0.isWhitespace }) {
            if dropNonLatin, token.contains(where: { $0.isLetter && !isLatin($0) }) { continue }
            if !out.isEmpty { out.append(" ") }
            for ch in token {
                if let mapped = foldMap[ch] {
                    out.append(mapped)
                } else if ch.isLetter || ch.isNumber {
                    // Diğer aksanlı harfleri sadeleştir.
                    let plain = String(ch).folding(options: [.diacriticInsensitive], locale: turkishLocale)
                    out.append(contentsOf: plain)
                } else if ch == "," || ch == "." || ch == "%" || ch == "*" || ch == "'" || ch == "-" || ch == "/" || ch == ":" {
                    out.append(ch)
                } else {
                    out.append(" ")
                }
            }
        }
        return out.split(separator: " ").joined(separator: " ")
    }

    /// Latin yazısındaki harf mi (Türkçe karakterler dahil)?
    static func isLatin(_ ch: Character) -> Bool {
        ch.unicodeScalars.allSatisfy { $0.value < 0x250 || (0x1E00...0x1EFF).contains($0.value) }
    }

    /// Alias anahtarı olarak kullanılan biçim: sadeleştirilmiş, KDV oranı ve noktalama temizlenmiş.
    static func aliasKey(_ text: String) -> String {
        var folded = fold(text)
        folded = folded.replacingOccurrences(of: "*", with: " ")
        let words = folded.split(separator: " ").filter { !($0.hasPrefix("%") && $0.count <= 3) }
        return words.joined(separator: " ")
    }

    /// Eşleştirme için anlamlı kelimeler: boyut ve sayılar çıkarılmış, kısaltmalar açılmış.
    static func tokens(_ text: String) -> [String] {
        let folded = fold(SizeParser.removingSizes(from: fold(text)))
        var result: [String] = []
        for raw in folded.split(whereSeparator: { $0 == " " || $0 == "." || $0 == "," || $0 == "'" || $0 == "-" || $0 == "/" || $0 == ":" }) {
            var word = String(raw)
            word.removeAll { $0 == "*" || $0 == "%" }
            guard !word.isEmpty, word.contains(where: { $0.isLetter }) else { continue }
            if let expanded = abbreviations[word] { word = expanded }
            guard word.count > 1, !stopWords.contains(word) else { continue }
            if !result.contains(word) { result.append(word) }
        }
        return result
    }

    /// Ekranda gösterilecek düzgün ürün adı: "PINAR SUT 1 LT" → "Pınar Süt 1 lt", "ERIKLI SU 5LT" → "Erikli Su 5lt".
    static func displayName(_ raw: String) -> String {
        var rawWords = aliasKey(raw).split(separator: " ").map(String.init)
        // Manav reyonu öneki ("M.KABAK KG") ve sondaki tartı birimi ("KG", "ADET") ürün adı değildir.
        if rawWords.count > 1, rawWords[0].hasPrefix("M."), rawWords[0].count > 2 {
            rawWords[0] = String(rawWords[0].dropFirst(2))
        } else if rawWords.count > 1, rawWords[0] == "M." {
            rawWords.removeFirst()
        }
        if rawWords.count > 1, ["KG", "ADET"].contains(rawWords[rawWords.count - 1]) { rawWords.removeLast() }
        return rawWords.map { word in
            // "K.TAVUK" gibi noktalı/tireli parçalar ayrı ayrı işlenir.
            var result = String()
            var piece = String()
            func flush() {
                guard !piece.isEmpty else { return }
                if piece.contains(where: { $0.isNumber }) {
                    result += piece.lowercased(with: turkishLocale)
                } else {
                    let proper = TurkishDisplay.lowercase(piece)
                    // Parçanın ilk harfi büyük; kelimenin kendisi tek parçaysa da aynı kural.
                    result += TurkishDisplay.capitalized(proper)
                }
                piece = ""
            }
            for ch in word {
                if ch == "." || ch == "-" || ch == "/" || ch == "'" || ch == "," || ch == ":" {
                    flush()
                    result.append(ch)
                } else {
                    piece.append(ch)
                }
            }
            flush()
            return result
        }.joined(separator: " ")
    }

    /// Eski sürümün adlandırması (her "I" → "ı" oluyordu). Yalnızca bozuk kayıtlı adları onarmak için.
    static func legacyDisplayName(_ raw: String) -> String {
        var folded = fold(raw, dropNonLatin: false).replacingOccurrences(of: "*", with: " ")
        folded = folded.split(separator: " ").filter { !($0.hasPrefix("%") && $0.count <= 3) }.joined(separator: " ")
        return folded.split(separator: " ").map { word -> String in
            let w = String(word)
            if w.contains(where: { $0.isNumber }) { return w.lowercased(with: turkishLocale) }
            return w.prefix(1) + w.dropFirst().lowercased(with: turkishLocale)
        }.joined(separator: " ")
    }
}

/// Ürün adından paket büyüklüğünü çıkarır: "500 G", "1,5 LT", "6X200ML", "30'LU".
enum SizeParser {
    struct Size: Equatable {
        var unit: UnitKind
        var amount: Double
    }

    private static let multipack = try! NSRegularExpression(
        pattern: #"(\d+)\s*[X\*]\s*(\d+(?:[.,]\d+)?)\s*(KG|GRAM|GRM|GR|G|ML|CL|LITRE|LTR|LT|L)(?![A-Z])"#)
    private static let simple = try! NSRegularExpression(
        pattern: #"(\d+(?:[.,]\d+)?)\s*(KG|GRAM|GRM|GR|G|ML|CL|LITRE|LTR|LT|L)(?![A-Z])"#)
    private static let pieces = try! NSRegularExpression(
        pattern: #"(\d+)\s*'?\s*(LI|LU|ADET|ADT|AD)(?![A-Z])"#)

    static func parse(_ text: String) -> Size? {
        let s = TextNormalizer.fold(text)
        let ns = s as NSString
        let full = NSRange(location: 0, length: ns.length)

        if let m = multipack.firstMatch(in: s, range: full),
           let count = Double(ns.substring(with: m.range(at: 1))),
           let each = number(ns.substring(with: m.range(at: 2))),
           let converted = convert(each, unit: ns.substring(with: m.range(at: 3))) {
            return Size(unit: converted.unit, amount: converted.amount * count)
        }
        if let m = simple.firstMatch(in: s, range: full),
           let value = number(ns.substring(with: m.range(at: 1))),
           let converted = convert(value, unit: ns.substring(with: m.range(at: 2))) {
            return converted
        }
        if let m = pieces.firstMatch(in: s, range: full),
           let value = Double(ns.substring(with: m.range(at: 1))), value > 0 {
            return Size(unit: .adet, amount: value)
        }
        return nil
    }

    static func removingSizes(from text: String) -> String {
        var s = text
        for regex in [multipack, simple, pieces] {
            let ns = s as NSString
            s = regex.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: ns.length), withTemplate: " ")
        }
        return s
    }

    private static func number(_ s: String) -> Double? {
        Double(s.replacingOccurrences(of: ",", with: "."))
    }

    private static func convert(_ value: Double, unit: String) -> Size? {
        guard value > 0 else { return nil }
        switch unit {
        case "KG": return Size(unit: .kg, amount: value)
        case "G", "GR", "GRM", "GRAM": return Size(unit: .kg, amount: value / 1000)
        case "ML": return Size(unit: .litre, amount: value / 1000)
        case "CL": return Size(unit: .litre, amount: value / 100)
        case "L", "LT", "LTR", "LITRE": return Size(unit: .litre, amount: value)
        default: return nil
        }
    }
}

/// Anahtar kelimelerle kategori tahmini. Kullanıcı her zaman düzeltebilir.
enum CategoryGuesser {
    private static let keywords: [(ProductCategory, [String])] = [
        (.temizlik, ["DETERJAN", "CAMASIR", "BULASIK", "YUMUSATICI", "CAMASIR SUYU", "TUVALET", "KAGIDI", "PECETE",
                     "HAVLU", "TEMIZLEYICI", "SUNGER", "COP", "TORBA", "ARAP SABUNU", "KIREC", "OMO", "ARIEL", "PERSIL",
                     "FAIRY", "PRIL", "CIF", "DOMESTOS", "PERWOLL", "ABC", "BINGO", "SELPAK", "SOLO", "FINISH"]),
        (.kisiselBakim, ["SAMPUAN", "SABUN", "DIS", "MACUN", "FIRCA", "DEODORANT", "DEO", "PARFUM", "KREM",
                         "TRAS", "JILET", "BEZ", "PED", "ISLAK MENDIL", "MENDIL", "LOSYON", "DUS JELI", "COLGATE",
                         "SIGNAL", "ELIDOR", "NIVEA", "DOVE", "PANTENE", "PRIMA", "MOLFIX", "ORKID"]),
        (.icecek, ["SU", "MADEN", "SODA", "KOLA", "COLA", "GAZOZ", "MEYVE SUYU", "AYRAN", "CAY", "KAHVE", "NESCAFE",
                   "SALGAM", "LIMONATA", "ICE TEA", "ENERJI", "CAYKUR", "LIPTON", "ERIKLI", "HAMIDIYE", "KIZILAY"]),
        (.ev, ["PIL", "AMPUL", "FOLYO", "STRECH", "STREC", "BUZDOLABI POSETI", "MUM", "KIBRIT", "CAKMAK", "BARDAK", "TABAK"]),
    ]

    static func guess(_ text: String) -> ProductCategory {
        let words = Set(TextNormalizer.tokens(text))
        let folded = " " + TextNormalizer.fold(text) + " "
        for (category, list) in keywords {
            for key in list {
                if key.contains(" ") {
                    if folded.contains(" \(key) ") { return category }
                } else if words.contains(key) {
                    return category
                }
            }
        }
        return .gida
    }
}
