import Foundation

/// Uygulamanın tüm verisi. Diske tek bir JSON dosyası olarak yazılır.
struct Ledger: Codable, Sendable {
    /// Şema sürümü. 1: fiş/ürün. 2: gider takibi eklendi.
    static let currentVersion = 2

    var version = Ledger.currentVersion
    var receipts: [Receipt] = []
    var products: [TrackedProduct] = []
    var aliases: [ProductAlias] = []
    var cpi: [CPIReference] = CPIDefaults.bundled
    var cpiUpdatedAt: Date?

    // Gider takibi (sürüm 2)
    var categories: [ExpenseCategory] = DefaultCategories.all
    var transactions: [MoneyTransaction] = []
    var installmentPlans: [InstallmentPlan] = []
    var cards: [CreditCard] = []
    var recurringRules: [RecurringRule] = []
    var budgets: [BudgetLimit] = []

    // Araçlar
    var shoppingItems: [ShoppingItem] = []
    var holdings: [SavingsHolding] = []
    var quotes: [AssetQuote] = []

    var isEmpty: Bool { receipts.isEmpty }

    func product(_ id: UUID?) -> TrackedProduct? {
        guard let id else { return nil }
        return products.first { $0.id == id }
    }

    var cpiSeries: CPISeries { CPISeries(cpi) }

    // MARK: Sorgular

    func pricePoints(productID: UUID? = nil) -> [PricePoint] {
        let byID = Dictionary(products.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var result: [PricePoint] = []
        for receipt in receipts {
            for line in receipt.lines {
                guard let id = line.productID, productID == nil || id == productID, let p = byID[id],
                      line.baseQuantity > 0, line.totalPrice > 0 else { continue }
                result.append(PricePoint(productID: id, category: p.category, date: receipt.date,
                                         spend: line.totalPrice, baseQuantity: line.baseQuantity))
            }
        }
        return result
    }

    func purchases(of productID: UUID) -> [(receipt: Receipt, line: ReceiptLine)] {
        receipts.flatMap { r in r.lines.filter { $0.productID == productID }.map { (r, $0) } }
            .sorted { $0.receipt.date > $1.receipt.date }
    }

    func packagePurchases() -> [PackagePurchase] {
        let weighed = Set(products.filter(\.isWeighed).map(\.id))
        return receipts.flatMap { r in
            r.lines.compactMap { l -> PackagePurchase? in
                guard let id = l.productID, !weighed.contains(id), let price = l.packagePrice else { return nil }
                return PackagePurchase(productID: id, date: r.date, packageSize: l.packageSize, packagePrice: price)
            }
        }
    }

    /// En sık kullanılan marketler.
    var markets: [String] {
        var counts: [String: Int] = [:]
        for r in receipts where !r.market.isEmpty { counts[r.market, default: 0] += 1 }
        let known = ReceiptParser.knownMarkets.map(\.name) + ["Pazar", "Fırın", "Manav", "Kasap"]
        let used = counts.sorted { $0.value > $1.value }.map(\.key)
        return used + known.filter { !used.contains($0) }
    }

    // MARK: Değişiklikler

    @discardableResult
    mutating func commit(_ draft: ReceiptDraft, imageFileName: String? = nil) -> Receipt {
        let market = draft.market.trimmingCharacters(in: .whitespaces)
        var lines: [ReceiptLine] = []
        // Aynı fişte aynı yeni ürün iki satırda geçiyorsa ürün bir kez oluşturulur.
        var createdHere: [UUID] = []
        for l in draft.lines where l.include && l.totalPrice > 0 && l.quantity > 0 {
            var productID = l.productID
            let size = l.isWeighed ? 1 : max(l.packageSize, 0.000_001)
            if let id = productID, let index = products.firstIndex(where: { $0.id == id }) {
                // Paket büyüklüğü değiştiyse (gizli zam) ürünün güncel boyutu da güncellenir.
                if !products[index].isWeighed, products[index].unit == l.unit,
                   abs(products[index].packageSize - size) > 1e-9,
                   draft.date >= (lastPurchaseDate(of: id) ?? .distantPast) {
                    products[index].packageSize = size
                }
            } else if let twin = products.first(where: { p in
                createdHere.contains(p.id) && p.unit == l.unit && p.isWeighed == l.isWeighed
                    && abs(p.packageSize - size) < 1e-9
                    && TextNormalizer.fold(p.name) == TextNormalizer.fold(l.displayName)
            }) {
                productID = twin.id
            } else {
                let p = TrackedProduct(name: l.displayName, category: l.category, unit: l.unit,
                                       packageSize: size, isWeighed: l.isWeighed)
                products.append(p)
                createdHere.append(p.id)
                productID = p.id
            }
            let raw = l.rawText.isEmpty ? l.displayName : l.rawText
            let key = TextNormalizer.aliasKey(raw)
            if let productID, !key.isEmpty {
                aliases.removeAll { $0.normalizedText == key && $0.market == (market.isEmpty ? nil : market) }
                aliases.append(ProductAlias(normalizedText: key, market: market.isEmpty ? nil : market, productID: productID))
            }
            lines.append(ReceiptLine(rawText: raw, quantity: l.quantity, packageSize: size, unit: l.unit,
                                     totalPrice: l.totalPrice, productID: productID))
        }
        let receipt = Receipt(date: draft.date, market: market, total: draft.total ?? lines.reduce(0) { $0 + $1.totalPrice },
                              lines: lines, imageFileName: imageFileName, isManual: draft.isManual)
        receipts.append(receipt)
        receipts.sort { $0.date > $1.date }
        syncReceiptTransactions()
        return receipt
    }

    func lastPurchaseDate(of productID: UUID) -> Date? {
        receipts.filter { $0.lines.contains { $0.productID == productID } }.map(\.date).max()
    }

    mutating func deleteReceipt(_ id: UUID) {
        receipts.removeAll { $0.id == id }
        // Fiş silinince bağlı gider de silinir.
        transactions.removeAll { $0.receiptID == id }
    }

    mutating func update(_ product: TrackedProduct) {
        guard let i = products.firstIndex(where: { $0.id == product.id }) else { return }
        let old = products[i]
        products[i] = product
        // Birim değiştiyse geçmiş satırların birimi de güncellenir.
        if old.unit != product.unit || old.isWeighed != product.isWeighed {
            for r in receipts.indices {
                for l in receipts[r].lines.indices where receipts[r].lines[l].productID == product.id {
                    receipts[r].lines[l].unit = product.unit
                    if product.isWeighed { receipts[r].lines[l].packageSize = 1 }
                }
            }
        }
    }

    mutating func deleteProduct(_ id: UUID) {
        products.removeAll { $0.id == id }
        aliases.removeAll { $0.productID == id }
        for r in receipts.indices {
            for l in receipts[r].lines.indices where receipts[r].lines[l].productID == id {
                receipts[r].lines[l].productID = nil
            }
        }
    }

    /// İki ürünü birleştirir: kaynak ürünün tüm alımları ve eşleşmeleri hedefe taşınır.
    mutating func merge(_ source: UUID, into target: UUID) {
        guard source != target, product(target) != nil else { return }
        for r in receipts.indices {
            for l in receipts[r].lines.indices where receipts[r].lines[l].productID == source {
                receipts[r].lines[l].productID = target
            }
        }
        for a in aliases.indices where aliases[a].productID == source {
            aliases[a].productID = target
        }
        // Hedefin barkodu yoksa kaynağınki taşınır.
        if let code = product(source)?.barcode,
           let t = products.firstIndex(where: { $0.id == target }), products[t].barcode == nil {
            products[t].barcode = code
        }
        for i in shoppingItems.indices where shoppingItems[i].productID == source {
            shoppingItems[i].productID = target
        }
        products.removeAll { $0.id == source }
    }

    /// Adı, birimi ve paket büyüklüğü aynı olan ürünleri (aynı fişte iki satır olarak okunmuş)
    /// ilk kaydedilene birleştirir. Kaç ürün birleştiğini döner.
    @discardableResult
    mutating func mergeDuplicateProducts() -> Int {
        var merged = 0
        var seen: [String: UUID] = [:]
        for p in products.sorted(by: { $0.createdAt < $1.createdAt }) {
            let key = "\(TextNormalizer.fold(p.name))|\(p.unit.rawValue)|\(p.isWeighed)|\(Int((p.packageSize * 1000).rounded()))"
            if let target = seen[key] {
                merge(p.id, into: target)
                merged += 1
            } else {
                seen[key] = p.id
            }
        }
        return merged
    }

    /// Eski sürümün bozduğu adları ("Eriklı", "Bonfıle", Kiril çöp) fişteki ham metinden yeniden üretir.
    /// Kullanıcının kendi değiştirdiği adlara dokunmaz: yalnızca eski otomatik adla birebir aynı olanlar düzelir.
    @discardableResult
    mutating func repairProductNames() -> Int {
        var repaired = 0
        for i in products.indices {
            let id = products[i].id
            let raws = receipts.flatMap { $0.lines.filter { $0.productID == id }.map(\.rawText) }
            for raw in raws where TextNormalizer.legacyDisplayName(raw) == products[i].name.trimmingCharacters(in: .whitespaces) {
                let better = TextNormalizer.displayName(raw)
                if !better.isEmpty, better != products[i].name {
                    products[i].name = better
                    repaired += 1
                }
                break
            }
        }
        return repaired
    }

    /// Uygulamayla gelen yedek TÜFE verisini ekler: eksik aylar eklenir, kayıtlı aylarda boş olan
    /// alanlar (ör. sonradan eklenen gıda TÜFE'si) doldurulur. Dolu değerlere dokunulmaz.
    mutating func mergeBundledCPI(_ bundled: [CPIReference]) {
        var byMonth = Dictionary(cpi.map { ($0.month, $0) }, uniquingKeysWith: { a, _ in a })
        for ref in bundled {
            if var existing = byMonth[ref.month] {
                existing.annualFood = existing.annualFood ?? ref.annualFood
                existing.monthlyFood = existing.monthlyFood ?? ref.monthlyFood
                existing.monthlyGeneral = existing.monthlyGeneral ?? ref.monthlyGeneral
                byMonth[ref.month] = existing
            } else {
                byMonth[ref.month] = ref
            }
        }
        cpi = byMonth.values.sorted { $0.month < $1.month }
    }

    mutating func mergeCPI(_ refs: [CPIReference], at date: Date = Date()) {
        var byMonth = Dictionary(cpi.map { ($0.month, $0) }, uniquingKeysWith: { _, b in b })
        for r in refs { byMonth[r.month] = r }
        cpi = byMonth.values.sorted { $0.month < $1.month }
        cpiUpdatedAt = date
    }
}

// MARK: - Kalıcılık ve sürüm geçişi

extension Ledger {
    /// Eski dosyalarda olmayan alanlar varsayılan değerlerle okunur; hiçbir veri kaybolmaz.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let storedVersion = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        receipts = try c.decodeIfPresent([Receipt].self, forKey: .receipts) ?? []
        products = try c.decodeIfPresent([TrackedProduct].self, forKey: .products) ?? []
        aliases = try c.decodeIfPresent([ProductAlias].self, forKey: .aliases) ?? []
        cpi = try c.decodeIfPresent([CPIReference].self, forKey: .cpi) ?? CPIDefaults.bundled
        cpiUpdatedAt = try c.decodeIfPresent(Date.self, forKey: .cpiUpdatedAt)
        categories = try c.decodeIfPresent([ExpenseCategory].self, forKey: .categories) ?? DefaultCategories.all
        transactions = try c.decodeIfPresent([MoneyTransaction].self, forKey: .transactions) ?? []
        installmentPlans = try c.decodeIfPresent([InstallmentPlan].self, forKey: .installmentPlans) ?? []
        cards = try c.decodeIfPresent([CreditCard].self, forKey: .cards) ?? []
        recurringRules = try c.decodeIfPresent([RecurringRule].self, forKey: .recurringRules) ?? []
        budgets = try c.decodeIfPresent([BudgetLimit].self, forKey: .budgets) ?? []
        shoppingItems = try c.decodeIfPresent([ShoppingItem].self, forKey: .shoppingItems) ?? []
        holdings = try c.decodeIfPresent([SavingsHolding].self, forKey: .holdings) ?? []
        quotes = try c.decodeIfPresent([AssetQuote].self, forKey: .quotes) ?? []
        version = storedVersion
        migrate()
    }

    /// Sürüm 1 → 2: varsayılan kategoriler eklenir, mevcut fişler için gider kaydı oluşturulur.
    mutating func migrate() {
        if version < 2 {
            let known = Set(categories.map(\.id))
            categories += DefaultCategories.all.filter { !known.contains($0.id) }
            syncReceiptTransactions()
        }
        version = Ledger.currentVersion
    }

    var marketCategoryID: UUID? {
        categories.first { $0.defaultKey == DefaultCategories.marketKey }?.id
            ?? categories.first { $0.kind == .expense }?.id
    }

    /// Her fişin bir gider kaydı olmasını sağlar; fişi silinmiş kayıtları kaldırır.
    /// Kullanıcının bağlı kayıtta yaptığı değişikliklere (kategori, not) dokunmaz.
    mutating func syncReceiptTransactions() {
        let receiptIDs = Set(receipts.map(\.id))
        transactions.removeAll { $0.receiptID.map { !receiptIDs.contains($0) } ?? false }
        let linked = Set(transactions.compactMap(\.receiptID))
        let category = marketCategoryID
        for r in receipts where !linked.contains(r.id) {
            let amount = Money.round(Decimal(r.total ?? r.linesTotal))
            guard amount > 0 else { continue }
            transactions.append(MoneyTransaction(kind: .expense, amount: amount, date: r.date,
                                                 note: r.market.isEmpty ? "Market fişi" : r.market,
                                                 paymentMethod: .other, categoryID: category, receiptID: r.id))
        }
        sortTransactions()
    }

    mutating func sortTransactions() {
        transactions.sort { $0.date == $1.date ? $0.createdAt > $1.createdAt : $0.date > $1.date }
    }
}

// MARK: - Gider takibi işlemleri

extension Ledger {
    func category(_ id: UUID?) -> ExpenseCategory? {
        guard let id else { return nil }
        return categories.first { $0.id == id }
    }

    func card(_ id: UUID?) -> CreditCard? {
        guard let id else { return nil }
        return cards.first { $0.id == id }
    }

    func plan(_ id: UUID?) -> InstallmentPlan? {
        guard let id else { return nil }
        return installmentPlans.first { $0.id == id }
    }

    var analytics: ExpenseAnalytics { ExpenseAnalytics(transactions: transactions, categories: categories) }

    mutating func upsert(_ t: MoneyTransaction) {
        var t = t
        t.amount = Money.round(abs(t.amount))
        if let i = transactions.firstIndex(where: { $0.id == t.id }) {
            transactions[i] = t
        } else {
            transactions.append(t)
        }
        sortTransactions()
    }

    /// Tek işlemi siler. Fişe bağlıysa fiş de silinir (aksi hâlde fiş yeniden gider üretirdi).
    mutating func deleteTransaction(_ id: UUID) {
        guard let t = transactions.first(where: { $0.id == id }) else { return }
        if let receiptID = t.receiptID {
            deleteReceipt(receiptID)
            return
        }
        transactions.removeAll { $0.id == id }
        if let planID = t.installmentPlanID, !transactions.contains(where: { $0.installmentPlanID == planID }) {
            installmentPlans.removeAll { $0.id == planID }
        }
    }

    @discardableResult
    mutating func addInstallmentPlan(title: String, total: Decimal, count: Int, purchaseDate: Date,
                                     categoryID: UUID?, cardID: UUID?, paymentMethod: PaymentMethod,
                                     calendar: Calendar = .turkey) -> InstallmentPlan {
        let (plan, items) = InstallmentService.makePlan(title: title, total: Money.round(total), count: count,
                                                        purchaseDate: purchaseDate, categoryID: categoryID,
                                                        card: card(cardID), paymentMethod: paymentMethod, calendar: calendar)
        installmentPlans.append(plan)
        transactions += items
        sortTransactions()
        return plan
    }

    /// Planı düzenler: geçmiş tarihli taksitler değişmez, kalanlar yeniden üretilir.
    mutating func updateInstallmentPlan(_ id: UUID, title: String, total: Decimal, count: Int, categoryID: UUID?,
                                        today: Date = Date(), calendar: Calendar = .turkey) {
        guard let plan = plan(id) else { return }
        let existing = transactions.filter { $0.installmentPlanID == id }
        let (updated, items) = InstallmentService.regenerate(plan: plan, newTitle: title, newTotal: Money.round(total),
                                                             newCount: count, categoryID: categoryID, existing: existing,
                                                             card: card(plan.cardID), today: today, calendar: calendar)
        transactions.removeAll { $0.installmentPlanID == id }
        transactions += items
        if let i = installmentPlans.firstIndex(where: { $0.id == id }) { installmentPlans[i] = updated }
        sortTransactions()
    }

    /// Planı ve tüm taksitlerini siler.
    mutating func deleteInstallmentPlan(_ id: UUID) {
        installmentPlans.removeAll { $0.id == id }
        transactions.removeAll { $0.installmentPlanID == id }
    }

    mutating func upsert(_ card: CreditCard) {
        if let i = cards.firstIndex(where: { $0.id == card.id }) { cards[i] = card } else { cards.append(card) }
    }

    mutating func deleteCard(_ id: UUID) {
        cards.removeAll { $0.id == id }
        for i in transactions.indices where transactions[i].cardID == id { transactions[i].cardID = nil }
        for i in installmentPlans.indices where installmentPlans[i].cardID == id { installmentPlans[i].cardID = nil }
        for i in recurringRules.indices where recurringRules[i].cardID == id { recurringRules[i].cardID = nil }
    }

    mutating func upsert(_ category: ExpenseCategory) {
        if let i = categories.firstIndex(where: { $0.id == category.id }) {
            categories[i] = category
        } else {
            var c = category
            c.sortOrder = (categories.map(\.sortOrder).max() ?? 0) + 1
            categories.append(c)
        }
    }

    /// Kullanıcı kategorisini siler; işlemler kategorisiz kalır. Varsayılan kategoriler silinmez, gizlenir.
    mutating func deleteCategory(_ id: UUID) {
        guard let c = category(id) else { return }
        if c.isDefault {
            if let i = categories.firstIndex(where: { $0.id == id }) { categories[i].isHidden = true }
            budgets.removeAll { $0.categoryID == id }
            return
        }
        categories.removeAll { $0.id == id }
        budgets.removeAll { $0.categoryID == id }
        for i in transactions.indices where transactions[i].categoryID == id { transactions[i].categoryID = nil }
        for i in installmentPlans.indices where installmentPlans[i].categoryID == id { installmentPlans[i].categoryID = nil }
        for i in recurringRules.indices where recurringRules[i].categoryID == id { recurringRules[i].categoryID = nil }
    }

    mutating func moveCategories(kind: TransactionKind, from source: IndexSet, to destination: Int) {
        var list = categories.filter { $0.kind == kind }.sorted { $0.sortOrder < $1.sortOrder }
        let moving = source.sorted().map { list[$0] }
        for index in source.sorted(by: >) { list.remove(at: index) }
        let insertAt = destination - source.filter { $0 < destination }.count
        list.insert(contentsOf: moving, at: max(0, min(insertAt, list.count)))
        for (order, c) in list.enumerated() {
            if let i = categories.firstIndex(where: { $0.id == c.id }) { categories[i].sortOrder = order }
        }
    }

    /// Kuralı ekler ya da günceller. Başlangıç, sıklık, gün ya da bitiş değiştiyse bu kuralın
    /// daha önce ürettiği ve yeni takvime uymayan işlemleri siler; böylece her ayda çift kayıt
    /// (ör. eski ve yeni maaş günü) oluşmaz. Takvime uyan işlemler (elle düzenlenmiş olsa da) kalır.
    mutating func upsert(_ rule: RecurringRule, today: Date = Date(), calendar: Calendar = .turkey) {
        if let i = recurringRules.firstIndex(where: { $0.id == rule.id }) {
            let old = recurringRules[i]
            var rule = rule
            let scheduleChanged = old.startDate != rule.startDate || old.frequency != rule.frequency
                || old.dayOfMonth != rule.dayOfMonth || old.endDate != rule.endDate
            if scheduleChanged {
                rule.lastGeneratedDate = nil
                let valid = Set(RecurringService.occurrences(of: rule, after: nil, through: today, calendar: calendar)
                    .map { calendar.dayStart($0) })
                transactions.removeAll { t in
                    t.recurringRuleID == rule.id && !valid.contains(calendar.dayStart(t.date))
                }
            }
            recurringRules[i] = rule
        } else {
            recurringRules.append(rule)
        }
    }

    /// Kuralı siler; daha önce üretilmiş işlemler kalır.
    mutating func deleteRecurringRule(_ id: UUID) {
        recurringRules.removeAll { $0.id == id }
    }

    /// Bugüne kadar eksik kalan tekrarlayan işlemleri üretir. Üretilen işlem sayısını döner.
    @discardableResult
    mutating func generateRecurring(today: Date = Date(), calendar: Calendar = .turkey) -> Int {
        let (new, rules) = RecurringService.generate(rules: recurringRules, existing: transactions, today: today, calendar: calendar)
        recurringRules = rules
        guard !new.isEmpty else { return 0 }
        transactions += new
        sortTransactions()
        return new.count
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    /// Diskteki veriyi okur (gerekirse sürüm geçişiyle). Okunamazsa hata fırlatır; çağıran taraf
    /// dosyayı yedeklemeden üzerine yazmamalıdır.
    static func decode(_ data: Data) throws -> Ledger {
        try makeDecoder().decode(Ledger.self, from: data)
    }
}

// MARK: - Alışveriş listesi ve birikimler

extension Ledger {
    mutating func upsert(_ item: ShoppingItem) {
        if let i = shoppingItems.firstIndex(where: { $0.id == item.id }) { shoppingItems[i] = item } else { shoppingItems.append(item) }
    }

    mutating func deleteShoppingItem(_ id: UUID) {
        shoppingItems.removeAll { $0.id == id }
    }

    mutating func clearDoneShoppingItems() {
        shoppingItems.removeAll(where: \.isDone)
    }

    mutating func upsert(_ holding: SavingsHolding) {
        if let i = holdings.firstIndex(where: { $0.id == holding.id }) { holdings[i] = holding } else { holdings.append(holding) }
    }

    mutating func deleteHolding(_ id: UUID) {
        holdings.removeAll { $0.id == id }
    }

    func quote(_ asset: SavingsAsset) -> AssetQuote? {
        quotes.first { $0.asset == asset }
    }

    /// Otomatik fiyatları günceller; kullanıcının elle girdiği fiyatlara dokunmaz.
    mutating func mergeAutomaticQuotes(_ new: [AssetQuote]) {
        for q in new {
            if let i = quotes.firstIndex(where: { $0.asset == q.asset }) {
                if !quotes[i].isManual { quotes[i] = q }
            } else {
                quotes.append(q)
            }
        }
    }

    mutating func setManualQuote(_ asset: SavingsAsset, price: Decimal?, date: Date = Date()) {
        quotes.removeAll { $0.asset == asset }
        if let price, price > 0 {
            quotes.append(AssetQuote(asset: asset, price: Money.round(price, scale: 4), date: date, isManual: true))
        }
    }
}
