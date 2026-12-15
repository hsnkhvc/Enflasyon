import SwiftUI

/// Ticaret Bakanlığı'nın Market Fiyatı sitesinde arama başlatır.
/// Uygulama siteden veri çekmez; arama yalnızca kullanıcı dokununca Safari'de açılır.
struct MarketFiyatiView: View {
    @Environment(DataStore.self) private var store
    @State private var query = ""

    private var recent: [TrackedProduct] {
        Array(store.products.sorted { $0.name < $1.name }.prefix(30))
    }

    var body: some View {
        List {
            Section {
                TextField("Ürün adı (örn. süt, domates)", text: $query)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                Link(destination: MarketFiyati.searchURL(for: query)) {
                    Label(query.trimmingCharacters(in: .whitespaces).isEmpty
                          ? "Market Fiyatı'nı aç" : "Market Fiyatı'nda ara",
                          systemImage: "safari")
                }
            } footer: {
                Text("Zincir marketlerin güncel raf fiyatlarını T.C. Ticaret Bakanlığı'nın Market Fiyatı sitesinde görürsün. Uygulama siteden veri almaz; arama Safari'de açılır.")
            }

            if !recent.isEmpty {
                Section("Aldığın ürünler") {
                    ForEach(recent) { product in
                        Link(destination: MarketFiyati.searchURL(for: product.name)) {
                            HStack {
                                Text(product.name).foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "arrow.up.right.square").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Market Fiyatı")
    }
}
