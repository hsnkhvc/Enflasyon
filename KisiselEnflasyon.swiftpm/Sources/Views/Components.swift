import SwiftUI

enum Theme {
    static let personal = Color.indigo
    static let cpi = Color.orange
    static let up = Color.red
    static let down = Color.green

    static func changeColor(_ change: Double?) -> Color {
        guard let change else { return .secondary }
        if change > 0.005 { return up }
        if change < -0.005 { return down }
        return .secondary
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct ChangeBadge: View {
    var change: Double?

    var body: some View {
        Text(Fmt.signedPercent(change))
            .font(.caption.weight(.semibold).monospacedDigit())
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(Theme.changeColor(change))
            .background(Theme.changeColor(change).opacity(0.12), in: Capsule())
    }
}

/// Getiri rozeti: kazanç yeşil, kayıp kırmızı (fiyat artışı rozetinin tersi).
struct ReturnBadge: View {
    var change: Double?

    private var color: Color {
        guard let change else { return .secondary }
        if change > 0.0005 { return ExpenseStyle.income }
        if change < -0.0005 { return ExpenseStyle.expense }
        return .secondary
    }

    var body: some View {
        Text(Fmt.signedPercent(change))
            .font(.caption.weight(.semibold).monospacedDigit())
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(color)
            .background(color.opacity(0.12), in: Capsule())
    }
}

struct PremiumLock: View {
    var title: String
    var message: String
    @State private var showPaywall = false

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.fill")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Premium'a geç") { showPaywall = true }
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }
}

/// Sayı alanı: Türkçe ondalık virgülle.
struct DecimalField: View {
    var title: String
    @Binding var value: Double
    var suffix: String?

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField(title, value: $value, format: .number.precision(.fractionLength(0...3)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 140)
            if let suffix {
                Text(suffix).foregroundStyle(.secondary)
            }
        }
    }
}

extension View {
    /// Klavyeyi kapatmak için araç çubuğu düğmesi.
    func keyboardDoneButton() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Bitti") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
    }
}

/// Gezinme hedefleri (aynı NavigationStack'te UUID çakışmasın diye ayrı tipler).
struct ProductRoute: Hashable { let id: UUID }
struct ReceiptRoute: Hashable { let id: UUID }
