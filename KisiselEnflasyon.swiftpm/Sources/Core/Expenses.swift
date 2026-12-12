import Foundation

// MARK: - Gider takibi modelleri
//
// Para tutarları her zaman `Decimal` tutulur. Modeller, uygulamanın tek JSON dosyasındaki
// `Ledger` içinde saklanır; ilişkiler kimlik (UUID) üzerinden kurulur.

enum TransactionKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case income   // gelir
    case expense  // gider

    var id: String { rawValue }
    var title: String { self == .income ? "Gelir" : "Gider" }
}

enum PaymentMethod: String, Codable, CaseIterable, Identifiable, Sendable {
    case cash, debitCard, creditCard, transfer, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cash: return "Nakit"
        case .debitCard: return "Banka kartı"
        case .creditCard: return "Kredi kartı"
        case .transfer: return "Havale/EFT"
        case .other: return "Diğer"
        }
    }

    var symbol: String {
        switch self {
        case .cash: return "banknote"
        case .debitCard: return "creditcard"
        case .creditCard: return "creditcard.fill"
        case .transfer: return "arrow.left.arrow.right"
        case .other: return "ellipsis.circle"
        }
    }
}

/// TÜFE ana harcama gruplarına yakın tutulan enflasyon grupları.
enum InflationGroup {
    static let all: [(key: String, title: String)] = [
        ("gida", "Gıda"),
        ("lokanta", "Lokanta ve oteller"),
        ("konut", "Konut"),
        ("ulasim", "Ulaşım"),
        ("saglik", "Sağlık"),
        ("giyim", "Giyim"),
        ("egitim", "Eğitim"),
        ("eglence", "Eğlence ve kültür"),
        ("ev", "Ev eşyası ve bakım"),
    ]

    static func title(_ key: String?) -> String {
        guard let key else { return "Hesaba katılmaz" }
        return all.first { $0.key == key }?.title ?? key
    }

    /// Fiş/ürün kategorilerinin enflasyon grubu karşılığı.
    static func group(for category: ProductCategory) -> String? {
        switch category {
        case .gida, .icecek: return "gida"
        case .temizlik, .kisiselBakim, .ev: return "ev"
        case .diger: return nil
        }
    }
}

/// Gelir/gider kategorisi. Enflasyon hesabıyla aynı kategori ağacını paylaşır (`inflationGroup`).
struct ExpenseCategory: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var name: String
    /// SF Symbol adı.
    var icon: String
    var colorHex: String
    var kind: TransactionKind
    /// Enflasyon hesabında sayılacağı grup (ör. "gida"). nil ise hesaba katılmaz (maaş, transfer...).
    var inflationGroup: String?
    var isDefault: Bool
    var isHidden: Bool
    var sortOrder: Int
    /// Varsayılan kategorilerin sabit anahtarı (ör. "market"); kullanıcı kategorilerinde nil.
    var defaultKey: String?

    init(id: UUID = UUID(), name: String, icon: String, colorHex: String, kind: TransactionKind,
         inflationGroup: String? = nil, isDefault: Bool = false, isHidden: Bool = false,
         sortOrder: Int = 0, defaultKey: String? = nil) {
        self.id = id
        self.name = name
        self.icon = icon
        self.colorHex = colorHex
        self.kind = kind
        self.inflationGroup = inflationGroup
        self.isDefault = isDefault
        self.isHidden = isHidden
        self.sortOrder = sortOrder
        self.defaultKey = defaultKey
    }
}

/// Gelir veya gider kaydı. (StoreKit'in `Transaction` tipiyle çakışmasın diye bu ad kullanıldı.)
struct MoneyTransaction: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var kind: TransactionKind
    /// Her zaman pozitif.
    var amount: Decimal
    var currency: String
    var date: Date
    var note: String
    var paymentMethod: PaymentMethod
    var categoryID: UUID?
    var cardID: UUID?
    /// Taksitli bir alışverişin parçasıysa dolu.
    var installmentPlanID: UUID?
    /// 1...n
    var installmentIndex: Int?
    /// Tekrarlayan kuraldan üretildiyse dolu.
    var recurringRuleID: UUID?
    /// Fişten oluşturulduysa fişin kimliği.
    var receiptID: UUID?
    var createdAt: Date

    init(id: UUID = UUID(), kind: TransactionKind, amount: Decimal, date: Date, note: String = "",
         paymentMethod: PaymentMethod = .cash, categoryID: UUID? = nil, cardID: UUID? = nil,
         installmentPlanID: UUID? = nil, installmentIndex: Int? = nil, recurringRuleID: UUID? = nil,
         receiptID: UUID? = nil, currency: String = "TRY", createdAt: Date = Date()) {
        self.id = id
        self.kind = kind
        self.amount = amount
        self.currency = currency
        self.date = date
        self.note = note
        self.paymentMethod = paymentMethod
        self.categoryID = categoryID
        self.cardID = cardID
        self.installmentPlanID = installmentPlanID
        self.installmentIndex = installmentIndex
        self.recurringRuleID = recurringRuleID
        self.receiptID = receiptID
        self.createdAt = createdAt
    }

    /// Gelir pozitif, gider negatif.
    var signedAmount: Decimal { kind == .income ? amount : -amount }
}

struct InstallmentPlan: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var title: String
    var totalAmount: Decimal
    /// Taksit sayısı (2–36).
    var count: Int
    /// Alışverişin yapıldığı gün.
    var purchaseDate: Date
    /// İlk taksitin düştüğü tarih.
    var firstDate: Date
    var categoryID: UUID?
    var cardID: UUID?
    var paymentMethod: PaymentMethod

    init(id: UUID = UUID(), title: String, totalAmount: Decimal, count: Int, purchaseDate: Date,
         firstDate: Date, categoryID: UUID? = nil, cardID: UUID? = nil, paymentMethod: PaymentMethod = .creditCard) {
        self.id = id
        self.title = title
        self.totalAmount = totalAmount
        self.count = count
        self.purchaseDate = purchaseDate
        self.firstDate = firstDate
        self.categoryID = categoryID
        self.cardID = cardID
        self.paymentMethod = paymentMethod
    }
}

/// Kredi kartı. Kart numarası tutulmaz; yalnızca kullanıcının verdiği ad.
struct CreditCard: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var name: String
    /// Hesap kesim günü (1-31).
    var statementDay: Int
    /// Son ödeme günü (1-31).
    var dueDay: Int
    var limit: Decimal?
    var colorHex: String
    var remindDaysBefore: Int

    init(id: UUID = UUID(), name: String, statementDay: Int, dueDay: Int, limit: Decimal? = nil,
         colorHex: String = "#007AFF", remindDaysBefore: Int = 3) {
        self.id = id
        self.name = name
        self.statementDay = statementDay
        self.dueDay = dueDay
        self.limit = limit
        self.colorHex = colorHex
        self.remindDaysBefore = remindDaysBefore
    }
}

enum RecurrenceFrequency: String, Codable, CaseIterable, Identifiable, Sendable {
    case weekly, monthly, yearly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .weekly: return "Haftalık"
        case .monthly: return "Aylık"
        case .yearly: return "Yıllık"
        }
    }
}

struct RecurringRule: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var title: String
    var kind: TransactionKind
    var amount: Decimal
    var frequency: RecurrenceFrequency
    /// Aylık/yıllık kurallarda ayın günü (1-31). Ayda olmayan gün ayın son gününe kayar.
    var dayOfMonth: Int
    var startDate: Date
    var endDate: Date?
    var lastGeneratedDate: Date?
    var categoryID: UUID?
    var paymentMethod: PaymentMethod
    var cardID: UUID?
    var isActive: Bool

    init(id: UUID = UUID(), title: String, kind: TransactionKind, amount: Decimal,
         frequency: RecurrenceFrequency, dayOfMonth: Int, startDate: Date, endDate: Date? = nil,
         categoryID: UUID? = nil, paymentMethod: PaymentMethod = .transfer, cardID: UUID? = nil,
         isActive: Bool = true) {
        self.id = id
        self.title = title
        self.kind = kind
        self.amount = amount
        self.frequency = frequency
        self.dayOfMonth = dayOfMonth
        self.startDate = startDate
        self.endDate = endDate
        self.categoryID = categoryID
        self.paymentMethod = paymentMethod
        self.cardID = cardID
        self.isActive = isActive
    }
}

// MARK: - Varsayılan kategoriler

enum DefaultCategories {
    /// Kimlikler sabit: her kurulumda aynı kategori aynı kimliği taşır.
    static func id(_ n: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", n))!
    }

    static let marketKey = "market"

    static let all: [ExpenseCategory] = {
        let rows: [(String, String, String, String, TransactionKind, String?)] = [
            ("market", "Market", "cart", "#34C759", .expense, "gida"),
            ("yemeicme", "Yeme-İçme", "fork.knife", "#FF9500", .expense, "lokanta"),
            ("kira", "Kira", "house", "#AF52DE", .expense, "konut"),
            ("faturalar", "Faturalar", "bolt", "#FFCC00", .expense, "konut"),
            ("ulasim", "Ulaşım / Yakıt", "car", "#007AFF", .expense, "ulasim"),
            ("saglik", "Sağlık", "cross.case", "#FF3B30", .expense, "saglik"),
            ("giyim", "Giyim", "tshirt", "#FF2D55", .expense, "giyim"),
            ("egitim", "Eğitim", "book", "#5856D6", .expense, "egitim"),
            ("eglence", "Eğlence / Abonelik", "film", "#5AC8FA", .expense, "eglence"),
            ("ev", "Ev / Kişisel bakım", "sofa", "#A2845E", .expense, "ev"),
            ("diger", "Diğer", "ellipsis.circle", "#8E8E93", .expense, nil),
            ("maas", "Maaş", "briefcase", "#30B0C7", .income, nil),
            ("ekgelir", "Ek gelir", "plus.circle", "#00C7BE", .income, nil),
            ("digergelir", "Diğer gelir", "tray.and.arrow.down", "#8E8E93", .income, nil),
        ]
        return rows.enumerated().map { i, r in
            ExpenseCategory(id: id(i + 1), name: r.1, icon: r.2, colorHex: r.3, kind: r.4,
                            inflationGroup: r.5, isDefault: true, sortOrder: i, defaultKey: r.0)
        }
    }()
}

// MARK: - Para

enum Money {
    /// Kuruşa yuvarlar (bankacı yuvarlaması değil, yarım yukarı).
    static func round(_ value: Decimal, scale: Int = 2) -> Decimal {
        var input = value
        var output = Decimal()
        NSDecimalRound(&output, &input, scale, .plain)
        return output
    }

    static func double(_ value: Decimal) -> Double {
        NSDecimalNumber(decimal: value).doubleValue
    }

    /// Türkçe yazılmış tutarı çözer: "1.234,56", "1234,5", "1234.56", "₺ 250".
    static func parse(_ text: String) -> Decimal? {
        var s = text.replacingOccurrences(of: "₺", with: "")
            .replacingOccurrences(of: "TL", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: "")
        guard !s.isEmpty else { return nil }
        let hasComma = s.contains(",")
        let dots = s.filter { $0 == "." }.count
        if hasComma {
            s = s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        } else if dots > 1 {
            s = s.replacingOccurrences(of: ".", with: "")
        } else if dots == 1, let tail = s.split(separator: ".").last, tail.count == 3 {
            // "1.250" Türkçede bin ayırıcıdır.
            s = s.replacingOccurrences(of: ".", with: "")
        }
        guard s.allSatisfy({ $0.isNumber || $0 == "." }), let value = Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")) else {
            return nil
        }
        return value
    }
}

extension Calendar {
    /// Ayın `day`. günü; ayda o gün yoksa ayın son günü. Saat 12:00 (saat dilimi kaymalarına karşı).
    func clampedDate(year: Int, month: Int, day: Int) -> Date {
        let first = date(from: DateComponents(year: year, month: month, day: 1, hour: 12)) ?? Date()
        let days = range(of: .day, in: .month, for: first)?.count ?? 28
        return date(from: DateComponents(year: year, month: month, day: min(max(day, 1), days), hour: 12)) ?? first
    }

    func clampedDate(in month: MonthKey, day: Int) -> Date {
        clampedDate(year: month.year, month: month.month, day: day)
    }

    func dayStart(_ date: Date) -> Date { startOfDay(for: date) }
}
