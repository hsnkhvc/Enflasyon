import SwiftUI
import UniformTypeIdentifiers

/// Verileri CSV olarak dışa aktarma ve tam yedek alma / geri yükleme.
struct DataExportView: View {
    @Environment(DataStore.self) private var store
    @State private var receiptsCSV: URL?
    @State private var transactionsCSV: URL?
    @State private var backup: URL?
    @State private var showImporter = false
    @State private var pendingRestore: Data?
    @State private var restoreResult: String?

    var body: some View {
        List {
            Section {
                if let transactionsCSV {
                    ShareLink(item: transactionsCSV) { Label("Gelir ve giderler (CSV)", systemImage: "tablecells") }
                }
                if let receiptsCSV {
                    ShareLink(item: receiptsCSV) { Label("Fiş satırları (CSV)", systemImage: "tablecells") }
                }
            } header: {
                Text("Excel için")
            } footer: {
                Text("Dosyalar Excel ve Numbers'ta Türkçe karakterlerle açılır. Ayraç noktalı virgüldür.")
            }

            Section {
                if let backup {
                    ShareLink(item: backup) { Label("Yedeği dosya olarak kaydet", systemImage: "externaldrive") }
                }
                Button { showImporter = true } label: {
                    Label("Yedekten geri yükle", systemImage: "arrow.counterclockwise")
                }
            } header: {
                Text("Yedek")
            } footer: {
                Text("Yedek; fişleri, ürünleri, gelir/giderleri, kartları, kategorileri, bütçeleri ve birikimleri içerir. Fiş fotoğrafları yedeğe dahil değildir. Yedeği Dosyalar'a ya da iCloud Drive'a kaydedebilirsin.")
            }
        }
        .navigationTitle("Dışa aktar ve yedekle")
        .onAppear(perform: prepare)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    pendingRestore = data
                } else {
                    restoreResult = "Dosya okunamadı."
                }
            case .failure:
                restoreResult = "Dosya açılamadı."
            }
        }
        .alert("Yedekten geri yüklensin mi?", isPresented: Binding(get: { pendingRestore != nil },
                                                                   set: { if !$0 { pendingRestore = nil } })) {
            Button("Vazgeç", role: .cancel) { pendingRestore = nil }
            Button("Geri yükle", role: .destructive) {
                if let data = pendingRestore {
                    restoreResult = store.restore(from: data)
                        ? "Yedek geri yüklendi. Önceki verin Dosyalar'daki uygulama klasörüne \"geri-yukleme-oncesi\" adıyla kaydedildi."
                        : "Bu dosya geçerli bir yedek değil ya da daha yeni bir sürümden. Hiçbir şey değişmedi."
                }
                pendingRestore = nil
                prepare()
            }
        } message: {
            Text("Şu anki tüm verilerin yedekteki verilerle değişecek. Geri yüklemeden önce mevcut veri ayrıca saklanır.")
        }
        .alert("Geri yükleme", isPresented: Binding(get: { restoreResult != nil },
                                                    set: { if !$0 { restoreResult = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(restoreResult ?? "")
        }
    }

    private func prepare() {
        receiptsCSV = store.exportCSV()
        transactionsCSV = store.exportTransactionsCSV()
        backup = store.backupFile()
    }
}
