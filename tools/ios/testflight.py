#!/usr/bin/env python3
"""Met un build de GhostPass iOS en test dans TestFlight, après tools/beta.py de Le Terrier.

Attend qu'Apple ait traité le build, puis le donne à chaque groupe de testeurs de l'app :
les internes tout de suite, les externes après la revue bêta d'Apple, demandée ici.
Rien d'autre : ni fiche App Store, ni soumission en revue de l'App Store.

    tools/ios/testflight.py 120      # le build 120
    tools/ios/testflight.py          # le dernier envoyé

BETA_GROUP="Nom du groupe" restreint aux groupes de ce nom. WHATS_NEW_FR / WHATS_NEW_EN :
le texte « À tester » de chaque langue. Clé et identifiants comme release-ios.sh :
ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH (asc-key.sh le pose).

Bibliothèque standard de Python et openssl seulement : tourne sur le Mac tel quel.
"""

from __future__ import annotations

import base64
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request

BUNDLE = "ch.stackops.ghostpass"
API = "https://api.appstoreconnect.apple.com/v1"
ATTENTE_MAX = 45 * 60


def b64u(b: bytes) -> str:
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def der_to_raw(der: bytes) -> bytes:
    """openssl signe ES256 en DER ; un JWT veut r||s, 32 octets chacun. Une signature DER
    est refusée d'un 401 muet (leçon de Domokit, 2026-12-06)."""
    assert der[0] == 0x30
    i = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    out = b""
    for _ in range(2):
        assert der[i] == 0x02
        n = der[i + 1]
        out += der[i + 2 : i + 2 + n].lstrip(b"\x00").rjust(32, b"\x00")
        i += 2 + n
    return out


def jeton() -> str:
    tete = {"alg": "ES256", "kid": os.environ["ASC_KEY_ID"], "typ": "JWT"}
    t = int(time.time())
    corps = {
        "iss": os.environ["ASC_ISSUER_ID"],
        "iat": t,
        "exp": t + 15 * 60,
        "aud": "appstoreconnect-v1",
    }
    a_signer = (b64u(json.dumps(tete).encode()) + "." + b64u(json.dumps(corps).encode())).encode()
    der = subprocess.run(
        ["openssl", "dgst", "-sha256", "-sign", os.environ["ASC_KEY_PATH"]],
        input=a_signer,
        capture_output=True,
        check=True,
    ).stdout
    return a_signer.decode() + "." + b64u(der_to_raw(der))


_JETON = {"v": "", "a": 0.0}


class Refus(Exception):
    def __init__(self, quoi: str, code: int, corps: dict):
        super().__init__(f"{quoi}: {code}\n{json.dumps(corps, indent=1)[:1500]}")
        self.code = code


def appel(methode: str, chemin: str, corps: dict | None = None) -> dict:
    if time.time() - _JETON["a"] > 600:
        _JETON.update(v=jeton(), a=time.time())
    req = urllib.request.Request(
        API + chemin,
        method=methode,
        data=json.dumps(corps).encode() if corps is not None else None,
        headers={"Authorization": "Bearer " + _JETON["v"], "Content-Type": "application/json"},
    )
    try:
        # API est une constante https ; `chemin` ne fait que la prolonger.
        with urllib.request.urlopen(req, timeout=60) as r:  # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected
            brut = r.read()
            return json.loads(brut) if brut else {}
    except urllib.error.HTTPError as e:
        brut = e.read().decode(errors="replace")
        try:
            lu = json.loads(brut)
        except ValueError:
            lu = {"raw": brut[:1500]}
        raise Refus(f"{methode} {chemin}", e.code, lu) from None


def build(app: str, numero: str) -> dict | None:
    lus = appel(
        "GET",
        f"/builds?filter[app]={app}&filter[version]={numero}&filter[processingState]="
        "PROCESSING,FAILED,INVALID,VALID",
    )["data"]
    return lus[0] if lus else None


def a_tester(bid: str) -> None:
    textes = {"fr-FR": os.environ.get("WHATS_NEW_FR"), "en-US": os.environ.get("WHATS_NEW_EN")}
    deja = {
        d["attributes"]["locale"]: d["id"]
        for d in appel("GET", f"/builds/{bid}/betaBuildLocalizations")["data"]
    }
    for loc, texte in textes.items():
        if not texte:
            continue
        if loc in deja:
            appel(
                "PATCH",
                f"/betaBuildLocalizations/{deja[loc]}",
                {
                    "data": {
                        "type": "betaBuildLocalizations",
                        "id": deja[loc],
                        "attributes": {"whatsNew": texte},
                    }
                },
            )
        else:
            appel(
                "POST",
                "/betaBuildLocalizations",
                {
                    "data": {
                        "type": "betaBuildLocalizations",
                        "attributes": {"locale": loc, "whatsNew": texte},
                        "relationships": {"build": {"data": {"type": "builds", "id": bid}}},
                    }
                },
            )


def main(numero: str | None) -> None:
    for nom in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH"):
        if not os.environ.get(nom):
            raise SystemExit(f"{nom} is not set")
    apps = appel("GET", f"/apps?filter[bundleId]={BUNDLE}")["data"]
    if not apps:
        raise SystemExit(f"pas d'app {BUNDLE} dans App Store Connect")
    app = apps[0]["id"]
    if not numero:
        numero = appel("GET", f"/builds?filter[app]={app}&sort=-uploadedDate&limit=1")["data"][0][
            "attributes"
        ]["version"]
    print(f"== build {numero}")

    debut = time.time()
    while True:
        b = build(app, numero)
        etat = b["attributes"]["processingState"] if b else "pas encore reçu"
        if etat == "VALID":
            break
        if etat in ("FAILED", "INVALID"):
            raise SystemExit(f"build {numero} refusé par Apple : {etat}")
        if time.time() - debut > ATTENTE_MAX:
            raise SystemExit(
                f"build {numero} toujours « {etat} » après 45 min : relancer le job plus tard"
            )
        print(f"   {etat}…")
        time.sleep(60)
    bid = b["id"]
    print(f"== build {numero} traité")
    a_tester(bid)

    voulu = os.environ.get("BETA_GROUP", "").strip().lower()
    groupes = [
        g
        for g in appel("GET", f"/apps/{app}/betaGroups?limit=200")["data"]
        if not voulu or g["attributes"]["name"].strip().lower() == voulu
    ]
    if not groupes:
        raise SystemExit(
            "aucun groupe de testeurs"
            + (f" nommé « {voulu} »" if voulu else "")
            + " pour cette app"
        )
    externe = False
    for g in groupes:
        nom = g["attributes"]["name"]
        interne = g["attributes"].get("isInternalGroup")
        if interne and g["attributes"].get("hasAccessToAllBuilds"):
            print(f"   « {nom} » (interne) reçoit tous les builds de lui-même")
            continue
        appel(
            "POST",
            f"/betaGroups/{g['id']}/relationships/builds",
            {"data": [{"type": "builds", "id": bid}]},
        )
        print(f"   « {nom} » ({'interne' if interne else 'externe'}) : build ajouté")
        externe = externe or not interne
    if externe:
        try:
            appel(
                "POST",
                "/betaAppReviewSubmissions",
                {
                    "data": {
                        "type": "betaAppReviewSubmissions",
                        "relationships": {"build": {"data": {"type": "builds", "id": bid}}},
                    }
                },
            )
            print(
                "== revue bêta d'Apple demandée : les testeurs externes l'auront une fois acceptée"
            )
        except Refus as e:
            if e.code != 409:
                raise
            print("== déjà en revue bêta (ou acceptée)")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.environ.get("BUILD") or None)
