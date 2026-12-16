#!/usr/bin/env python3
"""App Store sürüm sayfası metinlerini App Store Connect API ile doldurur.

Ortam: KEY_ID, ISSUER_ID, KEY_PATH, BUNDLE_ID, MODE (inspect | apply)
inspect yalnızca okur; apply taslak sürümün metinlerini yazar. İncelemeye GÖNDERMEZ.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_signing import Client  # noqa: E402

LOCALE = "tr"
SUBTITLE = "Fişlerinle kendi enflasyonun"
KEYWORDS = "enflasyon,fiş,market,bütçe,harcama,tüfe,fiyat takibi,gider,zam,kişisel finans"
COPYRIGHT = "2026 Hasan Kahveci"
PRIVACY_URL = "https://github.com/hsnkhvc/Enflasyon/blob/main/docs/gizlilik.md"
SUPPORT_URL = "https://github.com/hsnkhvc/Enflasyon/issues"
REVIEW_NOTES = ("Uygulama hesap gerektirmez. Premium, Ayarlar'daki Abonelik bölümünden "
                "ya da kilitli özelliklerden açılan ekrandan satın alınır.")
WHATS_NEW = ("Fişle kişisel enflasyon, harcama takibi, bütçe limitleri, Siri/Kısayollar, "
             "yıl özeti ve veri yedekleme.")

DESCRIPTION = """Resmî enflasyon herkes için aynı: ama senin sepetin farklı. Kişisel Enflasyon, market fişlerini okuyup aldığın ürünlerin gerçek fiyatlarını takip eder ve senin enflasyonunu TÜİK'in rakamıyla karşılaştırır.

Fişini çek, gerisini bırak
• Fiş telefonunda okunur; internet gerekmez.
• Ürünleri bir kez onaylarsın, uygulama sonra hatırlar.
• Okunamayan satırları fiş fotoğrafına bakarak düzeltirsin.

Kendi enflasyonun
• Aynı ürünün aylar arasındaki birim fiyat değişimi.
• Kategori bazında fark ve resmî TÜFE ile karşılaştırma.
• Gizli zam (gramaj düşürme) tespiti.
• "Geçen seferden pahalı" ve hedef fiyat uyarıları.

Harcamalarını yönet
• Gelir, gider, kredi kartı ve taksit takibi.
• Kategori bazlı bütçe limitleri.
• Kısayollar ve Siri ile saniyede harcama ekleme.

Araçlar
• Market Fiyatı araması, kira artışı hesaplama, abonelikler, alışveriş listesi, birim fiyat karşılaştırma.
• Yıl özeti kartı ve maaşının enflasyona karşı alım gücü.
• Excel için CSV dışa aktarma, yedekleme ve geri yükleme.

Gizlilik
Hesap yok, sunucu yok. Fişlerin ve harcamaların yalnızca telefonunda saklanır. Face ID ile kilitleyebilirsin.

Premium (isteğe bağlı abonelik)
Fiş tarama her zaman ücretsiz. Premium ile tüm fiyat geçmişi, aylık ve kategori raporları, gizli zam tespiti, maaş karşılaştırması, sınırsız kredi kartı ve kendi kategorilerin açılır. Aylık 49,99 TL veya yıllık 399,99 TL (7 gün ücretsiz deneme). Abonelik, dönem bitiminden en az 24 saat önce iptal edilmezse otomatik yenilenir; Ayarlar > Apple Kimliği > Abonelikler'den yönetilir.

Gizlilik Politikası: """ + PRIVACY_URL + """
Kullanım Koşulları: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/

Not: Uygulama TÜİK, TCMB veya herhangi bir kamu kurumunun resmî uygulaması değildir. Resmî TÜFE verisi bu kurumların yayımladığı oranlardır."""


def attempt(label, fn):
    try:
        fn()
        print(f"  tamam: {label}")
    except SystemExit as e:
        print(f"  ATLANDI: {label} -> {str(e)[:300]}")


def main():
    mode = os.environ.get("MODE", "inspect")
    c = Client()
    bundle = os.environ["BUNDLE_ID"]
    apps = c.request("GET", f"/apps?filter[bundleId]={bundle}").get("data", [])
    if not apps:
        raise SystemExit("Uygulama bulunamadı")
    app = apps[0]
    app_id = app["id"]
    print("Uygulama:", app["attributes"].get("name"), "birincil dil:", app["attributes"].get("primaryLocale"))

    versions = c.request("GET", f"/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=10").get("data", [])
    for v in versions:
        print("  sürüm", v["attributes"]["versionString"], v["attributes"]["appStoreState"])
    editable = [v for v in versions if v["attributes"]["appStoreState"] in
                ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED")]

    builds = c.request("GET", f"/builds?filter[app]={app_id}&sort=-uploadedDate&limit=5").get("data", [])
    for b in builds:
        a = b["attributes"]
        print("  yapı", a.get("version"), a.get("processingState"), "süresi doldu:", a.get("expired"))
        try:
            d = c.request("GET", f"/builds/{b['id']}/buildBetaDetail").get("data", {}).get("attributes", {})
            print("     TestFlight: iç test", d.get("internalBuildState"), "| dış test", d.get("externalBuildState"),
                  "| otomatik bildirim", d.get("autoNotifyEnabled"))
        except SystemExit as e:
            print("     TestFlight ayrıntısı okunamadı:", str(e)[:160])

    infos = c.request("GET", f"/apps/{app_id}/appInfos").get("data", [])
    for i in infos:
        print("  appInfo", i["id"], i["attributes"].get("appStoreState"))

    if mode != "apply":
        print("Salt okunur çalıştırma bitti.")
        return

    if editable:
        version = editable[0]
    else:
        version = c.request("POST", "/appStoreVersions", {"data": {
            "type": "appStoreVersions",
            "attributes": {"platform": "IOS", "versionString": "1.0"},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
        print("Yeni sürüm oluşturuldu: 1.0")
    vid = version["id"]

    print("Sürüm metinleri")
    locs = c.request("GET", f"/appStoreVersions/{vid}/appStoreVersionLocalizations").get("data", [])
    loc = next((l for l in locs if l["attributes"]["locale"] == LOCALE), None)
    attrs = {"description": DESCRIPTION, "keywords": KEYWORDS, "supportUrl": SUPPORT_URL}
    if loc:
        attempt("açıklama, anahtar kelimeler, destek URL'si", lambda: c.request(
            "PATCH", f"/appStoreVersionLocalizations/{loc['id']}",
            {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": attrs}}))
    else:
        attempt("tr yerelleştirmesi oluştur", lambda: c.request("POST", "/appStoreVersionLocalizations", {"data": {
            "type": "appStoreVersionLocalizations", "attributes": dict(attrs, locale=LOCALE),
            "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}))
        locs = c.request("GET", f"/appStoreVersions/{vid}/appStoreVersionLocalizations").get("data", [])
        loc = next((l for l in locs if l["attributes"]["locale"] == LOCALE), None)
    if loc:
        attempt("yenilikler", lambda: c.request(
            "PATCH", f"/appStoreVersionLocalizations/{loc['id']}",
            {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"],
                      "attributes": {"whatsNew": WHATS_NEW}}}))

    attempt("telif hakkı", lambda: c.request("PATCH", f"/appStoreVersions/{vid}", {"data": {
        "type": "appStoreVersions", "id": vid, "attributes": {"copyright": COPYRIGHT}}}))

    print("Uygulama bilgisi (alt başlık, gizlilik URL'si, kategori)")
    info = next((i for i in infos if i["attributes"].get("appStoreState") in
                 ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED")), None)
    if info:
        iloc = c.request("GET", f"/appInfos/{info['id']}/appInfoLocalizations").get("data", [])
        l = next((x for x in iloc if x["attributes"]["locale"] == LOCALE), None)
        iattrs = {"subtitle": SUBTITLE, "privacyPolicyUrl": PRIVACY_URL}
        if l:
            attempt("alt başlık ve gizlilik URL'si", lambda: c.request(
                "PATCH", f"/appInfoLocalizations/{l['id']}",
                {"data": {"type": "appInfoLocalizations", "id": l["id"], "attributes": iattrs}}))
        else:
            attempt("tr bilgi yerelleştirmesi", lambda: c.request("POST", "/appInfoLocalizations", {"data": {
                "type": "appInfoLocalizations", "attributes": dict(iattrs, locale=LOCALE),
                "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info["id"]}}}}}))
        attempt("kategori Finans / Alışveriş", lambda: c.request("PATCH", f"/appInfos/{info['id']}", {"data": {
            "type": "appInfos", "id": info["id"], "relationships": {
                "primaryCategory": {"data": {"type": "appCategories", "id": "FINANCE"}},
                "secondaryCategory": {"data": {"type": "appCategories", "id": "SHOPPING"}}}}}))
    else:
        print("  Düzenlenebilir appInfo yok")

    print("İnceleme bilgisi")
    detail = c.request("GET", f"/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
    rattrs = {"demoAccountRequired": False, "notes": REVIEW_NOTES}
    if detail:
        attempt("inceleme notu", lambda: c.request("PATCH", f"/appStoreReviewDetails/{detail['id']}", {"data": {
            "type": "appStoreReviewDetails", "id": detail["id"], "attributes": rattrs}}))
    else:
        attempt("inceleme notu", lambda: c.request("POST", "/appStoreReviewDetails", {"data": {
            "type": "appStoreReviewDetails", "attributes": rattrs,
            "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}))

    valid = [b for b in builds if b["attributes"].get("processingState") == "VALID"
             and not b["attributes"].get("expired")]
    if valid:
        b = valid[0]
        attempt(f"yapı {b['attributes'].get('version')} sürüme bağlandı", lambda: c.request(
            "PATCH", f"/appStoreVersions/{vid}/relationships/build",
            {"data": {"type": "builds", "id": b["id"]}}))
    print("Bitti. İncelemeye gönderilmedi.")


if __name__ == "__main__":
    main()
