import SwiftUI

/// Instagram/X için paylaşım görseli.
struct ShareCardView: View {
    var personal: Double?
    var cpi: Double?
    var cpiLabel: String = "TÜFE"
    var isEstimate: Bool
    var month: MonthKey?
    var topItems: [(String, Double)]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("BENİM ENFLASYONUM")
                .font(.system(size: 18, weight: .heavy))
                .tracking(2)
                .foregroundStyle(.white.opacity(0.8))
            Text(Fmt.percent(personal))
                .font(.system(size: 96, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.5)
            HStack {
                Text("\(cpiLabel) \(Fmt.percent(cpi))")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.orange)
                if let month {
                    Text("· \(month.longLabel)")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            if !topItems.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("En çok zamlananlar")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    ForEach(topItems, id: \.0) { item in
                        HStack {
                            Text(item.0).lineLimit(1)
                            Spacer()
                            Text(Fmt.signedPercent(item.1)).monospacedDigit()
                        }
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.white)
                    }
                }
                .padding(16)
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            }
            Spacer(minLength: 0)
            Text(isEstimate ? "Son aylara göre yıllık tahmin · Kendi market fişlerimle hesaplandı"
                            : "Son 12 ay · Kendi market fişlerimle hesaplandı")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.7))
            Text("Kişisel Enflasyon")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
        }
        .padding(32)
        .frame(width: 400, height: 500, alignment: .topLeading)
        .background(
            LinearGradient(colors: [Color(red: 0.20, green: 0.18, blue: 0.55), Color(red: 0.45, green: 0.20, blue: 0.60)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
    }
}

struct ShareCardSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var showProducts = true
    @State private var image: UIImage?

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(radius: 8)
                        .padding(.horizontal)
                }
                Toggle("Ürünleri göster", isOn: $showProducts)
                    .padding(.horizontal)
                if let image {
                    ShareLink(item: Image(uiImage: image),
                              preview: SharePreview("Benim enflasyonum", image: Image(uiImage: image))) {
                        Label("Paylaş", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.horizontal)
                }
                Spacer()
            }
            .padding(.top)
            .navigationTitle("Paylaşım kartı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Kapat") { dismiss() } }
            }
            .onAppear(perform: render)
            .onChange(of: showProducts) { _, _ in render() }
        }
    }

    @MainActor
    private func render() {
        let top = showProducts ? store.topIncreases(months: 3, limit: 3).map { ($0.product.name, $0.change) } : []
        let card = ShareCardView(personal: store.result.annualRate, cpi: store.comparableCPI,
                                 cpiLabel: store.cpiBasis.shortTitle,
                                 isEstimate: store.result.isEstimate, month: store.result.latestMonth, topItems: top)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        image = renderer.uiImage
    }
}
