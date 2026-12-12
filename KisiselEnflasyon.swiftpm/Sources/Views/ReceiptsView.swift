import SwiftUI

struct ReceiptsView: View {
    @Environment(DataStore.self) private var store
    @State private var flow: ScanFlowView.Mode?

    private var grouped: [(MonthKey, [Receipt])] {
        Dictionary(grouping: store.receipts) { MonthKey($0.date) }
            .sorted { $0.key > $1.key }
            .map { ($0.key, $0.value.sorted { $0.date > $1.date }) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(grouped, id: \.0) { month, receipts in
                    Section {
                        ForEach(receipts) { r in
                            NavigationLink(value: ReceiptRoute(id: r.id)) { ReceiptRow(receipt: r) }
                        }
                        .onDelete { offsets in
                            for i in offsets { store.deleteReceipt(receipts[i]) }
                        }
                    } header: {
                        HStack {
                            Text(month.longLabel)
                            Spacer()
                            Text(Fmt.tl(receipts.reduce(0) { $0 + $1.linesTotal }))
                        }
                    }
                }
            }
            .overlay {
                if store.receipts.isEmpty {
                    ContentUnavailableView("Henüz fiş yok", systemImage: "doc.text",
                                           description: Text("İlk fişini tarayarak başla."))
                }
            }
            .navigationTitle("Fişler")
            .navigationDestination(for: ReceiptRoute.self) { r in ReceiptDetailView(receiptID: r.id) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { flow = .scan } label: { Label("Fiş tara", systemImage: "doc.viewfinder") }
                        Button { flow = .manual } label: { Label("Elle ekle", systemImage: "square.and.pencil") }
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(item: $flow) { mode in ScanFlowView(mode: mode) }
        }
    }
}

struct ReceiptRow: View {
    var receipt: Receipt

    var body: some View {
        HStack {
            Image(systemName: receipt.isManual ? "square.and.pencil" : "doc.text")
                .foregroundStyle(.secondary)
                .frame(width: 24)
            VStack(alignment: .leading) {
                Text(receipt.market.isEmpty ? "Market" : receipt.market).font(.body.weight(.medium))
                Text("\(Fmt.date(receipt.date)) · \(receipt.lines.count) ürün")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(Fmt.tl(receipt.linesTotal)).monospacedDigit()
        }
    }
}

struct ReceiptDetailView: View {
    let receiptID: UUID
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var showImage = false

    var body: some View {
        if let receipt = store.receipts.first(where: { $0.id == receiptID }) {
            List {
                Section {
                    LabeledContent("Market", value: receipt.market)
                    LabeledContent("Tarih", value: Fmt.date(receipt.date))
                    LabeledContent("Toplam", value: Fmt.tl(receipt.linesTotal))
                    if let url = store.imageURL(for: receipt), FileManager.default.fileExists(atPath: url.path) {
                        Button("Fiş fotoğrafını göster") { showImage = true }
                            .sheet(isPresented: $showImage) { ReceiptImageView(url: url) }
                    }
                }
                Section("Ürünler") {
                    ForEach(receipt.lines) { line in
                        let product = store.product(line.productID)
                        NavigationLink(value: ProductRoute(id: line.productID ?? UUID())) {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(product?.name ?? line.rawText)
                                    Text("\(Fmt.quantity(line.quantity, weighed: product?.isWeighed ?? false, unit: line.unit)) · \(Fmt.unitPrice(line.unitPrice, unit: line.unit))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(Fmt.tl(line.totalPrice)).monospacedDigit()
                            }
                        }
                        .disabled(product == nil)
                    }
                }
                Section {
                    Button("Fişi sil", role: .destructive) { confirmDelete = true }
                }
            }
            .navigationTitle(receipt.market)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: ProductRoute.self) { r in ProductDetailView(productID: r.id) }
            .confirmationDialog("Bu fiş silinsin mi?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Sil", role: .destructive) {
                    store.deleteReceipt(receipt)
                    dismiss()
                }
            }
        } else {
            ContentUnavailableView("Fiş bulunamadı", systemImage: "doc.text")
        }
    }
}

struct ReceiptImageView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView([.vertical, .horizontal]) {
                if let image = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: 700)
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Kapat") { dismiss() } }
            }
        }
    }
}
