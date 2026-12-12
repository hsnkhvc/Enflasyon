#!/usr/bin/env python3
"""App Store Connect API ile CI imzalama: dağıtım sertifikası ve App Store profili.

Ek paket gerektirmez (yalnızca Python standart kütüphanesi ve openssl).

Ortam değişkenleri:
  KEY_ID, ISSUER_ID, KEY_PATH   App Store Connect API anahtarı
  BUNDLE_ID                     ör. com.hsnkhvc.kisiselenflasyon

Komutlar:
  cleanup                       Önceki CI çalıştırmalarının profillerini siler ve sertifikalarını iptal eder.
  create CSR_PATH OUT_DIR       Sertifika + profil oluşturur; dosyaları OUT_DIR'a yazar,
                                PROFILE_NAME / PROFILE_UUID / CERT_ID satırlarını stdout'a basar.
"""
import base64
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request

API = "https://api.appstoreconnect.apple.com/v1"
PROFILE_PREFIX = "CI-AppStore-"
OLD_PREFIXES = ("CI AppStore ",)


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw_signature(der: bytes, size: int = 32) -> bytes:
    """openssl'in DER (ASN.1) ECDSA imzasını JWT'nin istediği r||s biçimine çevirir."""
    if der[0] != 0x30:
        raise ValueError("Beklenmeyen imza biçimi")
    idx = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    parts = []
    for _ in range(2):
        if der[idx] != 0x02:
            raise ValueError("Beklenmeyen imza biçimi")
        length = der[idx + 1]
        value = der[idx + 2: idx + 2 + length].lstrip(b"\x00")
        parts.append(value.rjust(size, b"\x00"))
        idx += 2 + length
    return parts[0] + parts[1]


def make_token(key_id: str, issuer: str, key_path: str) -> str:
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    now = int(time.time())
    payload = {"iss": issuer, "iat": now, "exp": now + 15 * 60, "aud": "appstoreconnect-v1"}
    signing_input = f"{b64url(json.dumps(header).encode())}.{b64url(json.dumps(payload).encode())}"
    der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key_path],
                         input=signing_input.encode(), capture_output=True, check=True).stdout
    return f"{signing_input}.{b64url(der_to_raw_signature(der))}"


class Client:
    def __init__(self):
        self.token = make_token(os.environ["KEY_ID"], os.environ["ISSUER_ID"], os.environ["KEY_PATH"])

    def request(self, method, path, body=None):
        url = path if path.startswith("http") else API + path
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(url, data=data, method=method, headers={
            "Authorization": f"Bearer {self.token}",
            "Content-Type": "application/json",
        })
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                raw = resp.read()
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as e:
            detail = e.read().decode("utf-8", "ignore")
            try:
                errors = json.loads(detail).get("errors", [])
                detail = "; ".join(f"{x.get('title')}: {x.get('detail')}" for x in errors) or detail
            except ValueError:
                pass
            raise SystemExit(f"App Store Connect API hatası ({method} {path}): HTTP {e.code} {detail}")


def cleanup(client: Client):
    """Yalnızca bu iş akışının bu uygulama için açtığı CI profillerini siler ve onların sertifikalarını iptal eder.

    Güvenlik kuralları:
      * Profil adı CI önekiyle başlamalı VE profil bu uygulamanın Bundle ID'sine ait olmalı.
      * Bir sertifika, CI dışı herhangi bir profilde de kullanılıyorsa iptal EDİLMEZ.
    """
    bundle = os.environ["BUNDLE_ID"]
    data = client.request("GET", "/profiles?limit=200&include=bundleId,certificates"
                                 "&fields[profiles]=name,profileType,bundleId,certificates"
                                 "&fields[bundleIds]=identifier")
    bundle_ids = {i["id"]: i["attributes"].get("identifier") for i in data.get("included", [])
                  if i["type"] == "bundleIds"}

    def certs_of(p):
        return {c["id"] for c in (p.get("relationships", {}).get("certificates", {}).get("data") or [])}

    def is_ours(p):
        bid = (p.get("relationships", {}).get("bundleId", {}).get("data") or {}).get("id")
        return (p["attributes"]["name"].startswith((PROFILE_PREFIX,) + OLD_PREFIXES)
                and bundle_ids.get(bid) == bundle)

    ours = [p for p in data.get("data", []) if is_ours(p)]
    others = [p for p in data.get("data", []) if not is_ours(p)]
    used_elsewhere = set().union(*(certs_of(p) for p in others)) if others else set()

    cert_ids = set()
    for p in ours:
        cert_ids |= certs_of(p)
        client.request("DELETE", f"/profiles/{p['id']}")
    revoked = 0
    for cid in sorted(cert_ids):
        if cid in used_elsewhere:
            print(f"Sertifika {cid} başka bir profilde de kullanılıyor; iptal edilmedi.", file=sys.stderr)
            continue
        client.request("DELETE", f"/certificates/{cid}")
        print(f"İptal edildi: sertifika {cid}", file=sys.stderr)
        revoked += 1
    print(f"Temizlik: {len(ours)} eski CI profili ({bundle}) silindi, {revoked} eski CI sertifikası iptal edildi.",
          file=sys.stderr)


def create(client: Client, csr_path: str, out_dir: str):
    bundle = os.environ["BUNDLE_ID"]
    csr = open(csr_path).read()

    found = client.request("GET", f"/bundleIds?filter[identifier]={bundle}&limit=50")
    match = [b for b in found.get("data", []) if b["attributes"]["identifier"] == bundle]
    if not match:
        raise SystemExit(f"Bundle ID bulunamadı: {bundle}. developer.apple.com'da kaydedin.")
    bundle_ref = match[0]["id"]

    cert = client.request("POST", "/certificates", {"data": {
        "type": "certificates",
        "attributes": {"certificateType": "DISTRIBUTION", "csrContent": csr},
    }})
    cert_id = cert["data"]["id"]
    with open(os.path.join(out_dir, "dist.cer"), "wb") as f:
        f.write(base64.b64decode(cert["data"]["attributes"]["certificateContent"]))

    name = PROFILE_PREFIX + time.strftime("%Y%m%d-%H%M%S")
    profile = client.request("POST", "/profiles", {"data": {
        "type": "profiles",
        "attributes": {"name": name, "profileType": "IOS_APP_STORE"},
        "relationships": {
            "bundleId": {"data": {"type": "bundleIds", "id": bundle_ref}},
            "certificates": {"data": [{"type": "certificates", "id": cert_id}]},
        },
    }})
    attrs = profile["data"]["attributes"]
    with open(os.path.join(out_dir, "app.mobileprovision"), "wb") as f:
        f.write(base64.b64decode(attrs["profileContent"]))

    print(f"PROFILE_NAME={name}")
    print(f"PROFILE_UUID={attrs['uuid']}")
    print(f"CERT_ID={cert_id}")
    print(f"Oluşturuldu: sertifika {cert_id}, profil {name}", file=sys.stderr)


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    client = Client()
    if sys.argv[1] == "cleanup":
        cleanup(client)
    elif sys.argv[1] == "create" and len(sys.argv) == 4:
        create(client, sys.argv[2], sys.argv[3])
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
