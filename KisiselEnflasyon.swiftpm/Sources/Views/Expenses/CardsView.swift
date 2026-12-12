import SwiftUI

/// Kredi kartları: dönem harcaması, limit doluluğu, son ödeme tarihi.
struct CardsView: View {
    @Environment(DataStore.self) private var store
    @Environment(PremiumStore.self) private var premium
    @State private var editing: CreditCard?
    @State private var adding = false
    @State private var showPaywall = false

    /// Ücretsiz sürümde 1 kart.
    static let freeLimit = 1

    var body: some View {
        List {
            ForEach(store.cards) { card in
                Button { editing = card } label: { CardRow(card: card) }
                    .buttonStyle(.plain)
            }
            .onDelete { offsets in
                for i in offsets { store.deleteCard(store.cards[i].id) }
            }
            Section {
                Button {
                    if premium.isPremium || store.cards.count < Self.freeLimit {
                        adding = true
                    } else {
                        showPaywall = true
                    }
                } label: {
                    Label("Kart ekle", systemImage: "plus")
                }
            } footer: {
                Text("Kart numarası istenmez ve saklanmaz; kartlar yalnızca verdiğin adla tutulur."
                     + (premium.isPremium ? "" : " Ücretsiz sürümde 1 kart eklenebilir."))
            }
        }
        .navigationTitle("Kartlar")
        .overlay {
            if store.cards.isEmpty {
                ContentUnavailableView("Kart yok", systemImage: "creditcard",
                                       description: Text("Hesap kesim ve son ödeme günlerini gir; ödeme gününden önce hatırlatalım."))
                    .allowsHitTesting(false)
            }
        }
        .sheet(item: $editing) { card in CardEditView(card: card) }
        .sheet(isPresented: $adding) { CardEditView(card: nil) }
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }
}

struct CardRow: View {
    @Environment(DataStore.self) private var store
    var card: CreditCard

    var body: some View {
        let service = CardPeriodService(card: card)
        let period = service.currentPeriod()
        let spent = service.spending(in: period, transactions: store.transactions)
        let statement = service.upcomingStatement(transactions: store.transactions)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "creditcard.fill").foregroundStyle(Color(hex: card.colorHex))
                Text(card.name).font(.headline)
                Spacer()
                Text(Fmt.money(spent)).monospacedDigit()
            }
            if let limit = card.limit, limit > 0 {
                let ratio = min(max(Money.double(spent / limit), 0), 1)
                ProgressView(value: ratio)
                    .tint(ratio > 0.9 ? .red : Color(hex: card.colorHex))
                Text("Limit \(Fmt.money(limit)) · \(Fmt.percent(ratio, digits: 0)) dolu")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("Bu dönem: \(Fmt.shortDate(period.start)) – \(Fmt.shortDate(service.statementClose(in: MonthKey(period.end.addingTimeInterval(-1)))))")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("Son ödeme \(Fmt.date(statement.due))\(service.isWeekend(statement.due) ? " (hafta sonu)" : "") · ekstre \(Fmt.money(statement.amount))")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct CardEditView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var card: CreditCard?
    var onSave: ((CreditCard) -> Void)?

    @State private var name = ""
    @State private var statementDay = 15
    @State private var dueDay = 25
    @State private var limitText = ""
    @State private var colorHex = "#007AFF"
    @State private var remindDaysBefore = 3
    @State private var loaded = false

    init(card: CreditCard?, onSave: ((CreditCard) -> Void)? = nil) {
        self.card = card
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Kart adı (ör. Bonus, World)", text: $name)
                    ColorRow(selection: $colorHex)
                }
                Section {
                    DayPicker(title: "Hesap kesim günü", day: $statementDay)
                    DayPicker(title: "Son ödeme günü", day: $dueDay)
                } footer: {
                    Text("Ayda olmayan günlerde (ör. 31 Şubat) ayın son günü kullanılır.")
                }
                Section("Limit (isteğe bağlı)") {
                    TextField("₺0", text: $limitText).keyboardType(.decimalPad)
                }
                Section {
                    Stepper("Son ödemeden \(remindDaysBefore) gün önce", value: $remindDaysBefore, in: 0...10)
                } header: {
                    Text("Hatırlatma")
                } footer: {
                    Text("Bildirim saat 10:00'da gelir. Ayarlar > Bildirimler'den kart hatırlatmalarını aç.")
                }
                if let card {
                    Section {
                        Button("Kartı sil", role: .destructive) {
                            store.deleteCard(card.id)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(card == nil ? "Yeni kart" : "Kartı düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet", action: save)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .keyboardDoneButton()
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let card {
                    name = card.name
                    statementDay = card.statementDay
                    dueDay = card.dueDay
                    limitText = card.limit.map(Fmt.editable) ?? ""
                    colorHex = card.colorHex
                    remindDaysBefore = card.remindDaysBefore
                }
            }
        }
    }

    private func save() {
        var c = card ?? CreditCard(name: "", statementDay: statementDay, dueDay: dueDay)
        c.name = name.trimmingCharacters(in: .whitespaces)
        c.statementDay = statementDay
        c.dueDay = dueDay
        c.limit = Money.parse(limitText).flatMap { $0 > 0 ? Money.round($0) : nil }
        c.colorHex = colorHex
        c.remindDaysBefore = remindDaysBefore
        store.save(c)
        onSave?(c)
        dismiss()
    }
}

struct ColorRow: View {
    @Binding var selection: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(ExpenseStyle.palette, id: \.self) { hex in
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 30, height: 30)
                        .overlay {
                            if hex == selection {
                                Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white)
                            }
                        }
                        .onTapGesture { selection = hex }
                        .accessibilityAddTraits(hex == selection ? [.isButton, .isSelected] : .isButton)
                }
            }
            .padding(.vertical, 4)
        }
    }
}
