import SwiftUI

// MARK: - Araçlar kartı (Özet ekranında)

struct ToolsCard: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        Card {
            Text("Araçlar").font(.headline)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                tool("Birikimler", "circle.hexagongrid.fill", .yellow, savingsSubtitle) { SavingsView() }
                tool("Alışveriş listesi", "checklist", .green, shoppingSubtitle) { ShoppingListView() }
                tool("Kira artışı", "house.fill", .purple, "Yasal üst sınır") { RentCalculatorView() }
                tool("Abonelikler", "repeat", .blue, subscriptionsSubtitle) { SubscriptionsView() }
                tool("Birim fiyat", "scalemass.fill", .orange, "Hangisi ucuz?") { UnitPriceCalculatorView() }
                tool("Yıl özeti", "sparkles", .pink, "Paylaşılabilir kart") { YearReviewView() }
                tool("Maaşın alım gücü", "banknote.fill", .teal, "Enflasyona karşı") { PurchasingPowerView() }
            }
        }
    }

    private var savingsSubtitle: String {
        store.holdings.isEmpty ? "Altın, döviz" : Fmt.money(store.savingsSummary.totalValue)
    }

    private var shoppingSubtitle: String {
        let open = store.shoppingItems.filter { !$0.isDone }.count
        return open == 0 ? "Liste boş" : "\(open) ürün"
    }

    private var subscriptionsSubtitle: String {
        let items = Subscriptions.items(rules: store.recurringRules, transactions: store.transactions)
        return items.isEmpty ? "Düzenli ödemeler" : "\(Fmt.money(items.reduce(Decimal(0)) { $0 + $1.monthly }))/ay"
    }

    private func tool<D: View>(_ title: String, _ symbol: String, _ color: Color, _ subtitle: String,
                               @ViewBuilder destination: @escaping () -> D) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(color)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Kira artışı

struct RentCalculatorView: View {
    @Environment(DataStore.self) private var store
    @State private var rentText = ""
    @State private var renewal = Date()
    @State private var loaded = false
    @State private var updated = false

    private var rent: Decimal? { Money.parse(rentText) }
    private var renewalMonth: MonthKey { MonthKey(renewal) }
    private var result: RentIncrease.Result? {
        guard let rent, rent > 0 else { return nil }
        return RentIncrease.calculate(rent: rent, renewal: renewalMonth, series: store.cpiSeries)
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("₺").foregroundStyle(.secondary)
                    TextField("Şu anki aylık kira", text: $rentText).keyboardType(.decimalPad)
                }
                DatePicker("Kira yenileme tarihi", selection: $renewal, displayedComponents: .date)
            } footer: {
                Text("Sözleşmenin yenilendiği (kira yılının başladığı) tarih.")
            }

            if let r = result {
                Section("Sonuç") {
                    LabeledContent("Azami artış oranı", value: Fmt.percent(r.rate, digits: 2))
                    LabeledContent("Azami yeni kira", value: Fmt.money(r.newRent))
                        .font(.headline)
                    LabeledContent("Artış tutarı", value: Fmt.money(r.increase))
                    Text("\(r.month.longLabel) itibarıyla 12 aylık TÜFE ortalamalarına göre değişim\(r.isExact ? "" : " (yaklaşık)").")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if r.isProvisional {
                        Label("Yenileme ayından önceki ayın verisi henüz açıklanmadı; en son açıklanan \(r.month.longLabel) oranı kullanıldı. TÜİK her ayın 3'ünde yeni oranı açıklar.",
                              systemImage: "clock")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
                if let rule = store.rentRule {
                    Section {
                        Button(updated ? "Kira kaydı güncellendi" : "Kira kaydını \(Fmt.money(r.newRent)) yap") {
                            var copy = rule
                            copy.amount = r.newRent
                            store.save(copy)
                            updated = true
                        }
                        .disabled(updated || rule.amount == r.newRent)
                    } footer: {
                        Text("Tekrarlayan \"\(rule.title)\" işleminin tutarı bundan sonraki ödemeler için değişir.")
                    }
                }
            } else if rent != nil {
                Section {
                    Text("Bu tarih için TÜFE verisi bulunamadı. Ayarlar > TÜFE verisini güncelle'yi dene.")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Text("Konut ve iş yeri kiralarında, kira yılı yenilendiğinde artış bir önceki kira yılındaki 12 aylık TÜFE ortalamalarına göre değişim oranını geçemez (TBK 344). Bu oran yasal üst sınırdır; taraflar daha düşük bir artışta anlaşabilir. Hesap bilgilendirme amaçlıdır.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Kira artışı")
        .keyboardDoneButton()
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let rule = store.rentRule {
                rentText = Fmt.editable(rule.amount)
                // Kira yılı genellikle kuralın başladığı ayda yenilenir: sıradaki yıl dönümü.
                let cal = Calendar.turkey
                var next = rule.startDate
                while next < Date(), let d = cal.date(byAdding: .year, value: 1, to: next) { next = d }
                renewal = next
            }
        }
    }
}

// MARK: - Abonelikler

struct SubscriptionsView: View {
    @Environment(DataStore.self) private var store
    @State private var editing: RecurringRule?

    var body: some View {
        let items = Subscriptions.items(rules: store.recurringRules, transactions: store.transactions)
        let monthly = items.reduce(Decimal(0)) { $0 + $1.monthly }
        List {
            if !items.isEmpty {
                Section {
                    LabeledContent("Aylık toplam", value: Fmt.money(monthly))
                    LabeledContent("Yıllık toplam", value: Fmt.money(monthly * 12))
                    let increased = items.filter { ($0.priceChange ?? 0) > 0 }
                    if !increased.isEmpty {
                        Label("\(increased.count) ödemenin tutarı ilk ödemeye göre arttı.", systemImage: "arrow.up.right")
                            .font(.footnote)
                            .foregroundStyle(Theme.up)
                    }
                }
            }
            Section {
                ForEach(items) { item in
                    Button { editing = item.rule } label: {
                        HStack {
                            CategoryBadge(category: store.category(item.rule.categoryID), size: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.rule.title)
                                Text("\(item.rule.frequency.title) \(Fmt.money(item.rule.amount)) · yılda \(Fmt.money(item.yearly))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(Fmt.money(item.monthly))/ay").monospacedDigit()
                                if let change = item.priceChange, let first = item.firstAmount {
                                    Text("ilk \(Fmt.money(first))").font(.caption2).foregroundStyle(.secondary)
                                    ChangeBadge(change: change)
                                }
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                NavigationLink { RecurringRulesView() } label: { Label("Tekrarlayan işlemleri yönet", systemImage: "repeat") }
            } footer: {
                Text("Etkin tekrarlayan giderlerin (kira, faturalar, Netflix, telefon...) aylık karşılığı. Bir aboneliğin tutarını güncellediğinde ilk ödemeye göre artışı gösterilir.")
            }
        }
        .navigationTitle("Abonelikler")
        .overlay {
            if items.isEmpty {
                ContentUnavailableView("Düzenli ödeme yok", systemImage: "repeat",
                                       description: Text("➕ ile gider eklerken \"Tekrarlayan\"ı aç veya Tekrarlayan işlemler'den ekle."))
            }
        }
        .sheet(item: $editing) { RecurringRuleEditView(rule: $0) }
    }
}

// MARK: - Alışveriş listesi

struct ShoppingListView: View {
    @Environment(DataStore.self) private var store
    @State private var newText = ""
    @State private var scanFlow: ScanFlowView.Mode?
    @State private var barcodeScan = false
    @FocusState private var focused: Bool

    var body: some View {
        let estimate = store.shoppingEstimate
        let open = store.shoppingItems.filter { !$0.isDone }
        let done = store.shoppingItems.filter(\.isDone)
        List {
            Section {
                HStack {
                    TextField("Ürün ekle (ör. süt)", text: $newText)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit { add(name: newText, product: nil) }
                    Button { add(name: newText, product: nil) } label: { Image(systemName: "plus.circle.fill") }
                        .disabled(newText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ForEach(store.productSuggestions(newText)) { p in
                    Button { add(name: p.name, product: p) } label: {
                        HStack {
                            Image(systemName: "arrow.turn.down.right").foregroundStyle(.secondary)
                            Text(p.name)
                            Spacer()
                            if let s = store.statsByProduct[p.id] {
                                Text(Fmt.unitPrice(s.lastUnitPrice, unit: p.unit)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            } footer: {
                Text("Fişlerindeki bir ürünü seçersen ya da barkodunu okutursan son fiyatından tahmini tutar ve en ucuz market gösterilir. Bir ürünü basılı tutarak Market Fiyatı sitesinde karşılaştırabilirsin.")
            }

            if !open.isEmpty {
                Section {
                    ForEach(open) { item in row(item, line: estimate.lines[item.id]) }
                        .onDelete { offsets in for i in offsets { store.deleteShoppingItem(open[i].id) } }
                } header: {
                    Text("Alınacaklar")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Tahmini toplam: \(Fmt.tl(estimate.total))\(estimate.missing > 0 ? " (\(estimate.missing) ürünün fiyatı bilinmiyor)" : "")")
                            .font(.subheadline.weight(.semibold))
                        if let best = estimate.bestMarket {
                            Text("Bu liste son fiyatlarla en ucuz \(best.name) marketinde: yaklaşık \(Fmt.tl(best.total)).")
                        }
                    }
                }
            }
            if !done.isEmpty {
                Section {
                    ForEach(done) { item in row(item, line: nil) }
                        .onDelete { offsets in for i in offsets { store.deleteShoppingItem(done[i].id) } }
                    Button("Alınanları temizle", role: .destructive) { store.clearDoneShoppingItems() }
                } header: {
                    Text("Alındı")
                }
            }
        }
        .navigationTitle("Alışveriş listesi")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { barcodeScan = true } label: { Image(systemName: "barcode.viewfinder") }
                    .accessibilityLabel("Barkod okut")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { scanFlow = .scan } label: { Image(systemName: "doc.viewfinder") }
                    .accessibilityLabel("Fiş tara")
            }
        }
        .keyboardDoneButton()
        .sheet(item: $scanFlow) { ScanFlowView(mode: $0) }
        .sheet(isPresented: $barcodeScan) {
            BarcodeFlowView(purpose: .pick(product: { product in add(name: product.name, product: product) },
                                           name: { add(name: $0, product: nil) }))
        }
    }

    private func add(name: String, product: TrackedProduct?) {
        let text = name.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        // Yazılan ad tam olarak bir ürünse onunla eşleştir.
        let match = product ?? store.products.first { TextNormalizer.fold($0.name) == TextNormalizer.fold(text) }
        store.save(ShoppingItem(name: match?.name ?? text, productID: match?.id))
        newText = ""
        focused = true
    }

    private func row(_ item: ShoppingItem, line: ShoppingEstimate.Line?) -> some View {
        let product = store.product(item.productID)
        return HStack(alignment: .top) {
            Button {
                var copy = item
                copy.isDone.toggle()
                store.save(copy)
            } label: {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isDone ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).strikethrough(item.isDone).foregroundStyle(item.isDone ? .secondary : .primary)
                if let line, let market = line.cheapestMarket, let unit = line.cheapestUnitPrice, let product {
                    Text("En ucuz: \(market) \(Fmt.unitPrice(unit, unit: product.unit))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if !item.isDone {
                VStack(alignment: .trailing, spacing: 4) {
                    Stepper(value: Binding(get: { item.quantity }, set: { q in
                        var copy = item
                        copy.quantity = q
                        store.save(copy)
                    }), in: (product?.isWeighed == true ? 0.25 : 1)...99, step: product?.isWeighed == true ? 0.25 : 1) {
                        Text(product?.isWeighed == true ? "\(Fmt.trimmed(item.quantity)) kg" : "×\(Fmt.trimmed(item.quantity))")
                            .font(.caption.monospacedDigit())
                    }
                    .fixedSize()
                    if let estimate = line?.estimate {
                        Text(Fmt.tl(estimate)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .contextMenu {
            MarketFiyatiLink(productName: item.name)
        }
    }
}

// MARK: - Birim fiyat karşılaştırma

struct UnitPriceCalculatorView: View {
    struct Option: Identifiable {
        var id = UUID()
        var priceText = ""
        var amountText = ""
    }

    enum Measure: String, CaseIterable, Identifiable {
        case weight, volume, count
        var id: String { rawValue }
        var title: String { self == .weight ? "Ağırlık" : self == .volume ? "Hacim" : "Adet" }
        var smallLabel: String { self == .weight ? "g" : self == .volume ? "ml" : "adet" }
        var baseLabel: String { self == .weight ? "kg" : self == .volume ? "L" : "adet" }
    }

    @State private var measure: Measure = .weight
    @State private var options = [Option(), Option()]

    private func unitPrice(_ o: Option) -> Double? {
        guard let p = Money.parse(o.priceText), let a = Money.parse(o.amountText) else { return nil }
        return UnitPriceCompare.unitPrice(price: Money.double(p), amount: Money.double(a), inSmallUnits: measure != .count)
    }

    var body: some View {
        let prices = options.map(unitPrice)
        let best = prices.compactMap { $0 }.min()
        Form {
            Picker("Ölçü", selection: $measure) {
                ForEach(Measure.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            ForEach(Array(options.enumerated()), id: \.element.id) { index, _ in
                Section {
                    HStack {
                        Text("Fiyat")
                        TextField("₺", text: $options[index].priceText).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Miktar")
                        TextField(measure.smallLabel, text: $options[index].amountText).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        Text(measure.smallLabel).foregroundStyle(.secondary)
                    }
                    if let p = prices[index] {
                        HStack {
                            Text("\(Fmt.tl(p)) / \(measure.baseLabel)").font(.headline.monospacedDigit())
                            Spacer()
                            if let best, p <= best + 1e-9 {
                                Label("En ucuz", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                            } else if let best, best > 0 {
                                Text("\(Fmt.percent(p / best - 1, digits: 0)) pahalı").foregroundStyle(Theme.up)
                            }
                        }
                    }
                } header: {
                    Text("Seçenek \(index + 1)")
                }
            }
            Section {
                if options.count < 4 {
                    Button("Seçenek ekle") { options.append(Option()) }
                }
                Button("Temizle", role: .destructive) { options = [Option(), Option()] }
            }
        }
        .navigationTitle("Birim fiyat")
        .keyboardDoneButton()
    }
}
