# App Store hazırlığı (taslak)

Bu metinler App Store Connect'e yapıştırılmak üzere hazırlandı. Göndermeden önce gözden geçir.

## Temel bilgiler

- **Ad (30 karakter):** Kişisel Enflasyon
- **Alt başlık (30 karakter):** Fişlerinle kendi enflasyonun
- **Kategori:** Finans (ikincil: Alışveriş)
- **Yaş sınırı:** 4+
- **Fiyat:** Ücretsiz, Premium uygulama içi abonelik
- **Gizlilik politikası URL'si:** `docs/gizlilik.md` bir web sayfası olarak yayımlanmalı (GitHub Pages ya da benzeri). App Store Connect ister.
- **Destek URL'si / e-posta:** (sen belirle)

## Anahtar kelimeler (100 karakter)

`enflasyon,fiş,market,bütçe,harcama,tüfe,fiyat takibi,gider,zam,kişisel finans`

## Açıklama

Resmî enflasyon herkes için aynı: ama senin sepetin farklı. Kişisel Enflasyon, market fişlerini okuyup aldığın ürünlerin gerçek fiyatlarını takip eder ve senin enflasyonunu TÜİK'in rakamıyla karşılaştırır.

**Fişini çek, gerisini bırak**
• Fiş telefonunda okunur; internet gerekmez.
• Ürünleri bir kez onaylarsın, uygulama sonra hatırlar.
• Okunamayan satırları fiş fotoğrafına bakarak düzeltirsin.

**Kendi enflasyonun**
• Aynı ürünün aylar arasındaki birim fiyat değişimi.
• Kategori bazında fark ve resmî TÜFE ile karşılaştırma.
• Gizli zam (gramaj düşürme) tespiti.
• "Geçen seferden pahalı" ve hedef fiyat uyarıları.

**Harcamalarını yönet**
• Gelir, gider, kredi kartı ve taksit takibi.
• Kategori bazlı bütçe limitleri.
• Kısayollar ve Siri ile saniyede harcama ekleme.

**Araçlar**
• Kira artışı hesaplama, abonelikler, alışveriş listesi, birim fiyat karşılaştırma.
• Yıl özeti kartı ve maaşının enflasyona karşı alım gücü.
• Excel için CSV dışa aktarma, yedekleme ve geri yükleme.

**Gizlilik**
Hesap yok, sunucu yok. Fişlerin ve harcamaların yalnızca telefonunda saklanır. Face ID ile kilitleyebilirsin.

Not: Uygulama TÜİK, TCMB veya herhangi bir kamu kurumunun resmî uygulaması değildir. Resmî TÜFE verisi bu kurumların yayımladığı oranlardır.

## Yeni sürümde neler var (ilk yayın)

Fişle kişisel enflasyon, harcama takibi, bütçe limitleri, Siri/Kısayollar, yıl özeti ve veri yedekleme.

## Ekran görüntüleri (iPhone 6,7")

Önerilen sıra: 1) Enflasyonum (kişisel vs resmî), 2) Fiş tarama, 3) Özet ve bütçe, 4) Ürün fiyat geçmişi, 5) Araçlar, 6) Yıl özeti kartı.
Gerçek veri yerine Ayarlar → Örnek veri yükle ile çekilmesi önerilir; kişisel fiş kullanma.

## Gönderim öncesi kontrol

- [ ] Gizlilik politikası URL'si çalışıyor
- [ ] Destek e-postası/URL'si
- [ ] Uygulama gizliliği ("App Privacy") formu: veri toplanmıyor; Open Food Facts barkod aramasında yalnızca barkod numarası gönderilir
- [ ] Abonelik ürünleri ve fiyatları App Store Connect'te tanımlı, paywall'da koşullar ve gizlilik bağlantısı var
- [ ] İhracat uyumluluğu: standart şifreleme dışında şifreleme yok (`ITSAppUsesNonExemptEncryption`)
- [ ] Apple, Nisan 2027'den itibaren yeni SDK ile derleme ister; iş akışı en yeni Xcode'u seçiyor
