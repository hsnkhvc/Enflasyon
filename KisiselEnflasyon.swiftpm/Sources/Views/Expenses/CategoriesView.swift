import SwiftUI

/// Kategoriler: ekle (Premium), düzenle, sırala, gizle.
struct CategoriesView: View {
    @Environment(DataStore.self) private var store
    @Environment(PremiumStore.self) private var premium
    @State private var kind: TransactionKind = .expense
    @State private var editing: ExpenseCategory?
    @State private var adding = false
    @State private var showPaywall = false

    var body: some View {
        let list = store.categories(kind, includeHidden: true)
        List {
            Picker("Tür", selection: $kind) {
                ForEach(TransactionKind.allCases.reversed()) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            Section {
                ForEach(list) { c in
                    Button { editing = c } label: {
                        HStack {
                            CategoryBadge(category: c, size: 32)
                            VStack(alignment: .leading) {
                                Text(c.name)
                                Text(InflationGroup.title(c.inflationGroup)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if c.isHidden {
                                Image(systemName: "eye.slash").foregroundStyle(.secondary)
                            }
                        }
                        .opacity(c.isHidden ? 0.5 : 1)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        if !c.isDefault {
                            Button(role: .destructive) { store.deleteCategory(c.id) } label: { Label("Sil", systemImage: "trash") }
                        }
                        Button {
                            var updated = c
                            updated.isHidden.toggle()
                            store.save(updated)
                        } label: {
                            Label(c.isHidden ? "Göster" : "Gizle", systemImage: c.isHidden ? "eye" : "eye.slash")
                        }
                        .tint(.gray)
                    }
                }
                .onMove { store.moveCategories(kind, from: $0, to: $1) }
            } footer: {
                Text("Sıralamak için Düzenle'ye dokun. Gizlenen kategoriler işlem eklerken görünmez; eski işlemler korunur.")
            }

            Section {
                Button {
                    if premium.isPremium { adding = true } else { showPaywall = true }
                } label: {
                    Label("Kategori ekle", systemImage: "plus")
                }
            } footer: {
                if !premium.isPremium {
                    Text("Kendi kategorilerini oluşturmak Premium'da.")
                }
            }
        }
        .navigationTitle("Kategoriler")
        .toolbar { EditButton() }
        .sheet(item: $editing) { c in CategoryEditView(category: c, kind: c.kind) }
        .sheet(isPresented: $adding) { CategoryEditView(category: nil, kind: kind) }
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }
}

struct CategoryEditView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var category: ExpenseCategory?
    var kind: TransactionKind

    @State private var name = ""
    @State private var icon = "tag"
    @State private var colorHex = "#8E8E93"
    @State private var group: String?
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        CategoryBadge(category: preview, size: 44)
                        TextField("Kategori adı", text: $name)
                    }
                    ColorRow(selection: $colorHex)
                }
                Section("Simge") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 40))], spacing: 10) {
                        ForEach(ExpenseStyle.icons, id: \.self) { symbol in
                            Image(systemName: symbol)
                                .frame(width: 38, height: 38)
                                .background(symbol == icon ? Color(hex: colorHex).opacity(0.25) : Color.clear, in: Circle())
                                .foregroundStyle(symbol == icon ? Color(hex: colorHex) : .secondary)
                                .onTapGesture { icon = symbol }
                                .accessibilityLabel(symbol)
                        }
                    }
                }
                if kind == .expense {
                    Section {
                        Picker("Enflasyon grubu", selection: $group) {
                            Text("Hesaba katılmaz").tag(String?.none)
                            ForEach(InflationGroup.all, id: \.key) { Text($0.title).tag(String?.some($0.key)) }
                        }
                    } footer: {
                        Text("Bu kategorideki harcamalar, kişisel enflasyonda seçtiğin grubun ağırlığına sayılır.")
                    }
                }
                if let category, !category.isDefault {
                    Section {
                        Button("Kategoriyi sil", role: .destructive) {
                            store.deleteCategory(category.id)
                            dismiss()
                        }
                    } footer: {
                        Text("İşlemler silinmez; kategorisiz kalır.")
                    }
                }
            }
            .navigationTitle(category == nil ? "Yeni kategori" : "Kategoriyi düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet", action: save).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let category {
                    name = category.name
                    icon = category.icon
                    colorHex = category.colorHex
                    group = category.inflationGroup
                }
            }
        }
    }

    private var preview: ExpenseCategory {
        ExpenseCategory(name: name, icon: icon, colorHex: colorHex, kind: kind)
    }

    private func save() {
        var c = category ?? ExpenseCategory(name: "", icon: icon, colorHex: colorHex, kind: kind)
        c.name = name.trimmingCharacters(in: .whitespaces)
        c.icon = icon
        c.colorHex = colorHex
        c.inflationGroup = kind == .expense ? group : nil
        store.save(c)
        dismiss()
    }
}
