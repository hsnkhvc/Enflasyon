import SwiftUI

/// İşlem ekleme/düzenleme. En sık senaryo: tutar + kategori + Kaydet (3 dokunuş).
struct AddTransactionView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// Düzenlenen işlem; nil ise yeni işlem.
    var editing: MoneyTransaction?

    @State private var kind: TransactionKind = .expense
    @State private var amountText = ""
    @State private var categoryID: UUID?
    @State private var date = Date()
    @State private var note = ""
    @State private var method: PaymentMethod = .cash
    @State private var cardID: UUID?
    @State private var isInstallment = false
    @State private var installmentCount = 3
    @State private var isRecurring = false
    @State private var frequency: RecurrenceFrequency = .monthly
    @State private var loaded = false
    @State private var showCardEditor = false
    @State private var scanFlow: ScanFlowView.Mode?
    @State private var confirmDelete = false
    @FocusState private var amountFocused: Bool

    private var plan: InstallmentPlan? { store.plan(editing?.installmentPlanID) }
    private var isEditingPlan: Bool { plan != nil }
    private var amount: Decimal? { Money.parse(amountText).map { Money.round($0) } }
    private var canSave: Bool { (amount ?? 0) > 0 }

    var body: some View {
        NavigationStack {
            Form {
                if !isEditingPlan {
                    Picker("Tür", selection: $kind) {
                        ForEach(TransactionKind.allCases.reversed()) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    HStack(alignment: .firstTextBaseline) {
                        Text("₺").font(.system(size: 34, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
                        TextField("0", text: $amountText)
                            .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                            .keyboardType(.decimalPad)
                            .focused($amountFocused)
                            .foregroundStyle(kind == .income ? ExpenseStyle.income : .primary)
                    }
                    if isInstallment, let amount, amount > 0 {
                        let parts = InstallmentService.split(amount, count: installmentCount)
                        Text("\(installmentCount) × \(Fmt.money(parts.last ?? 0))"
                             + (parts.first != parts.last ? " (ilk taksit \(Fmt.money(parts.first ?? 0)))" : ""))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    TextField(kind == .income ? "Açıklama (ör. Aralık maaşı)" : "Açıklama (ör. Migros haftalık alışveriş)",
                              text: $note, axis: .vertical)
                        .lineLimit(1...5)
                } header: {
                    Text(isEditingPlan ? "Toplam tutar" : "Tutar")
                } footer: {
                    Text("Açıklama isteğe bağlı; İşlemler sekmesinde aranabilir.")
                }

                Section("Kategori") {
                    CategoryGrid(categories: store.categories(kind), selection: $categoryID)
                }

                Section {
                    DatePicker(isEditingPlan ? "Alışveriş tarihi" : "Tarih", selection: $date, displayedComponents: .date)
                        .disabled(isEditingPlan)
                }

                if editing?.receiptID == nil && !isEditingPlan {
                    Section("Ödeme") {
                        Picker("Ödeme yöntemi", selection: $method) {
                            ForEach(PaymentMethod.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                        }
                        if method == .creditCard {
                            if store.cards.isEmpty {
                                Button("Kredi kartı ekle") { showCardEditor = true }
                            } else {
                                Picker("Kart", selection: $cardID) {
                                    Text("Seç").tag(UUID?.none)
                                    ForEach(store.cards) { Text($0.name).tag(UUID?.some($0.id)) }
                                }
                            }
                        }
                    }
                }

                if editing == nil && kind == .expense && !isRecurring {
                    Section {
                        Toggle("Taksitli", isOn: $isInstallment.animation())
                        if isInstallment {
                            Stepper("\(installmentCount) taksit", value: $installmentCount, in: InstallmentService.allowedCounts)
                            if method == .creditCard, let card = store.card(cardID) {
                                let first = InstallmentService.firstDate(purchaseDate: date, card: card)
                                Text("İlk taksit \(Fmt.date(first)) ekstresine yazılır.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                if isEditingPlan, let plan {
                    Section {
                        Stepper("\(installmentCount) taksit", value: $installmentCount, in: InstallmentService.allowedCounts)
                    } header: {
                        Text("Taksit planı")
                    } footer: {
                        Text("\(plan.title): değişiklikler yalnızca tarihi gelmemiş taksitlere uygulanır. Ödenmiş taksitler aynen kalır.")
                    }
                }

                if editing == nil && !isInstallment {
                    Section {
                        Toggle("Tekrarlayan", isOn: $isRecurring.animation())
                        if isRecurring {
                            Picker("Sıklık", selection: $frequency) {
                                ForEach(RecurrenceFrequency.allCases) { Text($0.title).tag($0) }
                            }
                            Text(recurrenceHint).font(.footnote).foregroundStyle(.secondary)
                            if let note = RecurringService.backfillNote(for: RecurringRule(
                                title: "", kind: kind, amount: 1, frequency: frequency,
                                dayOfMonth: Calendar.turkey.component(.day, from: date), startDate: date)) {
                                Text(note).font(.footnote).foregroundStyle(.orange)
                            }
                        }
                    }
                }

                if editing != nil {
                    Section {
                        Button(deleteTitle, role: .destructive) { confirmDelete = true }
                    } footer: {
                        if editing?.receiptID != nil {
                            Text("Bu gider bir market fişinden oluşturuldu. Silersen fiş de silinir.")
                        }
                    }
                }
            }
            .navigationTitle(editing == nil ? "Yeni işlem" : "İşlemi düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet", action: save).disabled(!canSave)
                }
                if editing == nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { scanFlow = .scan } label: { Image(systemName: "doc.viewfinder") }
                            .accessibilityLabel("Market fişi tara")
                    }
                }
            }
            .keyboardDoneButton()
            .onAppear(perform: load)
            .onChange(of: kind) { _, newKind in
                if let c = store.category(categoryID), c.kind != newKind { categoryID = nil }
                if newKind == .income { isInstallment = false }
            }
            .sheet(isPresented: $showCardEditor) {
                CardEditView(card: nil) { card in
                    cardID = card.id
                }
            }
            .sheet(item: $scanFlow, onDismiss: { dismiss() }) { mode in ScanFlowView(mode: mode) }
            .confirmationDialog(deleteQuestion, isPresented: $confirmDelete, titleVisibility: .visible) {
                if let editing, let planID = editing.installmentPlanID {
                    Button("Yalnızca bu taksit", role: .destructive) {
                        store.deleteTransaction(editing.id)
                        dismiss()
                    }
                    Button("Tüm planı sil", role: .destructive) {
                        store.deleteInstallmentPlan(planID)
                        dismiss()
                    }
                } else if let editing {
                    Button("Sil", role: .destructive) {
                        store.deleteTransaction(editing.id)
                        dismiss()
                    }
                }
            }
        }
    }

    private var deleteTitle: String {
        if editing?.installmentPlanID != nil { return "Taksiti veya planı sil" }
        if editing?.receiptID != nil { return "Gideri ve fişi sil" }
        return "İşlemi sil"
    }

    private var deleteQuestion: String {
        editing?.installmentPlanID != nil ? "Bu bir taksit. Ne silinsin?" : "Bu işlem silinsin mi?"
    }

    private var recurrenceHint: String {
        let c = Calendar.turkey.dateComponents([.day, .weekday], from: date)
        switch frequency {
        case .weekly:
            let names = ["Pazar", "Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi"]
            return "Her \(names[(c.weekday ?? 1) - 1]) eklenir."
        case .monthly:
            return "Her ayın \(c.day ?? 1). günü eklenir. Ayda o gün yoksa ayın son günü kullanılır."
        case .yearly:
            return "Her yıl \(Fmt.date(date).split(separator: " ").dropLast().joined(separator: " ")) tarihinde eklenir."
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let t = editing else {
            amountFocused = true
            return
        }
        kind = t.kind
        categoryID = t.categoryID
        date = t.date
        note = t.note
        method = t.paymentMethod
        cardID = t.cardID
        amountText = Fmt.editable(t.amount)
        if let plan {
            amountText = Fmt.editable(plan.totalAmount)
            installmentCount = plan.count
            note = plan.title
            date = plan.purchaseDate
        }
    }

    private func save() {
        guard let amount, amount > 0 else { return }
        let category = categoryID ?? store.fallbackCategoryID(kind)
        let card = method == .creditCard ? cardID : nil
        let title = note.trimmingCharacters(in: .whitespacesAndNewlines)

        if let plan {
            store.updateInstallmentPlan(plan.id, title: title.isEmpty ? plan.title : title, total: amount,
                                        count: installmentCount, categoryID: category)
        } else if var t = editing {
            t.kind = kind
            t.amount = amount
            t.categoryID = category
            t.date = date
            t.note = title
            if t.receiptID == nil {
                t.paymentMethod = method
                t.cardID = card
            }
            store.save(t)
        } else if isInstallment {
            store.addInstallmentPlan(title: title.isEmpty ? (store.category(category)?.name ?? "Taksitli alışveriş") : title,
                                     total: amount, count: installmentCount, purchaseDate: date,
                                     categoryID: category, cardID: card, paymentMethod: method)
        } else if isRecurring {
            let day = Calendar.turkey.component(.day, from: date)
            store.save(RecurringRule(title: title.isEmpty ? (store.category(category)?.name ?? "Tekrarlayan") : title,
                                     kind: kind, amount: amount, frequency: frequency, dayOfMonth: day, startDate: date,
                                     categoryID: category, paymentMethod: method, cardID: card))
        } else {
            store.save(MoneyTransaction(kind: kind, amount: amount, date: date, note: title, paymentMethod: method,
                                        categoryID: category, cardID: card))
        }
        dismiss()
    }
}

/// İkonlu kategori ızgarası.
struct CategoryGrid: View {
    var categories: [ExpenseCategory]
    @Binding var selection: UUID?

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 8)], spacing: 12) {
            ForEach(categories) { c in
                Button {
                    selection = selection == c.id ? nil : c.id
                } label: {
                    VStack(spacing: 6) {
                        CategoryBadge(category: c, size: 44)
                            .overlay {
                                Circle().strokeBorder(Color(hex: c.colorHex), lineWidth: selection == c.id ? 3 : 0)
                            }
                        Text(c.name)
                            .font(.caption2)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(selection == c.id ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == c.id ? .isSelected : [])
            }
        }
        .padding(.vertical, 6)
    }
}
