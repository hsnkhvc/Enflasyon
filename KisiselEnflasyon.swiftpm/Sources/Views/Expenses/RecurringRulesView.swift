import SwiftUI

/// Tekrarlayan işlemler (maaş, kira, abonelik).
struct RecurringRulesView: View {
    @Environment(DataStore.self) private var store
    @State private var editing: RecurringRule?
    @State private var adding = false

    var body: some View {
        List {
            ForEach(store.recurringRules) { rule in
                Button { editing = rule } label: { row(rule) }
                    .buttonStyle(.plain)
            }
            .onDelete { offsets in
                for i in offsets { store.deleteRecurringRule(store.recurringRules[i].id) }
            }
        }
        .navigationTitle("Tekrarlayan işlemler")
        .overlay {
            if store.recurringRules.isEmpty {
                ContentUnavailableView("Tekrarlayan işlem yok", systemImage: "repeat",
                                       description: Text("Maaş, kira veya abonelik ekle; her dönem otomatik kaydedilsin."))
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { adding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Kural ekle")
            }
        }
        .sheet(item: $editing) { RecurringRuleEditView(rule: $0) }
        .sheet(isPresented: $adding) { RecurringRuleEditView(rule: nil) }
    }

    private func row(_ rule: RecurringRule) -> some View {
        HStack {
            CategoryBadge(category: store.category(rule.categoryID), size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.title)
                Text(detail(rule)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(Fmt.signedMoney(rule.kind == .income ? rule.amount : -rule.amount))
                .monospacedDigit()
                .foregroundStyle(ExpenseStyle.amountColor(rule.kind))
        }
        .opacity(rule.isActive ? 1 : 0.5)
        .contentShape(Rectangle())
    }

    private func detail(_ rule: RecurringRule) -> String {
        var text = rule.frequency.title
        if rule.frequency != .weekly { text += ", ayın \(rule.dayOfMonth). günü" }
        if !rule.isActive { text += " · durduruldu" }
        if let end = rule.endDate, Calendar.turkey.dayStart(end) < Calendar.turkey.dayStart(Date()) {
            return text + " · bitti (\(Fmt.shortDate(end)))"
        }
        if let end = rule.endDate { text += " · bitiş \(Fmt.shortDate(end))" }
        let next = RecurringService.occurrences(of: rule, after: Date(), through: Date().addingTimeInterval(400 * 86_400), limit: 1).first
        if rule.isActive, let next { text += " · sonraki \(Fmt.shortDate(next))" }
        return text
    }
}

struct RecurringRuleEditView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var rule: RecurringRule?

    @State private var title = ""
    @State private var kind: TransactionKind = .expense
    @State private var amountText = ""
    @State private var categoryID: UUID?
    @State private var frequency: RecurrenceFrequency = .monthly
    @State private var dayOfMonth = 1
    @State private var startDate = Date()
    @State private var hasEnd = false
    @State private var endDate = Date()
    @State private var method: PaymentMethod = .transfer
    @State private var cardID: UUID?
    @State private var isActive = true
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Picker("Tür", selection: $kind) {
                    ForEach(TransactionKind.allCases.reversed()) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                Section {
                    TextField("Açıklama (ör. Kira, Maaş, Netflix)", text: $title)
                    TextField("Tutar", text: $amountText).keyboardType(.decimalPad)
                }
                Section("Kategori") {
                    CategoryGrid(categories: store.categories(kind), selection: $categoryID)
                }
                Section {
                    Picker("Sıklık", selection: $frequency) {
                        ForEach(RecurrenceFrequency.allCases) { Text($0.title).tag($0) }
                    }
                    if frequency != .weekly {
                        DayPicker(title: "Ayın günü", day: $dayOfMonth)
                    }
                    DatePicker("Başlangıç", selection: $startDate, displayedComponents: .date)
                    Toggle("Bitiş tarihi", isOn: $hasEnd)
                    if hasEnd {
                        DatePicker("Bitiş", selection: $endDate, in: startDate..., displayedComponents: .date)
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Ayda olmayan gün (ör. 31) ayın son gününe kayar. Uygulama her açıldığında eksik kalan işlemler eklenir. Gün ya da başlangıç değişirse eski günlerdeki otomatik kayıtlar yenileriyle değiştirilir.")
                        if rule == nil, let note = RecurringService.backfillNote(for: RecurringRule(
                            title: "", kind: kind, amount: 1, frequency: frequency,
                            dayOfMonth: dayOfMonth, startDate: startDate)) {
                            Text(note).foregroundStyle(.orange)
                        }
                    }
                }
                Section("Ödeme") {
                    Picker("Ödeme yöntemi", selection: $method) {
                        ForEach(PaymentMethod.allCases) { Text($0.title).tag($0) }
                    }
                    if method == .creditCard, !store.cards.isEmpty {
                        Picker("Kart", selection: $cardID) {
                            Text("Seç").tag(UUID?.none)
                            ForEach(store.cards) { Text($0.name).tag(UUID?.some($0.id)) }
                        }
                    }
                }
                if let rule {
                    Section {
                        Toggle("Etkin", isOn: $isActive)
                        Button("Kuralı sil", role: .destructive) {
                            store.deleteRecurringRule(rule.id)
                            dismiss()
                        }
                    } footer: {
                        Text("Kural silinince daha önce eklenen işlemler kalır.")
                    }
                }
            }
            .navigationTitle(rule == nil ? "Yeni tekrarlayan" : "Tekrarlayan işlem")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet", action: save)
                        .disabled((Money.parse(amountText) ?? 0) <= 0 || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .keyboardDoneButton()
            .onAppear(perform: load)
            .onChange(of: startDate) { _, d in
                if rule == nil { dayOfMonth = Calendar.turkey.component(.day, from: d) }
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let rule else {
            dayOfMonth = Calendar.turkey.component(.day, from: startDate)
            return
        }
        title = rule.title
        kind = rule.kind
        amountText = Fmt.editable(rule.amount)
        categoryID = rule.categoryID
        frequency = rule.frequency
        dayOfMonth = rule.dayOfMonth
        startDate = rule.startDate
        hasEnd = rule.endDate != nil
        endDate = rule.endDate ?? Date()
        method = rule.paymentMethod
        cardID = rule.cardID
        isActive = rule.isActive
    }

    private func save() {
        guard let amount = Money.parse(amountText), amount > 0 else { return }
        var r = rule ?? RecurringRule(title: "", kind: kind, amount: amount, frequency: frequency,
                                      dayOfMonth: dayOfMonth, startDate: startDate)
        // Başlangıç, sıklık ya da gün değiştiyse eksik dönemler yeniden hesaplanır (var olan kayıtlar çoğalmaz).
        if r.startDate != startDate || r.frequency != frequency || r.dayOfMonth != dayOfMonth { r.lastGeneratedDate = nil }
        r.title = title.trimmingCharacters(in: .whitespaces)
        r.kind = kind
        r.amount = Money.round(amount)
        r.categoryID = categoryID ?? store.fallbackCategoryID(kind)
        r.frequency = frequency
        r.dayOfMonth = dayOfMonth
        r.startDate = startDate
        r.endDate = hasEnd ? endDate : nil
        r.paymentMethod = method
        r.cardID = method == .creditCard ? cardID : nil
        r.isActive = isActive
        store.save(r)
        dismiss()
    }
}
