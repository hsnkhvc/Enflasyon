#!/usr/bin/env python3
"""TCMB'nin TÜFE tablosunu okuyup docs/cpi.json dosyasını günceller.

Kullanım:  python3 scripts/update_cpi.py [--baslangic 2024-01] [--swift]
                                         [--gida AY YILLIK [AYLIK]]... [--evds-seri KOD]
  --swift      Uygulamayla gelen yedek veriyi (CPISeries.swift) de günceller.
  --gida       Gıda ve alkolsüz içecekler TÜFE'sini elle girer (TÜİK bülteninden), ör.
               --gida 2026-11 31.2 1.4   (yüzde; birden çok kez verilebilir)
  --evds-seri  Gıda TÜFE'sini TCMB EVDS'ten çeker. KOD verilmezse "01. Gıda ve alkolsüz içecekler"
               (TP.TUKFIY2025.01, 2025=100) kullanılır. EVDS API anahtarı EVDS_API_KEY ortam
               değişkeninden okunur (evds3.tcmb.gov.tr > Profil > API Key; ücretsiz).
  --genel-yok  TCMB genel TÜFE tablosunu okumadan yalnızca gıda verisini işler.

Var olan kayıtlardaki ek alanlar (yillikGida, aylikGida) korunur.
"""
import argparse, datetime, html, json, os, pathlib, re, sys, urllib.parse, urllib.request

URL = "https://www.tcmb.gov.tr/wps/wcm/connect/TR/TCMB+TR/Main+Menu/Istatistikler/Enflasyon+Verileri/Tuketici+Fiyatlari"
ROOT = pathlib.Path(__file__).resolve().parent.parent
JSON_PATH = ROOT / "docs" / "cpi.json"
SWIFT_PATH = ROOT / "KisiselEnflasyon.swiftpm" / "Sources" / "Core" / "CPISeries.swift"


def fetch_rows():
    req = urllib.request.Request(URL, headers={"User-Agent": "Mozilla/5.0"})
    page = urllib.request.urlopen(req, timeout=30).read().decode("utf-8", "ignore")
    rows = {}
    for tr in re.findall(r"<tr[^>]*>(.*?)</tr>", page, re.S):
        cells = [html.unescape(re.sub("<[^>]+>", "", c)).strip()
                 for c in re.findall(r"<t[dh][^>]*>(.*?)</t[dh]>", tr, re.S)]
        if len(cells) >= 3 and re.fullmatch(r"\d{2}-\d{4}", cells[0]):
            m, y = cells[0].split("-")
            try:
                rows[f"{y}-{m}"] = (float(cells[1].replace(",", ".")), float(cells[2].replace(",", ".")))
            except ValueError:
                continue
    if not rows:
        sys.exit("TCMB tablosu okunamadı; sayfa yapısı değişmiş olabilir.")
    return rows


EVDS_URL = "https://evds3.tcmb.gov.tr/igmevdsms-dis/"
EVDS_FOOD_SERIES = "TP.TUKFIY2025.01"  # 01. Gıda ve alkolsüz içecekler (2025=100)


def fetch_evds(series, start, formula):
    """EVDS'ten bir serinin aylık değerlerini {"YYYY-MM": değer} olarak döner.
    formula: 1 = önceki döneme göre yüzde değişim (aylık), 3 = önceki yılın aynı dönemine göre (yıllık)."""
    key = os.environ.get("EVDS_API_KEY")
    if not key:
        print("Uyarı: EVDS_API_KEY tanımlı değil; istek anahtarsız gönderiliyor.", file=sys.stderr)
    y, m = start.split("-")
    query = urllib.parse.urlencode({
        "series": series, "startDate": f"01-{m}-{y}",
        "endDate": datetime.date.today().strftime("%d-%m-%Y"),
        "type": "json", "formulas": str(formula), "frequency": "5",
    }, safe="-.")
    # EVDS, parametreleri "?" yerine doğrudan yolun devamında bekler.
    headers = {"User-Agent": "Mozilla/5.0"}
    if key:
        headers["key"] = key
    req = urllib.request.Request(EVDS_URL + query, headers=headers)
    payload = json.loads(urllib.request.urlopen(req, timeout=30).read().decode("utf-8"))
    out = {}
    for item in payload.get("items", []):
        tarih = item.get("Tarih", "")  # "2026-11"
        value = next((v for k, v in item.items() if k.startswith(series.replace(".", "_"))), None)
        if re.fullmatch(r"\d{4}-\d{1,2}", tarih) and value not in (None, ""):
            yy, mm = tarih.split("-")
            out[f"{yy}-{int(mm):02d}"] = round(float(value), 2)
    if not out:
        sys.exit(f"EVDS {series} serisi için veri dönmedi; seri kodunu kontrol et.")
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--baslangic", default="2024-01")
    ap.add_argument("--swift", action="store_true")
    ap.add_argument("--gida", nargs="+", action="append", metavar="AY YILLIK [AYLIK]", default=[])
    ap.add_argument("--evds-seri", nargs="?", const=EVDS_FOOD_SERIES, metavar="KOD")
    ap.add_argument("--genel-yok", action="store_true")
    args = ap.parse_args()

    rows = {} if args.genel_yok else fetch_rows()
    data = json.loads(JSON_PATH.read_text(encoding="utf-8")) if JSON_PATH.exists() else {}
    existing = {v["ay"]: v for v in data.get("veriler", [])}

    food = {}  # ay -> (yıllık, aylık)
    if args.evds_seri:
        yearly = fetch_evds(args.evds_seri, args.baslangic, 3)
        monthly = fetch_evds(args.evds_seri, args.baslangic, 1)
        for ay, v in yearly.items():
            food[ay] = (v, monthly.get(ay))
    for g in args.gida:
        if len(g) not in (2, 3) or not re.fullmatch(r"\d{4}-\d{2}", g[0]):
            sys.exit(f"--gida biçimi: AY YILLIK [AYLIK], ör. --gida 2026-11 31.2 1.4 (verilen: {' '.join(g)})")
        food[g[0]] = (float(g[1].replace(",", ".")), float(g[2].replace(",", ".")) if len(g) == 3 else None)
    for ay, (annual, monthly) in food.items():
        if ay < args.baslangic:
            continue
        if ay not in existing and ay not in rows:
            print(f"Uyarı: {ay} için genel TÜFE yok, gıda verisi atlandı.")
            continue
        entry = existing.get(ay, {"ay": ay})
        entry["yillikGida"] = annual
        if monthly is not None:
            entry["aylikGida"] = monthly
        existing[ay] = entry

    for ay, (annual, monthly) in rows.items():
        if ay < args.baslangic:
            continue
        entry = existing.get(ay, {"ay": ay})
        entry["yillikGenel"] = annual
        entry["aylikGenel"] = monthly
        existing[ay] = entry
    veriler = [existing[k] for k in sorted(existing)]
    data["aciklama"] = ("Kişisel Enflasyon uygulamasının indirdiği TÜFE verisi (yüzde). "
                        "Genel TÜFE: TCMB Tüketici Fiyatları tablosu (TÜİK verisi). "
                        "Gıda: TÜFE gıda ve alkolsüz içecekler (TÜİK; EVDS veya bülten). "
                        "scripts/update_cpi.py ile güncellenir.")
    data["kaynak"] = URL
    data["guncelleme"] = datetime.date.today().isoformat()
    data["veriler"] = veriler
    JSON_PATH.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{len(veriler)} ay yazıldı: {veriler[0]['ay']} … {veriler[-1]['ay']}")

    if args.swift:
        def opt(v):
            return "nil" if v is None else repr(v)
        lines = []
        for v in veriler:
            y, m = v["ay"].split("-")
            lines.append(f"        CPIReference(month: MonthKey(year: {int(y)}, month: {int(m)}), "
                         f"annualGeneral: {v['yillikGenel']}, annualFood: {opt(v.get('yillikGida'))}, "
                         f"monthlyGeneral: {opt(v.get('aylikGenel'))}, monthlyFood: {opt(v.get('aylikGida'))}),")
        src = SWIFT_PATH.read_text(encoding="utf-8")
        new = re.sub(r"(static let bundled: \[CPIReference\] = \[\n).*?(\n    \])",
                     lambda mt: mt.group(1) + "\n".join(lines) + mt.group(2), src, flags=re.S)
        SWIFT_PATH.write_text(new, encoding="utf-8")
        print("CPISeries.swift güncellendi.")


if __name__ == "__main__":
    main()
