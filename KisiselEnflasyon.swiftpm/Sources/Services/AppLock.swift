import Foundation
import LocalAuthentication
import Observation

/// Face ID / Touch ID ile uygulama kilidi. Uygulama arka plana geçince kilitlenir.
@MainActor
@Observable
final class AppLock {
    static let enabledKey = "faceIDLock"

    private(set) var isEnabled: Bool
    private(set) var isLocked: Bool
    private(set) var isAuthenticating = false
    var errorMessage: String?

    init() {
        let enabled = UserDefaults.standard.bool(forKey: AppLock.enabledKey)
        isEnabled = enabled
        isLocked = enabled
    }

    /// "Face ID", "Touch ID" veya "Cihaz şifresi".
    static var methodName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        default: return "Cihaz şifresi"
        }
    }

    static var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func lockIfNeeded() {
        if isEnabled { isLocked = true }
    }

    func unlock() async {
        guard isLocked, !isAuthenticating else { return }
        if await authenticate(reason: "Harcama verilerini görmek için kilidi aç.") {
            isLocked = false
        }
    }

    /// Kilidi açmadan önce kimlik doğrulanır (yanlışlıkla kilitlenip kalmamak için).
    func setEnabled(_ enabled: Bool) async {
        guard enabled != isEnabled else { return }
        let reason = enabled ? "Uygulama kilidini açmak için doğrula." : "Uygulama kilidini kapatmak için doğrula."
        guard await authenticate(reason: reason) else { return }
        isEnabled = enabled
        isLocked = false
        UserDefaults.standard.set(enabled, forKey: AppLock.enabledKey)
    }

    private func authenticate(reason: String) async -> Bool {
        isAuthenticating = true
        defer { isAuthenticating = false }
        let context = LAContext()
        context.localizedCancelTitle = "Vazgeç"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            errorMessage = "Bu cihazda Face ID veya şifre ayarlı değil."
            return false
        }
        do {
            let ok = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            errorMessage = nil
            return ok
        } catch {
            errorMessage = (error as? LAError)?.code == .userCancel ? nil : "Doğrulama başarısız oldu."
            return false
        }
    }
}
