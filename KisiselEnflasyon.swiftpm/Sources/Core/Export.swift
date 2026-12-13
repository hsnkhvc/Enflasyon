import Foundation

/// Excel'de (Türkçe yerel ayar) açılan CSV: ayraç ";" ondalık ",". Dosyaya yazarken başa BOM eklenir.
enum CSVExport {
    /// Metin alanı. Excel'in formül sandığı karakterlerle başlıyorsa başına ' konur (formül enjeksiyonu).
    static func text(_ value: String) -> String {
        var s = value.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
        if let first = s.first, "=+-@\t".contains(first) { s = "'" + s }
        return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Sayı alanı: tırnaksız, formül riski yok.
    static func number(_ value: String) -> String { value }

    static func receiptLines(_ ledger: Ledger) -> String {
        var rows = ["Tarih;Market;Fişteki metin;Ürün;Kategori;Miktar;Paket;Birim;Tutar (TL);Birim fiyat"]
        for r in ledger.receipts.sorted(by: { $0.date < $1.date }) {
            for l in r.lines {
                let p = ledger.product(l.productID)
                rows.append([
                    Fmt.shortDate(r.date), text(r.market), text(l.rawText), text(p?.name ?? ""), text(p?.category.title ?? ""),
                    Fmt.trimmed(l.quantity, maxDigits: 3), Fmt.trimmed(l.packageSize, maxDigits: 3), l.unit.label,
                    Fmt.number(l.totalPrice), l.unitPrice.map { Fmt.number($0) } ?? "",
                ].joined(separator: ";"))
            }
        }
        return rows.joined(separator: "\n")
    }

    static func transactions(_ ledger: Ledger) -> String {
        var rows = ["Tarih;Tür;Kategori;Tutar (TL);Açıklama;Ödeme;Kart;Taksit"]
        let cards = Dictionary(ledger.cards.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        for t in ledger.transactions.sorted(by: { $0.date < $1.date }) {
            let category = ledger.category(t.categoryID)?.name ?? ""
            let plan = ledger.installmentPlans.first { $0.id == t.installmentPlanID }
            let installment = t.installmentIndex.map { i in plan.map { "\(i)/\($0.count)" } ?? "\(i)" } ?? ""
            rows.append([
                Fmt.shortDate(t.date), t.kind == .income ? "Gelir" : "Gider", text(category), Fmt.editable(t.amount),
                text(t.note), t.paymentMethod.title, text(t.cardID.flatMap { cards[$0] } ?? ""), installment,
            ].joined(separator: ";"))
        }
        return rows.joined(separator: "\n")
    }
}

extension Ledger {
    /// Tam yedek: uygulamanın kendi dosya biçimi (JSON).
    func backupData() throws -> Data {
        try Ledger.makeEncoder().encode(self)
    }

    /// Yedek dosyasını okur. Geçerli bir yedek değilse nil; veriye dokunulmaz.
    static func restored(from data: Data) -> Ledger? {
        // Sürüm, okuma sırasında geçiş adımıyla güncellendiği için önce ayrıca okunur.
        struct VersionOnly: Decodable { var version: Int? }
        guard let stored = try? JSONDecoder().decode(VersionOnly.self, from: data),
              (stored.version ?? 1) <= Ledger.currentVersion,
              var ledger = try? Ledger.decode(data) else { return nil }
        ledger.mergeBundledCPI(CPIDefaults.bundled)
        return ledger
    }
}
