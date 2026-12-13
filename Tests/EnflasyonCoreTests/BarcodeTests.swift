import XCTest
@testable import EnflasyonCore

final class BarcodeTests: XCTestCase {
    func testNormalizeValidCodes() {
        XCTAssertEqual(Barcode.normalize("4006381333931"), "4006381333931")      // EAN-13
        XCTAssertEqual(Barcode.normalize("4006 3813-33931"), "4006381333931")
        XCTAssertEqual(Barcode.normalize("96385074"), "96385074")                // EAN-8
        XCTAssertEqual(Barcode.normalize("036000291452"), "0036000291452")       // UPC-A → EAN-13
    }

    func testRejectsInvalid() {
        XCTAssertNil(Barcode.normalize("4006381333932"))
        XCTAssertNil(Barcode.normalize("12345"))
        XCTAssertNil(Barcode.normalize("ABC"))
        XCTAssertNil(Barcode.normalize(""))
    }

    func testAssignBarcodeIsUnique() {
        var l = Ledger()
        let a = TrackedProduct(name: "Süt", category: .gida, unit: .litre, packageSize: 1)
        let b = TrackedProduct(name: "Ayran", category: .icecek, unit: .litre, packageSize: 1)
        l.products = [a, b]
        XCTAssertTrue(l.assignBarcode("4006381333931", to: a.id))
        XCTAssertEqual(l.product(barcode: "4006381333931")?.id, a.id)
        XCTAssertTrue(l.assignBarcode("4006381333931", to: b.id))
        XCTAssertNil(l.product(a.id)?.barcode)
        XCTAssertEqual(l.product(barcode: "4006381333931")?.id, b.id)
        XCTAssertFalse(l.assignBarcode("123", to: a.id))
        XCTAssertTrue(l.assignBarcode(nil, to: b.id))
        XCTAssertNil(l.product(barcode: "4006381333931"))
    }

    func testMergeKeepsBarcode() {
        var l = Ledger()
        let a = TrackedProduct(name: "Süt", category: .gida, unit: .litre, packageSize: 1, barcode: "4006381333931")
        let b = TrackedProduct(name: "SÜT 1L", category: .gida, unit: .litre, packageSize: 1)
        l.products = [a, b]
        l.merge(a.id, into: b.id)
        XCTAssertEqual(l.product(b.id)?.barcode, "4006381333931")
    }

    func testMarketFiyatiQuery() {
        XCTAssertEqual(MarketFiyati.searchQuery(for: "SÜT 1 LT TAM YAĞLI"), "süt tam yağlı")
        XCTAssertEqual(MarketFiyati.searchQuery(for: "Çaykur Rize 1000g"), "çaykur rize")
        let url = MarketFiyati.searchURL(for: "Süt 1 L").absoluteString
        XCTAssertTrue(url.hasPrefix("https://marketfiyati.org.tr/ara?q="), url)
        XCTAssertEqual(MarketFiyati.searchURL(for: "500 g"), MarketFiyati.home)
    }
}

final class ProductNameTests: XCTestCase {
    func testDisplayNameTurkishLetters() {
        XCTAssertEqual(TextNormalizer.displayName("ERIKLI SU 5LT"), "Erikli Su 5lt")
        XCTAssertEqual(TextNormalizer.displayName("K.TAVUK BONFILE"), "K.Tavuk Bonfile")
        XCTAssertEqual(TextNormalizer.displayName("SUTAS YOGURT KAYMAKS"), "Sütaş Yoğurt Kaymaks")
        XCTAssertEqual(TextNormalizer.displayName("PINAR SUT 1 LT"), "Pınar Süt 1 Lt")
        XCTAssertEqual(TextNormalizer.displayName("ULKER ALTINBASAK GRI"), "Ülker Altınbaşak Gri")
        XCTAssertEqual(TextNormalizer.displayName("UNAL FIRINDAN 4"), "Unal Fırından 4")
        XCTAssertEqual(TextNormalizer.displayName("M.SALATALIK CENGELKOY"), "M.Salatalık Çengelköy")
    }

    func testHarmonyForUnknownWords() {
        XCTAssertEqual(TurkishDisplay.harmonyLowercase("KALITE"), "kalite")
        XCTAssertEqual(TurkishDisplay.harmonyLowercase("TIRNAK"), "tırnak")
        XCTAssertEqual(TurkishDisplay.harmonyLowercase("LIMON"), "limon")
        XCTAssertEqual(TurkishDisplay.harmonyLowercase("KASIK"), "kasık")
        XCTAssertEqual(TurkishDisplay.harmonyLowercase("ERIKLI"), "erikli")
    }

    func testCyrillicNoiseIsDropped() {
        XCTAssertEqual(TextNormalizer.fold("ERIKLI SU 5LT ЗАЛАВQIA"), "ERIKLI SU 5LT")
        XCTAssertEqual(TextNormalizer.displayName("Erikli Su 5lt Залавqıa"), "Erikli Su 5lt")
        let parsed = ReceiptParser.parse(lines: ["ERIKLI SU 5LT ЗАЛАВQIA  %1  *10,00", "TOPLAM *10,00"])
        XCTAssertEqual(parsed.items.first?.rawText, "ERIKLI SU 5LT")
    }

    func testSameNewProductTwiceOnOneReceiptCreatesOneProduct() {
        var l = Ledger()
        func line() -> LineDraft {
            LineDraft(rawText: "SUTAS YOGURT KAYMAKS", name: "Sütaş Yoğurt Kaymaks", productID: nil, matchKind: .new,
                      category: .gida, unit: .adet, packageSize: 1, isWeighed: false, quantity: 1, totalPrice: 129.95)
        }
        let draft = ReceiptDraft(date: Date(), market: "BİM", total: nil, lines: [line(), line()], isManual: false)
        l.commit(draft)
        XCTAssertEqual(l.products.count, 1)
        XCTAssertEqual(l.receipts.first?.lines.count, 2)
        XCTAssertEqual(Set(l.receipts.first!.lines.compactMap(\.productID)).count, 1)
    }

    func testMergeDuplicatesAndRepairNames() {
        var l = Ledger()
        let raw = "ERIKLI SU 5LT ЗАЛАВQIA"      // eski sürüm Kiril kısmını da tutuyordu
        let a = TrackedProduct(name: "Erıklı Su 5lt Залавqıa", category: .icecek, unit: .litre, packageSize: 5,
                               createdAt: Date(timeIntervalSince1970: 1))
        let b = TrackedProduct(name: "Erikli Su 5lt", category: .icecek, unit: .litre, packageSize: 5,
                               createdAt: Date(timeIntervalSince1970: 2))
        let custom = TrackedProduct(name: "Benim adım", category: .gida, unit: .adet, packageSize: 1)
        l.products = [a, b, custom]
        l.receipts = [Receipt(date: Date(), market: "BİM", total: 10, lines: [
            ReceiptLine(rawText: raw, quantity: 1, packageSize: 5, unit: .litre, totalPrice: 10, productID: a.id),
            ReceiptLine(rawText: "SUTAS YOGURT", quantity: 1, packageSize: 1, unit: .adet, totalPrice: 5, productID: custom.id),
        ], imageFileName: nil, isManual: false)]
        XCTAssertEqual(l.repairProductNames(), 1)
        XCTAssertEqual(l.product(a.id)?.name, "Erikli Su 5lt")
        XCTAssertEqual(l.product(custom.id)?.name, "Benim adım")
        XCTAssertEqual(l.mergeDuplicateProducts(), 1)
        XCTAssertEqual(l.products.count, 2)
        XCTAssertEqual(l.receipts.first?.lines.first?.productID, a.id)
    }
}

final class OpenFoodFactsTests: XCTestCase {
    func testParsesFoundProduct() {
        let json = #"{"code":"8690000000001","status":1,"product":{"product_name":"Tam Yağlı Süt","brands":"Pınar,Pınar Süt","quantity":"1 L"}}"#
        let info = OpenFoodFacts.parse(Data(json.utf8))
        XCTAssertEqual(info?.name, "Pınar Tam Yağlı Süt")
        XCTAssertEqual(info?.quantityText, "1 L")
        XCTAssertEqual(info?.size, SizeParser.Size(unit: .litre, amount: 1))
        XCTAssertEqual(info?.title, "Pınar Tam Yağlı Süt 1 L")
    }

    func testPrefersTurkishNameAndKeepsBrandWhenAlreadyInName() {
        let json = #"{"status":1,"product":{"product_name":"Milk","product_name_tr":"Ülker Çikolatalı Gofret","brands":"Ülker","quantity":"6 x 36 g"}}"#
        let info = OpenFoodFacts.parse(Data(json.utf8))
        XCTAssertEqual(info?.name, "Ülker Çikolatalı Gofret")
        XCTAssertEqual(info?.size?.unit, .kg)
    }

    func testNotFoundOrEmptyNameReturnsNil() {
        XCTAssertNil(OpenFoodFacts.parse(Data(#"{"status":0,"status_verbose":"product not found"}"#.utf8)))
        XCTAssertNil(OpenFoodFacts.parse(Data(#"{"status":1,"product":{"brands":"X"}}"#.utf8)))
        XCTAssertNil(OpenFoodFacts.parse(Data("bozuk".utf8)))
    }

    func testURL() {
        XCTAssertEqual(OpenFoodFacts.url(for: "4006381333931")?.host, "world.openfoodfacts.org")
        XCTAssertTrue(OpenFoodFacts.url(for: "4006381333931")!.absoluteString.contains("/product/4006381333931.json"))
    }
}
