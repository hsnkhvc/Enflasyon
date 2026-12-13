import SwiftUI
import VisionKit

/// Kamerayla barkod okur (VisionKit). İlk geçerli barkodda bir kez haber verir.
struct BarcodeCameraView: UIViewControllerRepresentable {
    var onCode: (String) -> Void

    static var isAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .itf14])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {
        context.coordinator.onCode = onCode
        if !vc.isScanning { try? vc.startScanning() }
    }

    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) {
        vc.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onCode: (String) -> Void
        private var delivered = false

        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            handle(addedItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            handle([item])
        }

        private func handle(_ items: [RecognizedItem]) {
            guard !delivered else { return }
            for item in items {
                if case .barcode(let b) = item, let raw = b.payloadStringValue, let code = Barcode.normalize(raw) {
                    delivered = true
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    onCode(code)
                    return
                }
            }
        }
    }
}

/// Kamera ya da elle yazılan numarayla barkod alır.
struct BarcodeInputView: View {
    var onCode: (String) -> Void
    @State private var manual = ""
    @State private var invalid = false

    var body: some View {
        VStack(spacing: 16) {
            if BarcodeCameraView.isAvailable {
                BarcodeCameraView(onCode: onCode)
                    .frame(maxWidth: .infinity)
                    .frame(height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                Text("Barkodu çerçeveye tut.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ContentUnavailableView("Kamerayla okutma kullanılamıyor", systemImage: "barcode.viewfinder",
                                       description: Text("Barkodun altındaki numarayı yazabilirsin."))
                    .frame(height: 220)
            }
            HStack {
                TextField("Barkod numarası", text: $manual)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: manual) { invalid = false }
                Button("Tamam") {
                    if let code = Barcode.normalize(manual) { onCode(code) } else { invalid = true }
                }
                .buttonStyle(.borderedProminent)
                .disabled(manual.isEmpty)
            }
            if invalid {
                Text("Bu numara geçerli bir barkod değil. 8 ya da 13 haneyi eksiksiz yaz.")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            Spacer(minLength: 0)
        }
        .padding()
    }
}

/// Barkod okutma akışı: okut → ürünü bul (yoksa listeden bağla) → amaca göre göster ya da seç.
struct BarcodeFlowView: View {
    enum Purpose {
        /// Ürünün fiyat geçmişini göster.
        case lookup
        /// Ürünü seçip geri ver (ör. alışveriş listesine ekle).
        case pick((TrackedProduct) -> Void)
        /// Yalnızca barkod numarasını geri ver.
        case capture((String) -> Void)
    }

    let purpose: Purpose
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var code: String?
    @State private var shownProductID: UUID?

    var body: some View {
        NavigationStack {
            Group {
                if let id = shownProductID {
                    ProductDetailView(productID: id)
                } else if let code {
                    BarcodeLinkPicker(code: code) { product in found(product) }
                } else {
                    BarcodeInputView { scanned in received(scanned) }
                        .navigationTitle("Barkod okut")
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(shownProductID == nil ? "Vazgeç" : "Kapat") { dismiss() }
                }
            }
        }
    }

    private func received(_ scanned: String) {
        if case .capture(let done) = purpose {
            done(scanned)
            dismiss()
            return
        }
        if let product = store.product(barcode: scanned) {
            found(product)
        } else {
            code = scanned
        }
    }

    private func found(_ product: TrackedProduct) {
        switch purpose {
        case .lookup:
            shownProductID = product.id
        case .pick(let done):
            done(product)
            dismiss()
        case .capture:
            break
        }
    }
}

/// Tanınmayan barkodu fişlerdeki bir ürüne bağlar.
struct BarcodeLinkPicker: View {
    let code: String
    var onLinked: (TrackedProduct) -> Void
    @Environment(DataStore.self) private var store
    @State private var search = ""

    private var candidates: [TrackedProduct] {
        let list = store.products.filter { $0.barcode == nil }
        guard !search.isEmpty else {
            return list.sorted { (store.statsByProduct[$0.id]?.lastDate ?? .distantPast) > (store.statsByProduct[$1.id]?.lastDate ?? .distantPast) }
        }
        let q = TextNormalizer.fold(search)
        return list.filter { TextNormalizer.fold($0.name).contains(q) }
    }

    var body: some View {
        List {
            Section {
                ForEach(candidates) { p in
                    Button {
                        if store.assignBarcode(code, to: p.id), let linked = store.product(p.id) { onLinked(linked) }
                    } label: {
                        ProductRow(product: p, stats: store.statsByProduct[p.id])
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Barkod \(code)")
            } footer: {
                Text("Bu barkod henüz bir ürüne bağlı değil. Fişlerindeki ürünlerden birini seçersen bir dahaki okutmada doğrudan tanınır. Listede yoksa ürünü bir fişte satın aldıktan sonra bağlayabilirsin.")
            }
        }
        .searchable(text: $search, prompt: "Ürün ara")
        .overlay {
            if store.products.isEmpty {
                ContentUnavailableView("Henüz ürün yok", systemImage: "cart",
                                       description: Text("Fiş ekledikçe ürünlerin oluşur; barkodları onlara bağlayabilirsin."))
            }
        }
        .navigationTitle("Ürünü seç")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Market Fiyatı sitesinde arama düğmesi. Uygulama siteden veri almaz, yalnızca Safari'de açar.
struct MarketFiyatiLink: View {
    let productName: String

    var body: some View {
        Link(destination: MarketFiyati.searchURL(for: productName)) {
            Label("Market Fiyatı'nda karşılaştır", systemImage: "safari")
        }
    }
}
