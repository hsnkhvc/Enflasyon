import Foundation
import UserNotifications

/// Kredi kartı son ödeme hatırlatmaları (yerel bildirim). Veriler her değiştiğinde yeniden planlanır.
enum CardReminderService {
    static let prefix = "kart-son-odeme-"
    static let enabledKey = "cardReminders"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func reschedule(cards: [CreditCard], transactions: [MoneyTransaction], now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(prefix) })
        guard isEnabled else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let calendar = Calendar.turkey
        for card in cards {
            let service = CardPeriodService(card: card, calendar: calendar)
            for statement in service.nextStatements(today: now, count: 2, transactions: transactions) {
                let dueDay = calendar.startOfDay(for: statement.due)
                guard let reminderDay = calendar.date(byAdding: .day, value: -max(card.remindDaysBefore, 0), to: dueDay),
                      let fire = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: reminderDay),
                      fire > now else { continue }
                let content = UNMutableNotificationContent()
                let weekend = service.isWeekend(statement.due) ? " (hafta sonu)" : ""
                content.title = "\(card.name): son ödeme \(Fmt.date(statement.due))\(weekend)"
                content.body = statement.isClosed
                    ? "Ekstre tutarı \(Fmt.money(statement.amount))."
                    : "Dönem harcaması şu an \(Fmt.money(statement.amount)). Ekstre \(Fmt.date(statement.close)) tarihinde kesilecek."
                content.sound = .default
                let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let id = prefix + card.id.uuidString + "-" + String(Int(statement.due.timeIntervalSince1970))
                try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            }
        }
    }
}
