import Foundation

/// Fiş yazıcıları Türkçe karakter basmaz ("SUTAS YOGURT"). Ürün adını ekranda düzgün göstermek için
/// sık geçen kelimeleri sözlükten, diğerlerini ünlü uyumuna bakarak yazar.
enum TurkishDisplay {
    private static let locale = Locale(identifier: "tr_TR")

    /// Sadeleştirilmiş (büyük, ASCII) kelime → doğru yazımı (küçük harf).
    static let dictionary: [String: String] = {
        let list = """
        süt sütaş ülker şölen yoğurt şeker çay çaykur çikolata bisküvi kıyma kaşar tereyağı pırasa pirinç mercimek \
        salatalık soğan limon portakal mandalina çilek üzüm şeftali kayısı patlıcan kabak ıspanak kırmızı yeşil \
        poğaça börek şehriye irmik zeytinyağı ayçiçek ayçiçeği sıvı margarin süzme sütlü yağlı yağsız doğal \
        çocuk günlük küçük büyük içecek meyve suyu çöp torba poşet çamaşır bulaşık yumuşatıcı şampuan diş \
        macun fırça kâğıt kağıdı peçete sünger pınar uludağ içim fırından altınbaşak çengelköy bakliyat hamsi \
        balık piliç köfte tuz salça ketçap mayonez reçel tahin pekmez helva kızılay hamidiye çiğ köy mısır \
        bıldırcın tavuk but kanat kuşbaşı dana kuzu bonfile sucuk sosis salam jambon hindi lahmacun pide \
        simit ekmek tost dondurma gazoz ayran kefir limonata kahve nescafe maden soda kola erikli lipton \
        torku banvit namet danone nestle eti tadım komili yudum orkide hayat deterjan tuvalet havlu \
        gofret kraker çerez fındık fıstık ceviz badem kuru incir kayısı nane kimyon karabiber pul biber \
        üç dört beş yarım bütün tam sade meyveli kremalı çubuk dilim paket kutu şişe
        """
        var map: [String: String] = [:]
        for word in list.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\\" }) {
            let proper = String(word)
            map[TextNormalizer.fold(proper)] = proper
        }
        // Sözlükteki biçimle ünlü uyumu kuralı çakışırsa bunlar kazanır.
        map["MARGARIN"] = "margarin"
        map["BAKLIYAT"] = "bakliyat"
        map["HAMSI"] = "hamsi"
        map["GRI"] = "gri"
        map["KAGIT"] = "kâğıt"
        map["KAGIDI"] = "kâğıdı"
        map["PIRINC"] = "pirinç"
        map["MISIR"] = "mısır"
        map["SIVI"] = "sıvı"
        map["KIRMIZI"] = "kırmızı"
        map["ISPANAK"] = "ıspanak"
        // Fiş yazıcısı adı keser ("CENGELKO", "KAYMAKS"); sık geçenleri tamamla.
        map["CENGELKO"] = "çengelköy"
        map["KAYMAKS"] = "kaymaklı"
        for word in ["lüks", "dereotu", "maydanoz", "roka", "göbek", "domates", "kivi", "mezgit", "poşeti",
                     "pişirme", "paket", "avokado", "marul", "havuç", "elma", "armut", "muz", "karpuz",
                     "kavun", "biber", "patates", "sarımsak", "turp", "enginar", "brokoli", "karnabahar"] {
            map[TextNormalizer.fold(word)] = word
        }
        return map
    }()

    /// "ERIKLI" → "erikli", "SUTAS" → "sütaş", "PINAR" → "pınar" (küçük harfli yazım).
    static func lowercase(_ foldedWord: String) -> String {
        let word = foldedWord.uppercased()
        if let known = dictionary[word] { return known }
        return harmonyLowercase(word)
    }

    /// Sözlükte olmayan kelimede "I" harfinin "ı" mı "i" mi olduğunu ünlü uyumuyla tahmin eder.
    /// Önceki ünlü kalın (a, ı) ise ı; ince ise i. İlk ünlüyse sonraki ilk ünlüye bakılır.
    /// Kelimenin devamında "E" varsa yabancı kökenli sayılır ("kalite", "bonfile") ve i yazılır.
    static func harmonyLowercase(_ word: String) -> String {
        let chars = Array(word)
        let vowels: Set<Character> = ["A", "E", "I", "O", "U"]
        var out = String()
        var previousVowelIsBack: Bool?     // nil: henüz ünlü yok
        for (k, ch) in chars.enumerated() {
            guard vowels.contains(ch) else {
                out += String(ch).lowercased(with: locale)
                continue
            }
            if ch == "I" {
                let laterE = chars[(k + 1)...].contains("E")
                let back: Bool
                if laterE {
                    back = false
                } else if let previous = previousVowelIsBack {
                    back = previous
                } else {
                    back = chars[(k + 1)...].first(where: { $0 != "I" && vowels.contains($0) }) == "A"
                }
                out += back ? "ı" : "i"
                previousVowelIsBack = back
            } else {
                out += String(ch).lowercased(with: locale)
                previousVowelIsBack = (ch == "A")
            }
        }
        return out
    }

    /// İlk harfi büyük (Türkçe kurallarıyla: i → İ, ı → I).
    static func capitalized(_ word: String) -> String {
        guard let first = word.first else { return word }
        return String(first).uppercased(with: locale) + word.dropFirst()
    }
}
