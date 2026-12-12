import PhotosUI
import SwiftUI

/// Fiş tara → metni oku → ürünleri onayla akışı.
struct ScanFlowView: View {
    enum Mode: String, Identifiable {
        case scan, manual
        var id: String { rawValue }
    }

    let mode: Mode

    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ReceiptDraft?
    @State private var showCamera = false
    @State private var photoItem: PhotosPickerItem?
    @State private var isProcessing = false
    @State private var errorMessage: String?
    @State private var didAutoOpen = false

    var body: some View {
        NavigationStack {
            Group {
                if let binding = Binding($draft) {
                    ReceiptReviewView(draft: binding) { final in
                        store.commit(final)
                        dismiss()
                    }
                } else if isProcessing {
                    VStack(spacing: 16) {
                        ProgressView()
                        Text("Fiş okunuyor…")
                        Text("Metin telefonunda okunur, hiçbir yere gönderilmez.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                } else {
                    chooser
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") { dismiss() }
                }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            DocumentScannerView { images in
                showCamera = false
                process(images)
            } onCancel: {
                showCamera = false
            }
            .ignoresSafeArea()
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    process([image])
                } else {
                    errorMessage = "Fotoğraf açılamadı."
                }
                photoItem = nil
            }
        }
        .onAppear {
            guard !didAutoOpen else { return }
            didAutoOpen = true
            if mode == .manual {
                draft = .manual(market: store.markets.first(where: { $0 == "Pazar" }) ?? "Pazar")
            } else if DocumentScannerView.isSupported {
                showCamera = true
            }
        }
        .interactiveDismissDisabled(draft != nil)
    }

    private var chooser: some View {
        List {
            Section {
                if DocumentScannerView.isSupported {
                    Button { showCamera = true } label: {
                        Label("Kamerayla tara", systemImage: "doc.viewfinder")
                    }
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Fotoğraflardan seç", systemImage: "photo")
                }
                Button { draft = .manual() } label: {
                    Label("Elle ekle", systemImage: "square.and.pencil")
                }
            } footer: {
                Text("İpucu: Fişi düz bir zemine koy, iyi ışık alsın. Uzun fişleri birkaç sayfa halinde tarayabilirsin.")
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(.red) }
            }
        }
        .navigationTitle("Fiş ekle")
    }

    private func process(_ images: [UIImage]) {
        guard !images.isEmpty else { return }
        isProcessing = true
        errorMessage = nil
        Task {
            do {
                let lines = try await TextRecognizer.lines(in: images)
                let parsed = ReceiptParser.parse(lines: lines)
                var d = ReceiptDraft.make(from: parsed, ocrLines: lines, products: store.products,
                                          aliases: store.ledger.aliases)
                d.imageData = images.first?.receiptJPEG()
                if d.lines.isEmpty { d.lines = [.empty()] }
                draft = d
            } catch {
                errorMessage = "Metin okunamadı: \(error.localizedDescription)"
            }
            isProcessing = false
        }
    }
}

struct ReceiptReviewView: View {
    @Binding var draft: ReceiptDraft
    var onSave: (ReceiptDraft) -> Void

    @Environment(DataStore.self) private var store
    @State private var editing: LineDraft?

    var body: some View {
        Form {
            Section("Fiş") {
                HStack {
                    TextField("Market", text: $draft.market)
                    Menu {
                        ForEach(store.markets, id: \.self) { m in
                            Button(m) { draft.market = m }
                        }
                    } label: {
                        Image(systemName: "chevron.up.chevron.down")
                    }
                }
                DatePicker("Tarih", selection: $draft.date, in: ...Date(), displayedComponents: .date)
                LabeledContent("Ürün toplamı", value: Fmt.tl(draft.includedTotal))
                if let total = draft.total, !draft.isManual {
                    LabeledContent("Fişteki toplam", value: Fmt.tl(total))
                }
                if let diff = draft.totalMismatch, !draft.isManual {
                    Label("Toplamlar \(Fmt.tl(abs(diff))) farklı. Eksik veya hatalı okunan satır olabilir.",
                          systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            Section {
                ForEach(draft.lines) { line in
                    Button { editing = line } label: { LineRow(line: line) }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button(role: .destructive) {
                                draft.lines.removeAll { $0.id == line.id }
                            } label: { Label("Sil", systemImage: "trash") }
                        }
                }
                Button {
                    let line = LineDraft.empty()
                    draft.lines.append(line)
                    editing = line
                } label: {
                    Label("Ürün ekle", systemImage: "plus")
                }
            } header: {
                Text("Ürünler (\(draft.lines.filter(\.include).count))")
            } footer: {
                Text("Düzeltmek için satıra dokun. Eşleştirdiğin ürünler hatırlanır; bir dahaki fişte otomatik tanınır.")
            }

            if !draft.ocrLines.isEmpty {
                Section {
                    DisclosureGroup("Okunan metin") {
                        Text(draft.ocrLines.joined(separator: "\n"))
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .navigationTitle(draft.isManual ? "Elle ekle" : "Ürünleri onayla")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Kaydet") { onSave(draft) }
                    .disabled(!draft.canSave)
            }
        }
        .sheet(item: $editing) { line in
            LineEditView(line: line, market: draft.market) { updated in
                if let i = draft.lines.firstIndex(where: { $0.id == updated.id }) {
                    draft.lines[i] = updated
                }
            } onDelete: {
                draft.lines.removeAll { $0.id == line.id }
            }
        }
        .onAppear {
            if draft.isManual, let first = draft.lines.first, first.totalPrice == 0, first.name.isEmpty, editing == nil {
                editing = first
            }
        }
    }
}

struct LineRow: View {
    var line: LineDraft

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(line.displayName.isEmpty ? "Yeni ürün" : line.displayName)
                    .font(.body.weight(.medium))
                    .lineLimit(2)
                HStack(spacing: 6) {
                    badge
                    Text(Fmt.quantity(line.quantity, weighed: line.isWeighed, unit: line.unit))
                    if !line.isWeighed {
                        Text("× \(Fmt.size(line.packageSize, unit: line.unit))")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if !line.rawText.isEmpty, line.rawText != line.displayName {
                    Text(line.rawText).font(.caption2.monospaced()).foregroundStyle(.tertiary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(Fmt.tl(line.totalPrice)).monospacedDigit()
                Text(Fmt.unitPrice(line.unitPrice, unit: line.unit))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder private var badge: some View {
        switch line.matchKind {
        case .remembered:
            Label("Tanındı", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .suggested:
            Label("Öneri", systemImage: "questionmark.circle.fill").foregroundStyle(.orange)
        case .new:
            Label("Yeni", systemImage: "plus.circle.fill").foregroundStyle(.blue)
        }
    }
}

struct LineEditView: View {
    @State var line: LineDraft
    var market: String
    var onSave: (LineDraft) -> Void
    var onDelete: () -> Void

    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        NavigationStack {
            Form {
                if !line.rawText.isEmpty {
                    Section("Fişteki metin") {
                        Text(line.rawText).font(.body.monospaced())
                    }
                }

                Section("Ürün") {
                    Picker("Eşleşen ürün", selection: productBinding) {
                        Text("Yeni ürün olarak ekle").tag(UUID?.none)
                        ForEach(store.products.sorted { $0.name < $1.name }) { p in
                            Text(p.name).tag(UUID?.some(p.id))
                        }
                    }
                    .pickerStyle(.navigationLink)

                    if line.productID == nil {
                        TextField("Ürün adı", text: $line.name)
                        Picker("Kategori", selection: $line.category) {
                            ForEach(ProductCategory.allCases) { c in
                                Label(c.title, systemImage: c.symbol).tag(c)
                            }
                        }
                        Toggle("Tartılarak satılır (kg)", isOn: weighedBinding)
                        if !line.isWeighed {
                            Picker("Birim", selection: $line.unit) {
                                ForEach(UnitKind.allCases) { u in Text(u.label).tag(u) }
                            }
                            .pickerStyle(.segmented)
                        }
                    } else if let p = store.product(line.productID) {
                        LabeledContent("Kategori", value: p.category.title)
                    }
                }

                Section {
                    if line.isWeighed {
                        DecimalField(title: "Miktar", value: $line.quantity, suffix: line.unit.label)
                    } else {
                        DecimalField(title: "Adet", value: $line.quantity, suffix: "adet")
                        DecimalField(title: "Paket büyüklüğü", value: packageSizeBinding, suffix: smallUnitLabel)
                    }
                    DecimalField(title: "Tutar", value: $line.totalPrice, suffix: "TL")
                    LabeledContent("Birim fiyat", value: Fmt.unitPrice(line.unitPrice, unit: line.unit))
                } header: {
                    Text("Alım")
                } footer: {
                    Text("Paket büyüklüğü birim fiyat için gereklidir: paket küçülüp fiyat aynı kalırsa bu da bir zamdır.")
                }

                Section {
                    Toggle("Hesaplamaya dahil et", isOn: $line.include)
                    Button("Satırı sil", role: .destructive) {
                        onDelete()
                        dismiss()
                    }
                }
            }
            .navigationTitle("Ürün")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tamam") {
                        if line.productID == nil { line.matchKind = .new }
                        onSave(line)
                        dismiss()
                    }
                    .disabled(line.displayName.isEmpty)
                }
            }
        }
    }

    private var productBinding: Binding<UUID?> {
        Binding {
            line.productID
        } set: { id in
            line.link(to: store.product(id))
        }
    }

    private var weighedBinding: Binding<Bool> {
        Binding {
            line.isWeighed
        } set: { weighed in
            line.isWeighed = weighed
            if weighed {
                line.unit = .kg
                line.packageSize = 1
            }
        }
    }

    /// Paket büyüklüğü kg/L yerine g/ml olarak girilir.
    private var packageSizeBinding: Binding<Double> {
        Binding {
            line.unit == .adet ? line.packageSize : line.packageSize * 1000
        } set: { v in
            line.packageSize = line.unit == .adet ? v : v / 1000
        }
    }

    private var smallUnitLabel: String {
        switch line.unit {
        case .kg: return "g"
        case .litre: return "ml"
        case .adet: return "adet"
        }
    }
}
