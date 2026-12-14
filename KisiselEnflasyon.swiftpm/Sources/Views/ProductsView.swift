import Charts
import SwiftUI

struct ProductsView: View {
    enum SortOrder: String, CaseIterable, Identifiable {
        case change = "En çok artan"
        case recent = "Son alınan"
        case name = "Ada göre"
        var id: String { rawValue }
    }

    @Environment(DataStore.self) private var store
    @State private var search = ""
    @State private var sort: SortOrder = .change
    @State private var category: ProductCategory?
    @State private var scanning = false

    private var items: [TrackedProduct] {
        var list = store.products
        if let category { list = list.filter { $0.category == category } }
        if !search.isEmpty {
            let q = TextNormalizer.fold(search)
            list = list.filter { TextNormalizer.fold($0.name).contains(q) }
        }
        switch sort {
        case .name:
            list.sort { $0.name.localizedCompare($1.name) == .orderedAscending }
        case .recent:
            list.sort { (store.statsByProduct[$0.id]?.lastDate ?? .distantPast) > (store.statsByProduct[$1.id]?.lastDate ?? .distantPast) }
        case .change:
            list.sort { (store.statsByProduct[$0.id]?.change ?? -.infinity) > (store.statsByProduct[$1.id]?.change ?? -.infinity) }
        }
        return list
    }

    var body: some View {
        Group {
            List(items) { p in
                NavigationLink { ProductDetailView(productID: p.id) } label: { ProductRow(product: p, stats: store.statsByProduct[p.id]) }
            }
            .searchable(text: $search, prompt: "Ürün ara")
            .overlay {
                if store.products.isEmpty {
                    ContentUnavailableView("Ürün yok", systemImage: "cart",
                                           description: Text("Fiş ekledikçe ürünlerin burada listelenir."))
                }
            }
            .navigationTitle("Ürünler")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { scanning = true } label: { Image(systemName: "barcode.viewfinder") }
                        .accessibilityLabel("Barkod okut")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Sırala", selection: $sort) {
                            ForEach(SortOrder.allCases) { Text($0.rawValue).tag($0) }
                        }
                        Picker("Kategori", selection: $category) {
                            Text("Tümü").tag(ProductCategory?.none)
                            ForEach(ProductCategory.allCases) { c in
                                Label(c.title, systemImage: c.symbol).tag(ProductCategory?.some(c))
                            }
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                    }
                }
            }
            .sheet(isPresented: $scanning) { BarcodeFlowView(purpose: .lookup) }
        }
    }
}

struct ProductRow: View {
    var product: TrackedProduct
    var stats: ProductPriceStats?

    var body: some View {
        HStack {
            Image(systemName: product.category.symbol)
                .foregroundStyle(.secondary)
                .frame(width: 24)
            VStack(alignment: .leading) {
                Text(product.name).lineLimit(1)
                Text(Fmt.unitPrice(stats?.lastUnitPrice, unit: product.unit))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if stats?.change != nil { ChangeBadge(change: stats?.change) }
        }
    }
}

struct ProductDetailView: View {
    let productID: UUID
    @Environment(DataStore.self) private var store
    @Environment(PremiumStore.self) private var premium
    @Environment(\.dismiss) private var dismiss
    @State private var showEdit = false
    @State private var showMerge = false
    @State private var confirmDelete = false
    @State private var showTarget = false
    @State private var targetText = ""

    private func setTarget(_ value: Double?, for product: TrackedProduct) {
        var p = product
        p.targetUnitPrice = value
        store.update(p)
    }

    var body: some View {
        if let product = store.product(productID) {
            content(product)
        } else {
            ContentUnavailableView("Ürün bulunamadı", systemImage: "cart")
        }
    }

    private func content(_ product: TrackedProduct) -> some View {
        let allPoints = store.pricePoints(for: productID).sorted { $0.date < $1.date }
        let start = store.freeWindowStart
        let points = premium.isPremium ? allPoints : allPoints.filter { MonthKey($0.date) >= start }
        let hiddenOnes = store.hiddenIncreases.filter { $0.productID == productID }
        let stats = store.statsByProduct[productID]

        return List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(Fmt.unitPrice(stats?.lastUnitPrice, unit: product.unit))
                            .font(.title2.bold().monospacedDigit())
                        Spacer()
                        ChangeBadge(change: stats?.change)
                    }
                    if let s = stats, s.change != nil {
                        Text("\(Fmt.date(s.firstDate)) tarihinden bu yana")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Chart(points, id: \.self) { p in
                        LineMark(x: .value("Tarih", p.date), y: .value("Birim fiyat", p.unitPrice))
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("Tarih", p.date), y: .value("Birim fiyat", p.unitPrice))
                    }
                    .foregroundStyle(Theme.personal)
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartYAxisLabel("TL/\(product.unit.label)")
                    .frame(height: 200)
                    if !premium.isPremium && allPoints.count > points.count {
                        Label("Ücretsiz sürümde son 3 ay gösterilir. Tüm geçmiş Premium'da.", systemImage: "lock")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            if !hiddenOnes.isEmpty {
                Section("Gizli zam") {
                    ForEach(hiddenOnes) { h in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Paket \(Fmt.size(h.oldSize, unit: product.unit)) → \(Fmt.size(h.newSize, unit: product.unit))")
                                .font(.body.weight(.medium))
                            Text("Paket fiyatı \(Fmt.signedPercent(h.packagePriceChange)), birim fiyat \(Fmt.signedPercent(h.unitPriceChange))")
                                .font(.caption)
                            Text(Fmt.date(h.date)).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("Bilgiler") {
                LabeledContent("Kategori", value: product.category.title)
                LabeledContent("Satış", value: product.isWeighed ? "Tartılarak (\(product.unit.label))" : Fmt.size(product.packageSize, unit: product.unit))
                LabeledContent("Barkod", value: product.barcode ?? "Bağlı değil")
                if let s = stats {
                    LabeledContent("Alım sayısı", value: "\(s.purchaseCount)")
                    LabeledContent("Toplam harcama", value: Fmt.tl(s.totalSpend))
                }
            }

            Section("Alımlar") {
                ForEach(store.purchases(of: productID), id: \.line.id) { item in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(item.receipt.market)
                            Text(Fmt.date(item.receipt.date)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing) {
                            Text(Fmt.tl(item.line.totalPrice)).monospacedDigit()
                            Text(Fmt.unitPrice(item.line.unitPrice, unit: item.line.unit))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section {
                HStack {
                    Text("Hedef birim fiyat")
                    Spacer()
                    Text(product.targetUnitPrice.map { Fmt.unitPrice($0, unit: product.unit) } ?? "Yok")
                        .foregroundStyle(.secondary)
                }
                Button(product.targetUnitPrice == nil ? "Hedef fiyat belirle" : "Hedefi değiştir") {
                    targetText = product.targetUnitPrice.map { Fmt.editable(Money.round(Decimal($0))) } ?? ""
                    showTarget = true
                }
                if product.targetUnitPrice != nil {
                    Button("Hedefi kaldır", role: .destructive) { setTarget(nil, for: product) }
                }
            } header: {
                Text("Fiyat hedefi")
            } footer: {
                Text("Bu ürünü bir fişte hedef fiyata ya da altına aldığında uygulama haber verir. Uygulama marketlerin güncel fiyatını bilmez; yalnızca senin eklediğin fişlere bakar.")
            }

            Section {
                MarketFiyatiLink(productName: product.name)
            } header: {
                Text("Diğer marketler")
            } footer: {
                Text("Ticaret Bakanlığı'nın Market Fiyatı sitesinde bu ürünü arar; zincir marketlerin güncel fiyatlarını orada görebilirsin. Uygulama siteden veri almaz.")
            }

            Section {
                Button("Başka bir ürünle birleştir") { showMerge = true }
                Button("Ürünü sil", role: .destructive) { confirmDelete = true }
            } footer: {
                Text("Aynı ürün iki farklı isimle kaydedildiyse birleştir; fiyat geçmişi tek çizgide toplanır.")
            }
        }
        .navigationTitle(product.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Düzenle") { showEdit = true }
            }
        }
        .alert("Hedef birim fiyat (TL/\(product.unit.label))", isPresented: $showTarget) {
            TextField("Örn. 45,00", text: $targetText).keyboardType(.decimalPad)
            Button("Vazgeç", role: .cancel) {}
            Button("Kaydet") {
                if let value = Money.parse(targetText), value > 0 {
                    setTarget(Money.double(value), for: product)
                }
            }
        }
        .sheet(isPresented: $showEdit) { ProductEditView(product: product) }
        .sheet(isPresented: $showMerge) { MergePickerView(source: product) }
        .confirmationDialog("Ürün silinsin mi? Fişlerdeki satırlar kalır ama hesaplamadan çıkar.",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Sil", role: .destructive) {
                store.deleteProduct(productID)
                dismiss()
            }
        }
    }
}

struct ProductEditView: View {
    @State var product: TrackedProduct
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var scanning = false
    @State private var barcodeText = ""

    private var barcodeInvalid: Bool {
        !barcodeText.trimmingCharacters(in: .whitespaces).isEmpty && Barcode.normalize(barcodeText) == nil
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Ad", text: $product.name)
                Picker("Kategori", selection: $product.category) {
                    ForEach(ProductCategory.allCases) { c in Label(c.title, systemImage: c.symbol).tag(c) }
                }
                Toggle("Tartılarak satılır", isOn: $product.isWeighed)
                Picker("Birim", selection: $product.unit) {
                    ForEach(UnitKind.allCases) { u in Text(u.label).tag(u) }
                }
                .pickerStyle(.segmented)
                if !product.isWeighed {
                    DecimalField(title: "Güncel paket", value: $product.packageSize, suffix: product.unit.label)
                }
                Section {
                    HStack {
                        TextField("Barkod (isteğe bağlı)", text: $barcodeText)
                            .keyboardType(.numberPad)
                        Button { scanning = true } label: { Image(systemName: "barcode.viewfinder") }
                            .accessibilityLabel("Barkod okut")
                    }
                } footer: {
                    if barcodeInvalid {
                        Text("Bu numara geçerli bir barkod değil.").foregroundStyle(.red)
                    } else {
                        Text("Barkodu bağlarsan Ürünler'de ve alışveriş listesinde okutarak bu ürünü bulursun.")
                    }
                }
            }
            .onAppear { barcodeText = product.barcode ?? "" }
            .sheet(isPresented: $scanning) {
                BarcodeFlowView(purpose: .capture { barcodeText = $0 })
            }
            .navigationTitle("Ürünü düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        let trimmed = barcodeText.trimmingCharacters(in: .whitespaces)
                        product.barcode = trimmed.isEmpty ? nil : Barcode.normalize(trimmed)
                        store.update(product)
                        dismiss()
                    }
                    .disabled(product.name.trimmingCharacters(in: .whitespaces).isEmpty || barcodeInvalid)
                }
            }
        }
    }
}

struct MergePickerView: View {
    let source: TrackedProduct
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var candidates: [TrackedProduct] {
        let others = store.products.filter { $0.id != source.id }
        let srcTokens = TextNormalizer.tokens(source.name)
        let filtered = search.isEmpty ? others : others.filter { TextNormalizer.fold($0.name).contains(TextNormalizer.fold(search)) }
        return filtered.sorted {
            ProductMatcher.similarity(srcTokens, TextNormalizer.tokens($0.name)) >
                ProductMatcher.similarity(srcTokens, TextNormalizer.tokens($1.name))
        }
    }

    var body: some View {
        NavigationStack {
            List(candidates) { p in
                Button {
                    store.merge(source.id, into: p.id)
                    dismiss()
                } label: {
                    VStack(alignment: .leading) {
                        Text(p.name)
                        Text(p.category.title).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .searchable(text: $search)
            .navigationTitle("\(source.name) → ?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
            }
        }
    }
}
