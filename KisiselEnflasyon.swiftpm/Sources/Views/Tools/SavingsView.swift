import SwiftUI
import UniformTypeIdentifiers

/// Birikimler: altın, döviz ve diğer varlıkların alış fiyatına göre güncel değeri ve enflasyona karşı durumu.
struct SavingsView: View {
    @Environment(DataStore.self) private var store
    @State private var editing: SavingsHolding?
    @State private var adding = false
    @State private var priceEditing: SavingsAsset?
    @State private var exportURL: URL?
    @State private var showImporter = false
    @State private var importMessage: String?

    var body: some View {
        let summary = store.savingsSummary
        List {
            if !store.holdings.isEmpty {
                Section { totals(summary) }
            }
            Section {
                ForEach(summary.rows) { row in
                    Button { editing = row.holding } label: { HoldingRow(row: row) }
                        .buttonStyle(.plain)
                }
                .onDelete { offsets in
                    for i in offsets { store.deleteHolding(summary.rows[i].holding.id) }
                }
                Button { adding = true } label: { Label("Birikim ekle", systemImage: "plus") }
            } header: {
                Text("Varlıklar")
            }
            if !usedAssets.isEmpty {
                Section {
                    ForEach(usedAssets) { asset in
                        Button { priceEditing = asset } label: { priceRow(asset) }
                            .buttonStyle(.plain)
                    }
                    Button {
                        Task { await store.refreshQuotes() }
                    } label: {
                        HStack {
                            Text("Kurları güncelle")
                            if store.isRefreshingQuotes { Spacer(); ProgressView() }
                        }
                    }
                    if let error = store.quotesError {
                        Text(error).font(.footnote).foregroundStyle(.red)
                    }
                } header: {
                    Text("Güncel fiyatlar")
                } footer: {
                    Text("Döviz: TCMB efektif olmayan satış kuru\(store.ratesDate.map { " (\(Fmt.date($0)))" } ?? ""). Altın: ons fiyatı × dolar kuru ile has altın değeri; kuyumcu fiyatı işçilik ve makas nedeniyle farklı olabilir. Fiyata dokunup elle girebilirsin.")
                }
            }
        }
        .navigationTitle("Birikimler")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if let exportURL, !store.holdings.isEmpty {
                        ShareLink(item: exportURL) { Label("Dışa aktar (CSV)", systemImage: "square.and.arrow.up") }
                    }
                    Button { showImporter = true } label: { Label("İçe aktar (CSV)", systemImage: "square.and.arrow.down") }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Dışa ve içe aktar")
            }
        }
        .onAppear { exportURL = store.exportHoldingsCSV() }
        .onChange(of: store.holdings) { _, _ in exportURL = store.exportHoldingsCSV() }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.commaSeparatedText, .plainText, .text]) { result in
            switch result {
            case .success(let url):
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url),
                      let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1254) else {
                    importMessage = "Dosya okunamadı."
                    return
                }
                let r = store.importHoldings(csv: text)
                var parts = ["\(r.added) birikim eklendi."]
                if r.duplicates > 0 { parts.append("\(r.duplicates) kayıt zaten vardı, atlandı.") }
                if r.invalid > 0 { parts.append("\(r.invalid) satır okunamadı.") }
                if r.added == 0, r.duplicates == 0, r.invalid > 0 {
                    parts.append("Sütunlar: Varlık; Ad; Miktar; Birim maliyet (TL); Tarih (gg.aa.yyyy); Not.")
                }
                importMessage = parts.joined(separator: " ")
            case .failure:
                importMessage = "Dosya açılamadı."
            }
        }
        .alert("İçe aktarma", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(importMessage ?? "")
        }
        .overlay {
            if store.holdings.isEmpty {
                ContentUnavailableView {
                    Label("Birikim yok", systemImage: "circle.hexagongrid")
                } description: {
                    Text("Altın, döviz veya başka bir birikimini aldığın fiyatla ekle; güncel değerini ve enflasyona karşı durumunu görelim.")
                } actions: {
                    Button("Birikim ekle") { adding = true }.buttonStyle(.borderedProminent)
                }
            }
        }
        .refreshable { await store.refreshQuotes() }
        .task { await refreshIfStale() }
        .sheet(item: $editing) { HoldingEditView(holding: $0) }
        .sheet(isPresented: $adding) { HoldingEditView(holding: nil) }
        .sheet(item: $priceEditing) { ManualPriceView(asset: $0) }
    }

    private var usedAssets: [SavingsAsset] {
        SavingsAsset.allCases.filter { a in store.holdings.contains { $0.asset == a } }
    }

    private func refreshIfStale() async {
        let auto = store.quotes.filter { !$0.isManual }.map(\.date)
        if let newest = auto.max(), Date().timeIntervalSince(newest) < 30 * 60 { return }
        await store.refreshQuotes()
    }

    private func totals(_ s: SavingsSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Toplam değer").font(.subheadline).foregroundStyle(.secondary)
            Text(Fmt.money(s.totalValue))
                .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
            HStack {
                Text("Maliyet \(Fmt.money(s.totalCost))").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Text(Fmt.signedMoney(s.totalGain)).monospacedDigit()
                    .foregroundStyle(s.totalGain >= 0 ? ExpenseStyle.income : ExpenseStyle.expense)
                ReturnBadge(change: s.totalReturn)
            }
            Divider()
            let beat = s.totalValue >= s.inflationAdjustedCost
            Label(beat ? "Enflasyonun üstünde" : "Enflasyonun altında",
                  systemImage: beat ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(beat ? ExpenseStyle.income : ExpenseStyle.expense)
            Text("Paran alış tarihlerinden bu yana TÜFE kadar artsaydı bugün \(Fmt.money(s.inflationAdjustedCost)) olurdu. Fark: \(Fmt.signedMoney(s.totalValue - s.inflationAdjustedCost)).")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if s.unpricedCount > 0 {
                Text("\(s.unpricedCount) varlığın güncel fiyatı yok; toplamda maliyetiyle sayıldı.")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
    }

    private func priceRow(_ asset: SavingsAsset) -> some View {
        let q = store.quote(asset)
        return HStack {
            Image(systemName: asset.symbol).foregroundStyle(asset.isGold ? Color.yellow : Color.accentColor)
            Text(asset.title)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(q.map { Fmt.money($0.price) } ?? "Fiyat yok").monospacedDigit()
                Text(q.map { $0.isManual ? "elle girildi" : "otomatik" } ?? "dokun ve gir")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}

struct HoldingRow: View {
    var row: SavingsSummary.Row

    var body: some View {
        let h = row.holding
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: h.asset.symbol).foregroundStyle(h.asset.isGold ? Color.yellow : Color.accentColor)
                Text(h.displayName).font(.headline)
                Spacer()
                Text(row.value.map { Fmt.money($0) } ?? Fmt.money(h.cost)).monospacedDigit()
            }
            HStack {
                Text("\(Fmt.trimmed(Money.double(h.quantity), maxDigits: 3)) \(h.asset.unitLabel) · alış \(Fmt.money(h.unitCost)) · \(Fmt.shortDate(h.date))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if let gain = row.gain {
                    Text(Fmt.signedMoney(gain)).font(.caption.monospacedDigit())
                        .foregroundStyle(gain >= 0 ? ExpenseStyle.income : ExpenseStyle.expense)
                }
            }
            if let nominal = row.nominalReturn {
                HStack(spacing: 6) {
                    Text("Getiri").font(.caption).foregroundStyle(.secondary)
                    ReturnBadge(change: nominal)
                    if let real = row.realReturn, let cpi = row.cpiChange {
                        Text("TÜFE \(Fmt.signedPercent(cpi)) · reel").font(.caption).foregroundStyle(.secondary)
                        ReturnBadge(change: real)
                    }
                }
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

struct HoldingEditView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var holding: SavingsHolding?

    @State private var asset: SavingsAsset = .gramGold
    @State private var name = ""
    @State private var quantityText = ""
    @State private var costText = ""
    @State private var costIsTotal = false
    @State private var date = Date()
    @State private var note = ""
    @State private var loaded = false

    private var quantity: Decimal? { Money.parse(quantityText) }
    private var enteredCost: Decimal? { Money.parse(costText) }
    private var unitCost: Decimal? {
        guard let c = enteredCost, c > 0 else { return nil }
        if costIsTotal {
            guard let q = quantity, q > 0 else { return nil }
            return Money.round(c / q, scale: 4)
        }
        return c
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Varlık", selection: $asset) {
                        ForEach(SavingsAsset.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                    if asset == .other {
                        TextField("Ad (ör. Hisse fonu, Bitcoin)", text: $name)
                    }
                    HStack {
                        TextField("Miktar", text: $quantityText).keyboardType(.decimalPad)
                        Text(asset.unitLabel).foregroundStyle(.secondary)
                    }
                }
                Section {
                    Picker("Girilen fiyat", selection: $costIsTotal) {
                        Text("Birim fiyat").tag(false)
                        Text("Toplam ödenen").tag(true)
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        Text("₺").foregroundStyle(.secondary)
                        TextField(costIsTotal ? "Toplam ödediğin tutar" : "1 \(asset.unitLabel) için ödediğin", text: $costText)
                            .keyboardType(.decimalPad)
                    }
                    if let unitCost, let quantity, quantity > 0 {
                        Text(costIsTotal
                             ? "Birim fiyat: \(Fmt.money(unitCost)) / \(asset.unitLabel)"
                             : "Toplam: \(Fmt.money(Money.round(unitCost * quantity)))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    DatePicker("Alış tarihi", selection: $date, in: ...Date(), displayedComponents: .date)
                } header: {
                    Text("Alış")
                } footer: {
                    Text("Alış tarihi, birikiminin enflasyona göre reel getirisini hesaplamak için kullanılır.")
                }
                Section {
                    TextField("Not (isteğe bağlı)", text: $note, axis: .vertical)
                }
                if let holding {
                    Section {
                        Button("Birikimi sil", role: .destructive) {
                            store.deleteHolding(holding.id)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(holding == nil ? "Yeni birikim" : "Birikimi düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet", action: save).disabled((quantity ?? 0) <= 0 || unitCost == nil)
                }
            }
            .keyboardDoneButton()
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let h = holding {
                    asset = h.asset
                    name = h.name
                    quantityText = Fmt.editable(h.quantity)
                    costText = Fmt.editable(h.unitCost)
                    date = h.date
                    note = h.note
                }
            }
        }
    }

    private func save() {
        guard let quantity, quantity > 0, let unitCost else { return }
        var h = holding ?? SavingsHolding(asset: asset, quantity: quantity, unitCost: unitCost, date: date)
        h.asset = asset
        h.name = asset == .other ? name.trimmingCharacters(in: .whitespaces) : ""
        h.quantity = quantity
        h.unitCost = unitCost
        h.date = date
        h.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        store.save(h)
        dismiss()
        if store.quote(asset) == nil { Task { await store.refreshQuotes() } }
    }
}

/// Bir varlığın güncel fiyatını elle girme / otomatiğe döndürme.
struct ManualPriceView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var asset: SavingsAsset
    @State private var text = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("₺").foregroundStyle(.secondary)
                        TextField("1 \(asset.unitLabel) fiyatı", text: $text).keyboardType(.decimalPad)
                    }
                } footer: {
                    Text("Kuyumcunun veya bankanın verdiği fiyatı girersen otomatik güncelleme bu fiyatı değiştirmez.")
                }
                if store.quote(asset)?.isManual == true {
                    Button("Otomatik fiyata dön") {
                        store.setManualQuote(asset, price: nil)
                        dismiss()
                    }
                }
            }
            .navigationTitle(asset.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        store.setManualQuote(asset, price: Money.parse(text))
                        dismiss()
                    }
                    .disabled((Money.parse(text) ?? 0) <= 0)
                }
            }
            .onAppear { text = store.quote(asset).map { Fmt.editable($0.price) } ?? "" }
        }
        .presentationDetents([.medium])
    }
}
