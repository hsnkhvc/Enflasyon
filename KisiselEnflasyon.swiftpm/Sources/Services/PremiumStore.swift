import Foundation
import Observation
import StoreKit

/// StoreKit 2 ile abonelik yönetimi.
@MainActor
@Observable
final class PremiumStore {
    /// App Store Connect'te aynı kimliklerle oluşturulmalı (bir abonelik grubunda).
    static let productIDs = [
        "com.hsnkhvc.kisiselenflasyon.premium.yillik2",
        "com.hsnkhvc.kisiselenflasyon.premium.aylik",
    ]

    private(set) var products: [StoreKit.Product] = []
    private(set) var hasActiveSubscription = false
    private(set) var isLoading = false
    var errorMessage: String?

    /// Geliştirme sırasında Premium ekranlarını denemek için (yalnızca DEBUG derlemede görünür).
    var developerUnlock: Bool {
        didSet { UserDefaults.standard.set(developerUnlock, forKey: "developerUnlock") }
    }

    var isPremium: Bool { hasActiveSubscription || developerUnlock }

    private var updatesTask: Task<Void, Never>?
    private var started = false

    init() {
        developerUnlock = UserDefaults.standard.bool(forKey: "developerUnlock")
    }

    func start() async {
        guard !started else { return }
        started = true
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refreshEntitlements()
            }
        }
        await loadProducts()
        await refreshEntitlements()
    }

    func loadProducts() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let loaded = try await StoreKit.Product.products(for: Self.productIDs)
            products = loaded.sorted { $0.price > $1.price }
        } catch {
            errorMessage = "Abonelik seçenekleri yüklenemedi."
        }
    }

    func refreshEntitlements() async {
        var active = false
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement,
               Self.productIDs.contains(transaction.productID),
               transaction.revocationDate == nil {
                active = true
            }
        }
        hasActiveSubscription = active
    }

    func purchase(_ product: StoreKit.Product) async {
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlements()
                } else {
                    errorMessage = "Satın alma doğrulanamadı."
                }
            case .pending:
                errorMessage = "Satın alma onay bekliyor."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            errorMessage = "Satın alma tamamlanamadı: \(error.localizedDescription)"
        }
    }

    func restore() async {
        do {
            try await AppStore.sync()
        } catch {
            errorMessage = "Satın almalar geri yüklenemedi."
        }
        await refreshEntitlements()
    }
}
