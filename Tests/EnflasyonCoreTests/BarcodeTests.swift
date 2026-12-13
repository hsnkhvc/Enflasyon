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
