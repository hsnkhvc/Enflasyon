import Foundation
import Observation

/// Uygulama durumu. Veriler yalnızca cihazda, Documents klasöründe JSON olarak tutulur.
@MainActor
@Observable
final class DataStore {
    private(set) var ledger = Ledger()
    private(set) var result = InflationResult()
    private(set) var hiddenIncreases: [HiddenIncrease] = []
    private(set) var statsByProduct: [UUID: ProductPriceStats] = [:]
    var cpiError: String?
    /// Kayıtlı veri okunamadıysa ana ekranda gösterilecek uyarı.
    var dataWarning: String?
    var isRefreshingCPI = false
    /// Ortak örnek: uygulama ve Siri/Kısayol işlemleri aynı veriyi kullanır.
    static let shared = DataStore()

    /// Ekranda gösterilecek sıradaki uyarı (bütçe, fiyat artışı). Birden çoksa sırayla gösterilir.
    struct Notice: Equatable {
        var title: String
        var message: String
    }
    var notice: Notice?
    private var noticeQueue: [Notice] = []
    private var budgetLevels: [UUID: BudgetLevel] = [:]
    private var budgetMonth: MonthKey?

    private let fileURL: URL
    private let imagesURL: URL

    init(directory: URL? = nil) {
        let docs = directory ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = docs.appendingPathComponent("kisisel-enflasyon.json")
        imagesURL = docs.appendingPathComponent("Fisler", isDirectory: true)
        try? FileManager.default.createDirectory(at: imagesURL, withIntermediateDirectories: true)
        load()
        recompute()
        primeBudgets()
    }

    // MARK: Okuma kolaylıkları

    var receipts: [Receipt] { ledger.receipts }
    var products: [TrackedProduct] { ledger.products }
    var cpiSeries: CPISeries { ledger.cpiSeries }
    var markets: [String] { ledger.markets }

    func product(_ id: UUID?) -> TrackedProduct? { ledger.product(id) }

    /// Kişisel oranla karşılaştırılabilir TÜFE (kesir).
    var comparableCPI: Double? { cpiSeries.comparableAnnual(for: result) }

    /// `comparableCPI`'nin hangi seriden geldiği (gıda TÜFE'si varsa o, yoksa genel TÜFE).
    var cpiBasis: CPIBasis { cpiSeries.preferredBasis(for: result) }

    func pricePoints(for productID: UUID) -> [PricePoint] { ledger.pricePoints(productID: productID) }

    func purchases(of productID: UUID) -> [(receipt: Receipt, line: ReceiptLine)] { ledger.purchases(of: productID) }

    /// Son `months` ayda en çok zamlanan ürünler.
    func topIncreases(months: Int = 3, limit: Int = 10) -> [(product: TrackedProduct, change: Double)] {
        ledger.products.compactMap { p -> (TrackedProduct, Double)? in
            guard let s = ProductPriceStats.make(points: ledger.pricePoints(productID: p.id), windowMonths: months),
                  let c = s.change else { return nil }
            return (p, c)
        }
        .sorted { $0.1 > $1.1 }
        .prefix(limit)
        .map { (product: $0.0, change: $0.1) }
    }

    /// Ücretsiz sürümün gösterdiği dönem: son 3 ay.
    var freeWindowStart: MonthKey {
        (result.latestMonth ?? MonthKey(Date())).adding(-2)
    }

    // MARK: Değişiklikler

    func commit(_ draft: ReceiptDraft) {
        var fileName: String?
        if let data = draft.imageData {
            let name = UUID().uuidString + ".jpg"
            if (try? data.write(to: imagesURL.appendingPathComponent(name), options: .atomic)) != nil {
                fileName = name
            }
        }
        let receipt = ledger.commit(draft, imageFileName: fileName)
        changed()
        let hits = PriceTargetDetector.hits(in: receipt, ledger: ledger)
        if !hits.isEmpty {
            let lines = hits.map { "• \($0.name): \(Fmt.unitPrice($0.unitPrice, unit: $0.unit)) (hedefin \(Fmt.unitPrice($0.target, unit: $0.unit)))" }
            post(Notice(title: "Hedef fiyata ulaştı", message: lines.joined(separator: "\n")))
        }
        let rises = PriceRiseDetector.rises(in: receipt, ledger: ledger)
        if !rises.isEmpty {
            let lines = rises.map { "• \($0.name): \(Fmt.signedPercent($0.change, digits: 0)) (\(Fmt.unitPrice($0.previousUnitPrice, unit: $0.unit)) → \(Fmt.unitPrice($0.newUnitPrice, unit: $0.unit)))" }
            post(Notice(title: "Geçen seferden pahalı", message: lines.joined(separator: "\n")))
        }
    }

    func deleteReceipt(_ receipt: Receipt) {
        if let name = receipt.imageFileName {
            try? FileManager.default.removeItem(at: imagesURL.appendingPathComponent(name))
        }
        ledger.deleteReceipt(receipt.id)
        changed()
    }

    func update(_ product: TrackedProduct) {
        ledger.update(product)
        // Barkod aynı anda tek üründe olabilir; biçimi de burada düzeltilir.
        ledger.assignBarcode(product.barcode, to: product.id)
        changed()
    }

    func product(barcode: String) -> TrackedProduct? { ledger.product(barcode: barcode) }

    @discardableResult
    func assignBarcode(_ code: String, to productID: UUID) -> Bool {
        guard ledger.assignBarcode(code, to: productID) else { return false }
        changed()
        return true
    }

    func deleteProduct(_ id: UUID) {
        ledger.deleteProduct(id)
        changed()
    }

    func merge(_ source: UUID, into target: UUID) {
        ledger.merge(source, into: target)
        changed()
    }

    func imageURL(for receipt: Receipt) -> URL? {
        receipt.imageFileName.map { imagesURL.appendingPathComponent($0) }
    }

    func loadSampleData(months: Int = 14) {
        let sample = SampleData.make(months: months)
        ledger.products.append(contentsOf: sample.products)
        ledger.receipts.append(contentsOf: sample.receipts)
        ledger.receipts.sort { $0.date > $1.date }
        ledger.aliases.append(contentsOf: sample.aliases)
        ledger.transactions.append(contentsOf: SampleData.transactions(months: months))
        ledger.syncReceiptTransactions()
        changed()
    }

    func deleteAllData() {
        let cpi = ledger.cpi
        let updated = ledger.cpiUpdatedAt
        ledger = Ledger()
        ledger.cpi = cpi
        ledger.cpiUpdatedAt = updated
        try? FileManager.default.removeItem(at: imagesURL)
        try? FileManager.default.createDirectory(at: imagesURL, withIntermediateDirectories: true)
        changed()
    }

    // MARK: TÜFE

    var cpiUpdatedAt: Date? { ledger.cpiUpdatedAt }

    func refreshCPIIfNeeded() async {
        if let last = ledger.cpiUpdatedAt, Date().timeIntervalSince(last) < 3 * 86_400 { return }
        await refreshCPI()
    }

    func refreshCPI() async {
        isRefreshingCPI = true
        defer { isRefreshingCPI = false }
        do {
            let refs = try await CPIService.fetch()
            ledger.mergeCPI(refs)
            cpiError = nil
            changed()
        } catch {
            cpiError = "TÜFE verisi güncellenemedi. İnternet bağlantını kontrol et."
        }
    }

    // MARK: Bütçe

    var budgets: [BudgetLimit] { ledger.budgets }

    func budgetStatuses(for month: MonthKey) -> [BudgetStatus] {
        BudgetService.statuses(limits: ledger.budgets, analytics: analytics, month: month)
    }

    func budgetName(_ limit: BudgetLimit) -> String {
        limit.categoryID == nil ? "Tüm giderler" : (category(limit.categoryID)?.name ?? "Kategori")
    }

    func save(_ budget: BudgetLimit) {
        ledger.upsertBudget(budget)
        primeBudgets()      // Limit koyarken zaten aşılmış olsa bile ayrıca uyarı çıkmaz; ekranda görünür.
        changed()
    }

    func deleteBudget(_ id: UUID) {
        ledger.deleteBudget(id)
        primeBudgets()
        changed()
    }

    /// Mevcut durumu uyarı vermeden kaydeder.
    private func primeBudgets() {
        let month = MonthKey(Date())
        budgetMonth = month
        budgetLevels = Dictionary(budgetStatuses(for: month).map { ($0.limit.id, $0.level) }, uniquingKeysWith: { a, _ in a })
    }

    /// Her değişiklikten sonra bu ayın bütçelerine bakar; eşik ya da limit yeni aşıldıysa uyarı hazırlar.
    private func checkBudgets() {
        let month = MonthKey(Date())
        guard budgetMonth == month else { primeBudgets(); return }
        let statuses = budgetStatuses(for: month)
        let worse = BudgetService.worsened(previous: budgetLevels, now: statuses)
        budgetLevels = Dictionary(statuses.map { ($0.limit.id, $0.level) }, uniquingKeysWith: { a, _ in a })
        guard !worse.isEmpty else { return }
        post(Notice(title: "Bütçe uyarısı", message: worse.map { budgetMessage($0) }.joined(separator: "\n\n")))
    }

    /// Uyarıyı kuyruğa ekler. Sayfa kapanırken gösterilemediği için kısa süre bekler.
    private func post(_ new: Notice) {
        noticeQueue.append(new)
        Task {
            try? await Task.sleep(nanoseconds: 700_000_000)
            showNextNotice()
        }
    }

    private func showNextNotice() {
        guard notice == nil, !noticeQueue.isEmpty else { return }
        notice = noticeQueue.removeFirst()
    }

    /// Uyarı kapatılınca sıradakini göster.
    func dismissNotice() {
        notice = nil
        guard !noticeQueue.isEmpty else { return }
        Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            showNextNotice()
        }
    }

    private func budgetMessage(_ status: BudgetStatus) -> String {
        let name = budgetName(status.limit)
        if status.level == .over {
            let verb = status.spent > status.limit.amount ? "limit aşıldı" : "limit doldu"
            return "\(name): \(verb). \(Fmt.money(status.spent)) harcandı, limit \(Fmt.money(status.limit.amount))."
        }
        return "\(name): limitin %\(Int(status.ratio * 100)) kadarı kullanıldı. Kalan \(Fmt.money(status.remaining))."
    }

    // MARK: İç işler

    private func changed() {
        recompute()
        save()
        scheduleCardReminders()
        checkBudgets()
    }

    private func recompute() {
        result = InflationCalculator.compute(points: ledger.pricePoints())
        hiddenIncreases = HiddenIncrease.detect(in: ledger.packagePurchases())
        var stats: [UUID: ProductPriceStats] = [:]
        let all = ledger.pricePoints()
        let grouped = Dictionary(grouping: all, by: \.productID)
        for (id, points) in grouped {
            stats[id] = ProductPriceStats.make(points: points)
        }
        statsByProduct = stats
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            // Dosya var ama okunamıyor (ör. telefon kilitliyken dosya koruması). Dosya sağlam olabilir:
            // üzerine yazma, yedekleme de yapma.
            saveBlocked = true
            dataWarning = "Kayıtlı verilere şu an erişilemiyor. Uygulamayı kapatıp yeniden aç."
            return
        }
        do {
            ledger = try Ledger.decode(data)
            // Uygulamayla gelen TÜFE verisini eksik aylar için ekle.
            ledger.mergeBundledCPI(CPIDefaults.bundled)
            // Eski sürümün bozduğu ürün adlarını düzelt, aynı fişte ikiye bölünmüş ürünleri birleştir.
            ledger.repairProductNames()
            ledger.mergeDuplicateProducts()
            // Sürüm geçişi (ör. gider takibinin eklenmesi) yapıldıysa yeni biçimde hemen kaydet.
            save()
        } catch {
            // Okunamayan dosyanın üzerine yazılmasın: önce yedekle, sonra boş veriyle devam et.
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let backup = fileURL.deletingPathExtension()
                .appendingPathExtension("okunamayan-\(stamp).json")
            do {
                try FileManager.default.moveItem(at: fileURL, to: backup)
                dataWarning = "Kayıtlı verilerin okunamadı. Eski dosya silinmedi, telefonda yedeklendi (\(backup.lastPathComponent)). Uygulamanın yeni sürümüyle geri yüklenebilir."
            } catch {
                // Yedeklenemiyorsa hiçbir şey yazma; veriyi korumak öncelikli.
                saveBlocked = true
                dataWarning = "Kayıtlı verilerin okunamadı. Verini korumak için değişiklikler kaydedilmiyor; uygulamayı güncellemeyi dene."
            }
        }
    }

    /// Okunamayan veri yedeklenemediyse diske yazmayı durdurur.
    private var saveBlocked = false

    private func save() {
        guard !saveBlocked, let data = try? Ledger.makeEncoder().encode(ledger) else { return }
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }

    /// Dışa aktarım için CSV (Excel'de açılır).
    func exportCSV() -> URL? { writeCSV(CSVExport.receiptLines(ledger), name: "kisisel-enflasyon-fis-satirlari.csv") }

    func exportHoldingsCSV() -> URL? { writeCSV(SavingsCSV.export(ledger.holdings), name: "kisisel-enflasyon-birikimler.csv") }

    /// CSV metnindeki birikimleri ekler. Okunamayan satır ve tekrar sayısını döner.
    func importHoldings(csv: String) -> (added: Int, duplicates: Int, invalid: Int) {
        let parsed = SavingsCSV.parse(csv)
        let result = ledger.importHoldings(parsed.holdings)
        if result.added > 0 { changed() }
        return (result.added, result.duplicates, parsed.invalid)
    }

    func exportTransactionsCSV() -> URL? { writeCSV(CSVExport.transactions(ledger), name: "kisisel-enflasyon-islemler.csv") }

    private func writeCSV(_ text: String, name: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        // Excel'in Türkçe karakterleri doğru okuması için BOM.
        do {
            try ("\u{FEFF}" + text).write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    /// Tam yedek (JSON). Fiş fotoğrafları dahil değildir.
    func backupFile() -> URL? {
        guard let data = try? ledger.backupData() else { return nil }
        let stamp = Fmt.shortDate(Date()).replacingOccurrences(of: ".", with: "-").replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kisisel-enflasyon-yedek-\(stamp).json")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// Yedekten geri yükler. Geçerli bir yedek değilse hiçbir şey değişmez ve false döner.
    /// Geri yüklemeden önce mevcut veri Documents klasörüne yedeklenir.
    func restore(from data: Data) -> Bool {
        guard let restored = Ledger.restored(from: data) else { return false }
        if let current = try? Data(contentsOf: fileURL) {
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let backup = fileURL.deletingLastPathComponent().appendingPathComponent("geri-yukleme-oncesi-\(stamp).json")
            try? current.write(to: backup, options: .atomic)
        }
        saveBlocked = false
        ledger = restored
        ledger.repairProductNames()
        ledger.mergeDuplicateProducts()
        primeBudgets()      // Geri yüklenen veriden dolayı bütçe uyarısı çıkmasın.
        changed()
        return true
    }

    func yearReview(_ year: Int) -> YearReview { YearReview.make(year: year, ledger: ledger) }
    var reviewYears: [Int] { YearReview.availableYears(ledger: ledger) }
    var suggestedSalaries: (old: Decimal?, new: Decimal?) { PurchasingPower.suggestedSalaries(ledger: ledger) }

    // MARK: - Gider takibi

    var transactions: [MoneyTransaction] { ledger.transactions }
    var cards: [CreditCard] { ledger.cards }
    var recurringRules: [RecurringRule] { ledger.recurringRules }
    var analytics: ExpenseAnalytics { ledger.analytics }

    func categories(_ kind: TransactionKind, includeHidden: Bool = false) -> [ExpenseCategory] {
        ledger.categories.filter { $0.kind == kind && (includeHidden || !$0.isHidden) }.sorted { $0.sortOrder < $1.sortOrder }
    }

    func category(_ id: UUID?) -> ExpenseCategory? { ledger.category(id) }
    func card(_ id: UUID?) -> CreditCard? { ledger.card(id) }
    func plan(_ id: UUID?) -> InstallmentPlan? { ledger.plan(id) }
    func transaction(_ id: UUID) -> MoneyTransaction? { ledger.transactions.first { $0.id == id } }
    func receipt(_ id: UUID?) -> Receipt? { id.flatMap { id in ledger.receipts.first { $0.id == id } } }

    /// Kategori seçilmediğinde kullanılan "Diğer" kategorisi.
    func fallbackCategoryID(_ kind: TransactionKind) -> UUID? {
        let key = kind == .expense ? "diger" : "digergelir"
        return ledger.categories.first { $0.defaultKey == key }?.id ?? categories(kind).first?.id
    }

    func save(_ transaction: MoneyTransaction) {
        ledger.upsert(transaction)
        changed()
    }

    func deleteTransaction(_ id: UUID) {
        if let t = transaction(id), let receipt = receipt(t.receiptID), let name = receipt.imageFileName {
            try? FileManager.default.removeItem(at: imagesURL.appendingPathComponent(name))
        }
        ledger.deleteTransaction(id)
        changed()
    }

    func addInstallmentPlan(title: String, total: Decimal, count: Int, purchaseDate: Date,
                            categoryID: UUID?, cardID: UUID?, paymentMethod: PaymentMethod) {
        ledger.addInstallmentPlan(title: title, total: total, count: count, purchaseDate: purchaseDate,
                                  categoryID: categoryID, cardID: cardID, paymentMethod: paymentMethod)
        changed()
    }

    func updateInstallmentPlan(_ id: UUID, title: String, total: Decimal, count: Int, categoryID: UUID?) {
        ledger.updateInstallmentPlan(id, title: title, total: total, count: count, categoryID: categoryID)
        changed()
    }

    func deleteInstallmentPlan(_ id: UUID) {
        ledger.deleteInstallmentPlan(id)
        changed()
    }

    func save(_ card: CreditCard) {
        ledger.upsert(card)
        changed()
    }

    func deleteCard(_ id: UUID) {
        ledger.deleteCard(id)
        changed()
    }

    func save(_ category: ExpenseCategory) {
        ledger.upsert(category)
        changed()
    }

    func deleteCategory(_ id: UUID) {
        ledger.deleteCategory(id)
        changed()
    }

    func moveCategories(_ kind: TransactionKind, from source: IndexSet, to destination: Int) {
        ledger.moveCategories(kind: kind, from: source, to: destination)
        changed()
    }

    /// Yeni kural kaydedilince bugüne kadarki tekrarları da üretir.
    func save(_ rule: RecurringRule) {
        ledger.upsert(rule)
        ledger.generateRecurring()
        changed()
    }

    func deleteRecurringRule(_ id: UUID) {
        ledger.deleteRecurringRule(id)
        changed()
    }

    /// Uygulama her öne geldiğinde çağrılır.
    func generateRecurring() {
        let before = ledger.recurringRules
        if ledger.generateRecurring() > 0 || before != ledger.recurringRules {
            changed()
        }
    }

    /// Gider ağırlıklı kişisel enflasyon (fiyat verisi olan gruplar).
    var blendedInflation: BlendedInflation? {
        ExpenseAnalytics.blend(weights: analytics.groupWeights(endingAt: Date(), months: 12),
                               priceChanges: ExpenseAnalytics.groupPriceChanges(from: result))
    }

    private var reminderTask: Task<Void, Never>?

    func scheduleCardReminders() {
        reminderTask?.cancel()
        let cards = ledger.cards
        let transactions = ledger.transactions
        reminderTask = Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            await CardReminderService.reschedule(cards: cards, transactions: transactions)
        }
    }

    // MARK: - Alışveriş listesi

    var shoppingItems: [ShoppingItem] { ledger.shoppingItems }

    func save(_ item: ShoppingItem) {
        ledger.upsert(item)
        changed()
    }

    func deleteShoppingItem(_ id: UUID) {
        ledger.deleteShoppingItem(id)
        changed()
    }

    func clearDoneShoppingItems() {
        ledger.clearDoneShoppingItems()
        changed()
    }

    var shoppingEstimate: ShoppingEstimate { ShoppingEstimate.make(items: ledger.shoppingItems, ledger: ledger) }

    /// Ürün adına göre öneriler (alışveriş listesi için).
    func productSuggestions(_ text: String, limit: Int = 6) -> [TrackedProduct] {
        let query = TextNormalizer.fold(text.trimmingCharacters(in: .whitespaces))
        guard query.count >= 2 else { return [] }
        return ledger.products.filter { TextNormalizer.fold($0.name).contains(query) }.prefix(limit).map { $0 }
    }

    // MARK: - Birikimler

    var holdings: [SavingsHolding] { ledger.holdings }
    var quotes: [AssetQuote] { ledger.quotes }
    var quotesError: String?
    var isRefreshingQuotes = false
    var ratesDate: Date?
    var goldAvailable = true

    var savingsSummary: SavingsSummary {
        SavingsSummary.make(holdings: ledger.holdings, quotes: ledger.quotes, cpi: cpiSeries)
    }

    func quote(_ asset: SavingsAsset) -> AssetQuote? { ledger.quote(asset) }

    func save(_ holding: SavingsHolding) {
        ledger.upsert(holding)
        changed()
    }

    func deleteHolding(_ id: UUID) {
        ledger.deleteHolding(id)
        changed()
    }

    func setManualQuote(_ asset: SavingsAsset, price: Decimal?) {
        ledger.setManualQuote(asset, price: price)
        changed()
        if price == nil { Task { await refreshQuotes() } }
    }

    func refreshQuotes() async {
        guard !isRefreshingQuotes else { return }
        isRefreshingQuotes = true
        defer { isRefreshingQuotes = false }
        do {
            let out = try await RateService.fetch()
            ledger.mergeAutomaticQuotes(out.quotes)
            ratesDate = out.date
            goldAvailable = out.goldAvailable
            quotesError = out.goldAvailable ? nil : "Altın fiyatı alınamadı; altın için fiyatı elle girebilirsin."
            changed()
        } catch {
            quotesError = "Kurlar güncellenemedi. İnternet bağlantını kontrol et ya da fiyatı elle gir."
        }
    }

    /// Kira kategorisindeki etkin tekrarlayan kural (kira hesaplayıcıyı doldurmak için).
    var rentRule: RecurringRule? {
        let rentID = ledger.categories.first { $0.defaultKey == "kira" }?.id
        return ledger.recurringRules.first { $0.isActive && $0.kind == .expense && $0.categoryID == rentID }
    }
}
