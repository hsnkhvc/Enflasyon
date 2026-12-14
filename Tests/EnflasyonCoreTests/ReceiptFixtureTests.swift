import XCTest
@testable import EnflasyonCore

/// Gerçek bir market fişinden (yemek kartı ile ödenen) alınan satırlar.
/// Miktar satırı ("0,920 KG X 119,95 TL") ürün satırından ÖNCE yazılıyor.
final class ReceiptFixtureTests: XCTestCase {
    static let clean = [
        "YEMEK FISI",
        "SUTAS YOGURT KAYMAKS   %1   *129,95",
        "SUTAS YOGURT KAYMAKS   %1   *129,95",
        "0,920 KG X 119,95 TL",
        "M.KABAK KG   %1   *110,35",
        "ULKER ALTINBASAK GRI   %1   *76,95",
        "UNO EKMEK FIRINDAN 4   %1   *114,95",
        "2 ADET X 59,95 TL",
        "ERIKLI SU 5LT   %1   *119,90",
        "1,070 KG X 199,95 TL",
        "K.TAVUK BONFILE   %1   *213,95",
        "0,745 KG X 187,95 TL",
        "M.SALATALIK CENGELKO   %1   *140,02",
        "0,505 KG X 149,95 TL",
        "M.KIVI KG   %1   *75,72",
        "BANDO 500GR MEZGIT F   %1   *479,95",
        "M.DEREOTU ADET   %1   *44,95",
        "M.MAYDANOZ ADET   %1   *29,95",
        "M.ROKA ADET   %1   *49,95",
        "M.MAYDANOZ ADET   %1   *29,95",
        "6 ADET X 9,99 TL",
        "AVOYA MADEN SUYU 200   %1   *59,94",
        "PAREX PISIRME KAGIDI   %20   *99,95",
        "MAYLO HAVLU DEV 1=3   %20   *59,95",
        "0,845 KG X 79,95 TL",
        "M.DOMATES LUKS KG   %1   *67,56",
        "2 ADET X 99,95 TL",
        "M.GOBEK ADET   %1   *199,90",
        "3 ADET X 1,00 TL",
        "KASA POSETI   %20   *3,00",
        "TOPKDV   *47,68",
        "TOPLAM   *2.236,79",
        "YEMEK FISI   *2.236,79",
        "%1   *2.053,37   *20,53   *2.073,90",
        "%20   *135,75   *27,15   *162,90",
    ]

    func testCleanReceiptParsesEveryLine() {
        let r = ReceiptParser.parse(lines: Self.clean)
        XCTAssertEqual(r.items.count, 20)
        XCTAssertEqual(r.total ?? 0, 2236.79, accuracy: 0.001)
        XCTAssertEqual(r.itemsTotal, 2236.79, accuracy: 0.01)
        let kabak = r.items.first { $0.rawText.contains("KABAK") }
        XCTAssertEqual(kabak?.unitPrice ?? 0, 119.95, accuracy: 0.001)
        XCTAssertEqual(kabak?.quantity ?? 0, 0.92, accuracy: 0.001)
        XCTAssertEqual(kabak?.isWeighed, true)
        let su = r.items.first { $0.rawText.contains("ERIKLI") }
        XCTAssertEqual(su?.quantity, 2)
        XCTAssertEqual(su?.unitPrice ?? 0, 59.95, accuracy: 0.001)
    }

    /// OCR "%1" yerine "X1", "Z1", "7.1" gibi okuyabilir; ürün adına karışmamalı.
    func testMisreadVatMarkerIsNotPartOfName() {
        let noisy = Self.clean.map { $0.replacingOccurrences(of: "%20", with: "Z20").replacingOccurrences(of: "%1", with: "X1") }
        let r = ReceiptParser.parse(lines: noisy)
        XCTAssertEqual(r.items.count, 20)
        for item in r.items {
            XCTAssertFalse(item.rawText.hasSuffix(" X1") || item.rawText.hasSuffix(" Z20"), item.rawText)
        }
        XCTAssertEqual(r.itemsTotal, 2236.79, accuracy: 0.01)
    }

    /// "ADET" yanlış okunsa da ("AOET", "ADFT") miktar satırı anlaşılmalı.
    func testMisreadUnitInQuantityLine() {
        let noisy = Self.clean.map { $0.replacingOccurrences(of: "2 ADET X 59,95", with: "2 AOET X 59,95") }
        let r = ReceiptParser.parse(lines: noisy)
        let su = r.items.first { $0.rawText.contains("ERIKLI") }
        XCTAssertEqual(su?.quantity, 2)
        XCTAssertEqual(su?.unitPrice ?? 0, 59.95, accuracy: 0.001)
    }

    func testDisplayNamesAreClean() {
        let names = ReceiptParser.parse(lines: Self.clean).items.map { TextNormalizer.displayName($0.rawText) }
        XCTAssertTrue(names.contains("Kabak"), "\(names)")
        XCTAssertTrue(names.contains("Kivi"), "\(names)")
        XCTAssertTrue(names.contains("Salatalık Çengelköy"), "\(names)")
        XCTAssertTrue(names.contains("Dereotu"), "\(names)")
        XCTAssertTrue(names.contains("Maydanoz"), "\(names)")
        XCTAssertTrue(names.contains("Domates Lüks"), "\(names)")
        XCTAssertTrue(names.contains("Sütaş Yoğurt Kaymaklı"), "\(names)")
        XCTAssertTrue(names.contains("Uno Ekmek Fırından 4"), "\(names)")
        XCTAssertTrue(names.contains("Kasa Poşeti"), "\(names)")
    }

    /// Okunan birim fiyat ile tutar tutmuyorsa (OCR hatası) satır işaretlenir.
    func testQuantityMismatchIsFlagged() {
        var lines = Self.clean
        lines = lines.map { $0.replacingOccurrences(of: "0,505 KG X 149,95", with: "0,505 KG X 148,75") }
        let r = ReceiptParser.parse(lines: lines)
        let kivi = r.items.first { $0.rawText.contains("KIVI") }
        XCTAssertEqual(kivi?.priceMismatch, true)
        let ok = r.items.first { $0.rawText.contains("KABAK") }
        XCTAssertEqual(ok?.priceMismatch, false)
    }
}

final class PriceTargetTests: XCTestCase {
    func testHitWhenPriceAtOrBelowTarget() {
        var ledger = Ledger()
        var product = TrackedProduct(name: "Süt", category: .gida, unit: .litre, packageSize: 1)
        product.targetUnitPrice = 40
        ledger.products.append(product)
        let line = ReceiptLine(rawText: "SUT", quantity: 1, packageSize: 1, unit: .litre, totalPrice: 38, productID: product.id)
        let receipt = Receipt(date: Date(), market: "BİM", lines: [line])
        let hits = PriceTargetDetector.hits(in: receipt, ledger: ledger)
        XCTAssertEqual(hits.count, 1)
        let dearer = ReceiptLine(rawText: "SUT", quantity: 1, packageSize: 1, unit: .litre, totalPrice: 45, productID: product.id)
        XCTAssertTrue(PriceTargetDetector.hits(in: Receipt(date: Date(), market: "BİM", lines: [dearer]), ledger: ledger).isEmpty)
    }

    func testTargetSurvivesCodable() throws {
        var product = TrackedProduct(name: "Süt", category: .gida, unit: .litre, packageSize: 1)
        product.targetUnitPrice = 39.5
        let data = try JSONEncoder().encode(product)
        XCTAssertEqual(try JSONDecoder().decode(TrackedProduct.self, from: data).targetUnitPrice, 39.5)
        let old = try JSONEncoder().encode(TrackedProduct(name: "Su", category: .gida, unit: .litre, packageSize: 1))
        XCTAssertNil(try JSONDecoder().decode(TrackedProduct.self, from: old).targetUnitPrice)
    }
}
