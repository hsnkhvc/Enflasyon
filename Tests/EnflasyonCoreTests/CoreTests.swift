import XCTest
@testable import EnflasyonCore

final class TextTests: XCTestCase {
    func testFold() {
        XCTAssertEqual(TextNormalizer.fold("Pınar Süt 1 Lt"), "PINAR SUT 1 LT")
        XCTAssertEqual(TextNormalizer.fold("şeker İçim"), "SEKER ICIM")
    }

    func testTokensIgnoreSizeAndExpandAbbreviations() {
        XCTAssertEqual(Set(TextNormalizer.tokens("SUT 1L PNR")), Set(["SUT", "PINAR"]))
        XCTAssertEqual(Set(TextNormalizer.tokens("PINAR SÜT 1 LT")), Set(["SUT", "PINAR"]))
    }

    func testSizeParser() {
        XCTAssertEqual(SizeParser.parse("PINAR SUT 1 LT"), .init(unit: .litre, amount: 1))
        XCTAssertEqual(SizeParser.parse("MAKARNA 500GR"), .init(unit: .kg, amount: 0.5))
        XCTAssertEqual(SizeParser.parse("ZEYTINYAGI 1,5 L"), .init(unit: .litre, amount: 1.5))
        XCTAssertEqual(SizeParser.parse("SU 6X500 ML")?.amount ?? 0, 3, accuracy: 0.0001)
        XCTAssertEqual(SizeParser.parse("YUMURTA 30'LU"), .init(unit: .adet, amount: 30))
        XCTAssertEqual(SizeParser.parse("CAMASIR DET. 4 KG"), .init(unit: .kg, amount: 4))
        XCTAssertNil(SizeParser.parse("DOMATES"))
    }

    func testCategoryGuess() {
        XCTAssertEqual(CategoryGuesser.guess("CAMASIR DETERJANI 4 KG"), .temizlik)
        XCTAssertEqual(CategoryGuesser.guess("ELIDOR SAMPUAN 500ML"), .kisiselBakim)
        XCTAssertEqual(CategoryGuesser.guess("ERIKLI SU 5 LT"), .icecek)
        XCTAssertEqual(CategoryGuesser.guess("PINAR SUT 1 LT"), .gida)
    }
}

final class MatcherTests: XCTestCase {
    func testSuggestsSameProductDifferentSpelling() {
        let milk = TrackedProduct(name: "Pınar Süt 1 Lt", category: .gida, unit: .litre, packageSize: 1)
        let cheese = TrackedProduct(name: "Beyaz Peynir 500 G", category: .gida, unit: .kg, packageSize: 0.5)
        let matcher = ProductMatcher(products: [milk, cheese], aliases: [])
        XCTAssertEqual(matcher.match(rawText: "SUT 1L PINAR", market: "BİM").productID, milk.id)
        XCTAssertEqual(matcher.match(rawText: "BYZ PEYNIR 500GR", market: nil).productID, cheese.id)
        XCTAssertEqual(matcher.match(rawText: "PYNR BEYAZ 500 G", market: nil).productID, cheese.id)
        XCTAssertEqual(matcher.match(rawText: "DOMATES KG", market: nil), .none)
    }

    func testDifferentSizeIsNotSuggested() {
        let small = TrackedProduct(name: "Makarna 500 G", category: .gida, unit: .kg, packageSize: 0.5)
        let matcher = ProductMatcher(products: [small], aliases: [])
        XCTAssertEqual(matcher.match(rawText: "MAKARNA 5 KG", market: nil), .none)
    }

    func testRememberedAlias() {
        let milk = TrackedProduct(name: "Süt", category: .gida, unit: .litre, packageSize: 1)
        let alias = ProductAlias(normalizedText: TextNormalizer.aliasKey("ST 1L PNR %1"), market: "A101", productID: milk.id)
        let matcher = ProductMatcher(products: [milk], aliases: [alias])
        XCTAssertEqual(matcher.match(rawText: "ST 1L PNR", market: "A101"), .remembered(milk.id))
    }
}

final class ParserTests: XCTestCase {
    let sample = [
        "MİGROS TİCARET A.Ş.",
        "KADIKÖY ŞUBESİ",
        "TARİH: 12.12.2026   SAAT: 14:32",
        "FİŞ NO: 0045",
        "2 X 17,25",
        "PINAR SÜT 1 LT        %1   *34,50",
        "0,765 KG X 60,00",
        "DOMATES KG            %1   *45,90",
        "ÇAYKUR RİZE 1 KG      %10  *260,00",
        "İNDİRİM                    -20,00",
        "OMO MATIK 4 KG        %20  *1.249,90",
        "TOPKDV                     *215,12",
        "TOPLAM                    *1.570,30",
        "KREDİ KARTI               *1.570,30",
    ]

    func testParsesTypicalReceipt() throws {
        let r = ReceiptParser.parse(lines: sample)
        XCTAssertEqual(r.market, "Migros")
        XCTAssertEqual(r.total ?? 0, 1570.30, accuracy: 0.001)
        let date = try XCTUnwrap(r.date)
        let comps = Calendar.turkey.dateComponents([.year, .month, .day, .hour], from: date)
        XCTAssertEqual(comps.year, 2026); XCTAssertEqual(comps.month, 12); XCTAssertEqual(comps.day, 12); XCTAssertEqual(comps.hour, 14)

        XCTAssertEqual(r.items.count, 4)
        XCTAssertEqual(r.items[0].rawText, "PINAR SUT 1 LT")
        XCTAssertEqual(r.items[0].quantity, 2)
        XCTAssertEqual(r.items[0].totalPrice, 34.5, accuracy: 0.001)
        XCTAssertEqual(r.items[1].rawText, "DOMATES KG")
        XCTAssertTrue(r.items[1].isWeighed)
        XCTAssertEqual(r.items[1].quantity, 0.765, accuracy: 0.0001)
        XCTAssertEqual(r.items[2].totalPrice, 240, accuracy: 0.001, "indirim önceki ürüne uygulanmalı")
        XCTAssertEqual(r.items[3].totalPrice, 1249.90, accuracy: 0.001)
        XCTAssertEqual(r.itemsTotal, r.total ?? 0, accuracy: 0.01)
    }

    func testQuantityLineAfterItem() {
        let r = ReceiptParser.parse(lines: ["A101", "EKMEK 200 G   *20,00", "2 AD X 10,00", "TOPLAM *20,00"])
        XCTAssertEqual(r.market, "A101")
        XCTAssertEqual(r.items.count, 1)
        XCTAssertEqual(r.items[0].quantity, 2)
    }

    func testNumberParsing() {
        XCTAssertEqual(ReceiptParser.parseNumber("1.249,90"), 1249.90)
        XCTAssertEqual(ReceiptParser.parseNumber("34,50"), 34.5)
        XCTAssertEqual(ReceiptParser.parseNumber("34.50"), 34.5)
    }

    func testLineGrouping() {
        let boxes = [
            OCRTextBox(text: "*34,50", minX: 0.8, midY: 0.70, height: 0.02),
            OCRTextBox(text: "PINAR SUT 1 LT", minX: 0.05, midY: 0.705, height: 0.02),
            OCRTextBox(text: "TOPLAM", minX: 0.05, midY: 0.60, height: 0.02),
        ]
        XCTAssertEqual(OCRLineGrouper.lines(from: boxes), ["PINAR SUT 1 LT  *34,50", "TOPLAM"])
    }
}

final class InflationTests: XCTestCase {
    let cal = Calendar.turkey
    func date(_ y: Int, _ m: Int, _ d: Int = 10) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }

    func testWeightedTwoProducts() throws {
        let a = UUID(), b = UUID()
        // A: harcamanın %75'i, %10 artış. B: %25'i, %20 artış → %12,5
        let points = [
            PricePoint(productID: a, category: .gida, date: date(2026, 1), spend: 300, baseQuantity: 10),
            PricePoint(productID: b, category: .temizlik, date: date(2026, 1), spend: 100, baseQuantity: 1),
            PricePoint(productID: a, category: .gida, date: date(2026, 2), spend: 33, baseQuantity: 1),
            PricePoint(productID: b, category: .temizlik, date: date(2026, 2), spend: 120, baseQuantity: 1),
        ]
        let r = InflationCalculator.compute(points: points, calendar: cal)
        XCTAssertEqual(try XCTUnwrap(r.links[MonthKey(year: 2026, month: 2)]), 1.125, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(r.latestMonthlyRate), 0.125, accuracy: 1e-9)
        XCTAssertTrue(r.isEstimate)
        XCTAssertEqual(try XCTUnwrap(r.annualRate), pow(1.125, 12) - 1, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(r.categoryAnnualRates[.gida]), pow(1.1, 12) - 1, accuracy: 1e-9)
    }

    func testMissingProductImputedFromCategory() throws {
        let a = UUID(), b = UUID()
        let points = [
            PricePoint(productID: a, category: .gida, date: date(2026, 1), spend: 100, baseQuantity: 1),
            PricePoint(productID: b, category: .gida, date: date(2026, 1), spend: 100, baseQuantity: 1),
            PricePoint(productID: a, category: .gida, date: date(2026, 2), spend: 110, baseQuantity: 1),
            // B şubatta alınmadı → kategori ortalaması (%10) ile tahmin
            PricePoint(productID: a, category: .gida, date: date(2026, 3), spend: 110, baseQuantity: 1),
            PricePoint(productID: b, category: .gida, date: date(2026, 3), spend: 121, baseQuantity: 1),
        ]
        let r = InflationCalculator.compute(points: points, calendar: cal)
        XCTAssertEqual(try XCTUnwrap(r.links[MonthKey(year: 2026, month: 2)]), 1.10, accuracy: 1e-9)
        // Mart: A sabit, B 110 (tahmin) → 121: %10. Ağırlıklar son 12 ayın harcaması: A 210, B 100.
        let march = (210 * 1.0 + 100 * 1.1) / 310
        XCTAssertEqual(try XCTUnwrap(r.links[MonthKey(year: 2026, month: 3)]), march, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(r.index[MonthKey(year: 2026, month: 3)]), 100 * 1.1 * march, accuracy: 1e-9)
    }

    func testUnitPriceCatchesShrinkflation() throws {
        let a = UUID()
        // Aynı fiyat, paket 1 kg → 900 g: birim fiyat %11,1 artar.
        let points = [
            PricePoint(productID: a, category: .gida, date: date(2026, 1), spend: 90, baseQuantity: 1.0),
            PricePoint(productID: a, category: .gida, date: date(2026, 2), spend: 90, baseQuantity: 0.9),
        ]
        let r = InflationCalculator.compute(points: points, calendar: cal)
        XCTAssertEqual(try XCTUnwrap(r.latestMonthlyRate), 1 / 0.9 - 1, accuracy: 1e-9)

        let hidden = HiddenIncrease.detect(in: [
            PackagePurchase(productID: a, date: date(2026, 1), packageSize: 1.0, packagePrice: 90),
            PackagePurchase(productID: a, date: date(2026, 2), packageSize: 0.9, packagePrice: 90),
        ])
        XCTAssertEqual(hidden.count, 1)
        XCTAssertEqual(hidden[0].packagePriceChange, 0, accuracy: 1e-9)
        XCTAssertEqual(hidden[0].unitPriceChange, 1 / 0.9 - 1, accuracy: 1e-9)
    }

    func testTwelveMonthAnnual() throws {
        let a = UUID()
        var points: [PricePoint] = []
        for i in 0..<14 {
            let m = MonthKey(year: 2025, month: 11).adding(i)
            points.append(PricePoint(productID: a, category: .gida, date: date(m.year, m.month),
                                     spend: 100 * pow(1.02, Double(i)), baseQuantity: 1))
        }
        let r = InflationCalculator.compute(points: points, calendar: cal)
        XCTAssertFalse(r.isEstimate)
        XCTAssertEqual(try XCTUnwrap(r.annualRate), pow(1.02, 12) - 1, accuracy: 1e-9)
    }

    func testSampleDataProducesPlausibleRate() throws {
        let data = SampleData.make(endingAt: date(2026, 12, 28), calendar: cal)
        let byID = Dictionary(uniqueKeysWithValues: data.products.map { ($0.id, $0) })
        let points = data.receipts.flatMap { r in r.lines.compactMap { l -> PricePoint? in
            guard let id = l.productID, let p = byID[id] else { return nil }
            return PricePoint(productID: id, category: p.category, date: r.date, spend: l.totalPrice, baseQuantity: l.baseQuantity)
        } }
        let r = InflationCalculator.compute(points: points, calendar: cal)
        let annual = try XCTUnwrap(r.annualRate)
        XCTAssertFalse(r.isEstimate)
        XCTAssertGreaterThan(annual, 0.2)
        XCTAssertLessThan(annual, 0.6)
    }
}

final class CPITests: XCTestCase {
    func testDerivedMonthlyRate() throws {
        let s = CPISeries([CPIReference(month: MonthKey(year: 2026, month: 9), annualGeneral: 29.73)])
        let monthly = try XCTUnwrap(s.monthlyRate(for: MonthKey(year: 2026, month: 10)))
        XCTAssertEqual(pow(1 + monthly, 12), 1.2973, accuracy: 1e-9)
    }

    func testDecodeJSON() throws {
        let json = #"[{"ay":"2026-09","yillikGenel":29.73,"aylikGenel":2.1}]"#.data(using: .utf8)!
        let refs = try JSONDecoder().decode([CPIReference].self, from: json)
        XCTAssertEqual(refs.first?.month, MonthKey(year: 2026, month: 9))
        XCTAssertEqual(refs.first?.monthlyGeneral, 2.1)
    }

    func testMonthKeyArithmetic() {
        XCTAssertEqual(MonthKey(year: 2026, month: 1).adding(-1), MonthKey(year: 2025, month: 12))
        XCTAssertEqual(MonthKey(year: 2025, month: 12).adding(13), MonthKey(year: 2027, month: 1))
        XCTAssertEqual(MonthKey(year: 2025, month: 11).distance(to: MonthKey(year: 2026, month: 2)), 3)
    }
}

final class LedgerTests: XCTestCase {
    func testCommitCreatesProductsAndRemembersAliases() throws {
        var ledger = Ledger()
        let parsed = ReceiptParser.parse(lines: ["BIM BIRLESIK MAGAZALAR", "01.11.2026", "PINAR SUT 1 LT  %1  *30,00",
                                                 "DOMATES KG  *40,00", "TOPLAM *70,00"])
        let draft = ReceiptDraft.make(from: parsed, ocrLines: [], products: ledger.products, aliases: ledger.aliases)
        XCTAssertEqual(draft.market, "BİM")
        XCTAssertTrue(draft.canSave)
        XCTAssertEqual(draft.lines[1].isWeighed, true)
        XCTAssertEqual(draft.lines[0].unit, .litre)
        ledger.commit(draft)
        XCTAssertEqual(ledger.products.count, 2)

        // İkinci fiş: aynı metin hatırlanır, farklı yazım önerilir.
        let parsed2 = ReceiptParser.parse(lines: ["BIM BIRLESIK MAGAZALAR", "01.12.2026", "PINAR SUT 1 LT  %1  *33,00",
                                                  "SUT PINAR 1L  *33,00", "TOPLAM *66,00"])
        let draft2 = ReceiptDraft.make(from: parsed2, ocrLines: [], products: ledger.products, aliases: ledger.aliases)
        XCTAssertEqual(draft2.lines[0].matchKind, .remembered)
        XCTAssertEqual(draft2.lines[1].matchKind, .suggested)
        XCTAssertEqual(draft2.lines[0].productID, ledger.products[0].id)
        ledger.commit(draft2)
        XCTAssertEqual(ledger.products.count, 2)

        let result = InflationCalculator.compute(points: ledger.pricePoints())
        XCTAssertEqual(try XCTUnwrap(result.latestMonthlyRate), 0.1, accuracy: 1e-9)
    }

    func testMergeAndDelete() {
        var ledger = Ledger()
        var d = ReceiptDraft.manual(date: Date(), market: "Pazar")
        d.lines = [LineDraft(rawText: "", name: "Elma", productID: nil, matchKind: .new, category: .gida, unit: .kg,
                             packageSize: 1, isWeighed: true, quantity: 1, totalPrice: 40),
                   LineDraft(rawText: "", name: "Elma Starking", productID: nil, matchKind: .new, category: .gida, unit: .kg,
                             packageSize: 1, isWeighed: true, quantity: 2, totalPrice: 90)]
        ledger.commit(d)
        XCTAssertEqual(ledger.products.count, 2)
        ledger.merge(ledger.products[1].id, into: ledger.products[0].id)
        XCTAssertEqual(ledger.products.count, 1)
        XCTAssertEqual(ledger.pricePoints(productID: ledger.products[0].id).count, 2)
        ledger.deleteProduct(ledger.products[0].id)
        XCTAssertTrue(ledger.pricePoints().isEmpty)
    }

    func testFormatting() {
        XCTAssertEqual(Fmt.percent(0.2973), "%29,7")
        XCTAssertEqual(Fmt.signedPercent(-0.031), "-%3,1")
        XCTAssertEqual(Fmt.tl(1249.9), "₺1.249,90")
        XCTAssertEqual(Fmt.size(0.5, unit: .kg), "500 g")
        XCTAssertEqual(Fmt.size(1.5, unit: .litre), "1,5 L")
    }

    func testLedgerRoundTripsJSON() throws {
        let sample = SampleData.make(months: 3)
        let ledger = Ledger(receipts: sample.receipts, products: sample.products, aliases: sample.aliases)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let back = try dec.decode(Ledger.self, from: enc.encode(ledger))
        XCTAssertEqual(back.receipts.count, ledger.receipts.count)
        XCTAssertEqual(back.cpi, ledger.cpi)
    }
}

final class FormattingExtraTests: XCTestCase {
    func testTrimmed() {
        XCTAssertEqual(Fmt.trimmed(2), "2")
        XCTAssertEqual(Fmt.trimmed(0.765, maxDigits: 3), "0,765")
        XCTAssertEqual(Fmt.number(1234567.891), "1.234.567,89")
        XCTAssertEqual(Fmt.number(-12.5, digits: 1), "-12,5")
        XCTAssertEqual(Fmt.size(0.075, unit: .litre), "75 ml")
    }
}

/// Gerçek fişlerde karşılaşılan ve daha önce yanlış ayrıştırılan satırlar.
final class ParserRegressionTests: XCTestCase {
    func testMetadataKeywordsDoNotDropProducts() {
        let r = ReceiptParser.parse(lines: [
            "BIM BIRLESIK MAGAZALAR A.S.",
            "KASIYER: AYSE",
            "KAŞAR PEYNİRİ 600 G   %1   *189,50",
            "KARTON BARDAK 10'LU   %20  *24,90",
            "POŞET                 %20  *0,50",
            "TELLİ ÇIRPICI         %20  *59,90",
            "KASA NO: 3             *0,00",
            "PUANINIZ               12,00",
            "TOPLAM                *274,80",
            "KREDİ KARTI           *274,80",
        ])
        XCTAssertEqual(r.items.map(\.rawText), ["KASAR PEYNIRI 600 G", "KARTON BARDAK 10'LU", "POSET", "TELLI CIRPICI"])
        XCTAssertEqual(r.itemsTotal, r.total ?? 0, accuracy: 0.01)
    }

    func testProductStartingWithIndIsNotDiscount() {
        let r = ReceiptParser.parse(lines: [
            "A101",
            "SUT 1 LT              %1   *35,00",
            "INDOMIE NOODLE TAVUK  %10  *15,00",
            "TOPLAM                *50,00",
        ])
        XCTAssertEqual(r.items.count, 2)
        XCTAssertEqual(r.items[0].totalPrice, 35, accuracy: 0.001)
        XCTAssertEqual(r.items[1].rawText, "INDOMIE NOODLE TAVUK")
        XCTAssertEqual(r.items[1].totalPrice, 15, accuracy: 0.001)
    }

    func testAbbreviatedDiscountStillApplies() {
        let r = ReceiptParser.parse(lines: [
            "MIGROS",
            "CAYKUR RIZE 1 KG      %10  *260,00",
            "IND. KAMPANYA               20,00",
            "TOPLAM                *240,00",
        ])
        XCTAssertEqual(r.items.count, 1)
        XCTAssertEqual(r.items[0].totalPrice, 240, accuracy: 0.001)
    }

    func testDiscountAmountLineInsideItemsDoesNotEndList() {
        let r = ReceiptParser.parse(lines: [
            "MIGROS",
            "CAYKUR RIZE 1 KG      %10  *260,00",
            "INDIRIM TUTARI             -20,00",
            "PINAR SUT 1 LT        %1   *34,50",
            "TOPLAM                *274,50",
        ])
        XCTAssertEqual(r.items.count, 2)
        XCTAssertEqual(r.items[0].totalPrice, 240, accuracy: 0.001)
        XCTAssertEqual(r.items[1].rawText, "PINAR SUT 1 LT")
        XCTAssertEqual(r.total ?? 0, 274.5, accuracy: 0.001)
    }

    func testTutarAtLineStartIsStillATotal() {
        let r = ReceiptParser.parse(lines: ["SOK MARKETLER", "EKMEK 200 G  %1  *20,00", "TUTAR  *20,00", "NAKIT  *20,00"])
        XCTAssertEqual(r.items.count, 1)
    }
}

final class LedgerDecodingTests: XCTestCase {
    func testOldFileWithMissingFieldsStillLoads() throws {
        // Eski veya kısmi bir dosya: aliases, cpi ve version alanları yok.
        let json = #"{"receipts":[],"products":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Süt","category":"gida","unit":"litre","packageSize":1,"isWeighed":false,"createdAt":"2026-01-01T00:00:00Z"}]}"#
        let ledger = try Ledger.decode(Data(json.utf8))
        XCTAssertEqual(ledger.products.count, 1)
        XCTAssertTrue(ledger.aliases.isEmpty)
        XCTAssertEqual(ledger.cpi, CPIDefaults.bundled)
        XCTAssertEqual(ledger.version, Ledger.currentVersion, "eski dosya güncel sürüme geçirilmeli")
    }

    func testCorruptFileThrows() {
        XCTAssertThrowsError(try Ledger.decode(Data("{bozuk".utf8)))
    }

    func testRoundTripWithSharedCoders() throws {
        let sample = SampleData.make(months: 2)
        let ledger = Ledger(receipts: sample.receipts, products: sample.products, aliases: sample.aliases)
        let back = try Ledger.decode(Ledger.makeEncoder().encode(ledger))
        XCTAssertEqual(back.receipts.count, ledger.receipts.count)
        XCTAssertEqual(back.aliases.count, ledger.aliases.count)
    }
}

final class CPIBasisTests: XCTestCase {
    let nov = MonthKey(year: 2026, month: 11)

    func refs(foodFrom: MonthKey?) -> [CPIReference] {
        MonthKey.range(from: MonthKey(year: 2025, month: 11), through: nov).map { m in
            let hasFood = foodFrom.map { m >= $0 } ?? false
            return CPIReference(month: m, annualGeneral: 30, annualFood: hasFood ? 36 : nil,
                                monthlyGeneral: 2, monthlyFood: hasFood ? 3 : nil)
        }
    }

    func result(estimateMonths: Int?) -> InflationResult {
        var r = InflationResult()
        r.latestMonth = nov
        r.months = MonthKey.range(from: MonthKey(year: 2025, month: 11), through: nov)
        for m in r.months.dropFirst() { r.links[m] = 1.02 }
        if let n = estimateMonths {
            r.isEstimate = true
            r.monthsUsed = n
        } else {
            r.isEstimate = false
            r.monthsUsed = 12
        }
        r.annualRate = 0.3
        return r
    }

    func testFallsBackToGeneralWithoutFoodData() {
        let s = CPISeries(refs(foodFrom: nil))
        XCTAssertEqual(s.preferredBasis(for: result(estimateMonths: nil)), .general)
        XCTAssertEqual(s.comparableAnnual(for: result(estimateMonths: nil)) ?? 0, 0.30, accuracy: 1e-9)
        XCTAssertNil(s.monthlyRate(for: nov, food: true), "gıda verisi yokken genel TÜFE'ye düşmemeli")
    }

    func testUsesFoodForTwelveMonthResult() {
        let s = CPISeries(refs(foodFrom: nov))
        let r = result(estimateMonths: nil)
        XCTAssertEqual(s.preferredBasis(for: r), .food)
        XCTAssertEqual(s.comparableAnnual(for: r) ?? 0, 0.36, accuracy: 1e-9)
    }

    func testEstimateNeedsFoodForAllUsedMonths() {
        // Tahmin son 3 aya dayanıyor; gıda verisi yalnızca son 2 ayda var → genel TÜFE.
        let partial = CPISeries(refs(foodFrom: MonthKey(year: 2026, month: 10)))
        XCTAssertEqual(partial.preferredBasis(for: result(estimateMonths: 3)), .general)

        let full = CPISeries(refs(foodFrom: MonthKey(year: 2026, month: 9)))
        let r = result(estimateMonths: 3)
        XCTAssertEqual(full.preferredBasis(for: r), .food)
        XCTAssertEqual(full.comparableAnnual(for: r) ?? 0, pow(1.03, 12) - 1, accuracy: 1e-9)
    }

    func testChartBasisNeedsEveryMonth() {
        let s = CPISeries(refs(foodFrom: MonthKey(year: 2026, month: 6)))
        XCTAssertEqual(s.basis(covering: [MonthKey(year: 2026, month: 7), nov]), .food)
        XCTAssertEqual(s.basis(covering: [MonthKey(year: 2026, month: 5), nov]), .general)
        XCTAssertNil(s.cumulativeChange(from: MonthKey(year: 2026, month: 4), to: nov, basis: .food))
    }

    func testFoodMonthlyRateDerivedFromAnnualWhenMonthlyMissing() throws {
        let s = CPISeries([CPIReference(month: nov, annualGeneral: 30, annualFood: 36, monthlyGeneral: 2, monthlyFood: nil)])
        let rate = try XCTUnwrap(s.monthlyRate(for: nov, food: true))
        XCTAssertEqual(rate, pow(1.36, 1.0 / 12) - 1, accuracy: 1e-9)
    }
}
