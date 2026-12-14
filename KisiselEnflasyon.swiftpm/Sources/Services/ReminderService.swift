import Foundation
import UserNotifications

/// Fiş tarama alışkanlığı için haftalık hatırlatma.
enum ReminderService {
    static let identifier = "haftalik-fis-hatirlatma"

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Varsayılan: Pazar 18:00.
    static func scheduleWeekly(weekday: Int = 1, hour: Int = 18) async -> Bool {
        guard await requestAuthorization() else { return false }
        let content = UNMutableNotificationContent()
        content.title = "Bu haftanın fişleri"
        content.body = "Alışveriş fişlerini taradın mı? 10 saniyede ekle, enflasyonun güncel kalsın."
        content.sound = .default
        var date = DateComponents()
        date.weekday = weekday
        date.hour = hour
        let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: true)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    static let monthlyIdentifier = "aylik-ozet-hatirlatma"

    /// Her ayın 1'i 10:00: geçen ayın özetini görmeye davet eder. İçerik sabittir; rakamlar uygulamada gösterilir.
    static func scheduleMonthly(day: Int = 1, hour: Int = 10) async -> Bool {
        guard await requestAuthorization() else { return false }
        let content = UNMutableNotificationContent()
        content.title = "Geçen ayın özeti hazır"
        content.body = "Harcamalarını, bütçe durumunu ve kişisel enflasyonunu görmek için dokun."
        content.sound = .default
        var date = DateComponents()
        date.day = day
        date.hour = hour
        let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: true)
        let request = UNNotificationRequest(identifier: monthlyIdentifier, content: content, trigger: trigger)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [monthlyIdentifier])
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    static func cancelMonthly() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [monthlyIdentifier])
    }
}
