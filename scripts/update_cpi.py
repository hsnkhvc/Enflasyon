#!/usr/bin/env python3
"""TCMB'nin TÜFE tablosunu okuyup docs/cpi.json dosyasını günceller.

Kullanım:  python3 scripts/update_cpi.py [--baslangic 2024-01] [--swift]
  --swift  Uygulamayla gelen yedek veriyi (CPISeries.swift) de günceller.

Var olan kayıtlardaki ek alanlar (yillikGida, aylikGida) korunur.
"""
import argparse, datetime, html, json, pathlib, re, sys, urllib.request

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


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--baslangic", default="2024-01")
    ap.add_argument("--swift", action="store_true")
    args = ap.parse_args()

    rows = fetch_rows()
    data = json.loads(JSON_PATH.read_text(encoding="utf-8")) if JSON_PATH.exists() else {}
    existing = {v["ay"]: v for v in data.get("veriler", [])}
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
