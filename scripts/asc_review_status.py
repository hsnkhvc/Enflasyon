#!/usr/bin/env python3
"""App Store inceleme durumunu okur ve tek satırlık özet yazar (yalnızca okur).

Ortam: KEY_ID, ISSUER_ID, KEY_PATH, BUNDLE_ID. Özet $OUT dosyasına yazılır.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_signing import Client  # noqa: E402

TR = {
    "PREPARE_FOR_SUBMISSION": "Gönderime hazırlanıyor",
    "READY_FOR_REVIEW": "İncelemeye hazır",
    "WAITING_FOR_REVIEW": "İnceleme bekliyor",
    "IN_REVIEW": "İncelemede",
    "PENDING_DEVELOPER_RELEASE": "ONAYLANDI, yayınlamanı bekliyor",
    "PENDING_APPLE_RELEASE": "Onaylandı, Apple yayınlıyor",
    "PROCESSING_FOR_APP_STORE": "Onaylandı, mağazaya hazırlanıyor",
    "READY_FOR_SALE": "App Store'da yayında",
    "REJECTED": "REDDEDİLDİ",
    "METADATA_REJECTED": "Metin/görsel REDDEDİLDİ",
    "DEVELOPER_REJECTED": "Geri çekildi",
    "INVALID_BINARY": "Geçersiz yapı",
    "APPROVED": "Onaylandı",
    "DEVELOPER_ACTION_NEEDED": "Senin işlem yapman gerekiyor",
}


def tr(state):
    return f"{TR.get(state, state)} ({state})"


def main():
    c = Client()
    bundle = os.environ["BUNDLE_ID"]
    app = c.request("GET", f"/apps?filter[bundleId]={bundle}")["data"][0]
    lines = []
    versions = c.request("GET", f"/apps/{app['id']}/appStoreVersions?limit=3").get("data", [])
    for v in versions:
        a = v["attributes"]
        lines.append(f"- Sürüm {a['versionString']}: {tr(a['appStoreState'])}")
    groups = c.request("GET", f"/apps/{app['id']}/subscriptionGroups?include=subscriptions").get("included", [])
    for s in groups:
        if s.get("type") == "subscriptions":
            a = s["attributes"]
            lines.append(f"- {a.get('name')}: {tr(a.get('state'))}")
    summary = "\n".join(lines)
    print(summary)
    with open(os.environ.get("OUT", "status.txt"), "w") as f:
        f.write(summary + "\n")


if __name__ == "__main__":
    main()
