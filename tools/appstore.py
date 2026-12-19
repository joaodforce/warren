#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Fills in App Store Connect from docs/APP_STORE.md, with Apple's API.

    ASC_ISSUER_ID=... python3 tools/appstore.py text|rating|price|countries|images <folder>|notes <folder>|tvprivacy|show

The API key is the only AuthKey_*.p8 in ~/.appstoreconnect/private_keys. Running a step
again is safe: it updates what's there. It never submits anything for review, and it
doesn't touch App Privacy or the review contact, which are filled in on the website.
"""
import base64, glob, hashlib, html, json, os, pathlib, re, ssl, subprocess, sys, time, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor

BUNDLE_ID = "dev.joaodforce.warren"
VERSION = "0.1.0"
COPYRIGHT = "2026 João Eduardo"
SITE = "https://joaodforce.com/warren"
CATEGORY = "UTILITIES"
NOT_SOLD_IN = {"CHN", "FRA"}  # See "Countries" in docs/APP_STORE.md.
LOCALES = {"English": "en-US", "Português (Brasil)": "pt-BR", "Español": "es-MX"}
FOLDERS = {"en-US": "en", "pt-BR": "pt-BR", "es-MX": "es"}
DISPLAYS = {
    "IOS": {"iphone": "APP_IPHONE_67", "ipad": "APP_IPAD_PRO_3GEN_129"},
    "TV_OS": {"tv": "APP_APPLE_TV"},
    "MAC_OS": {"mac": "APP_DESKTOP"},
}
DOC = pathlib.Path(__file__).resolve().parent.parent / "docs/APP_STORE.md"
CONTEXT = ssl.create_default_context(cafile="/etc/ssl/cert.pem")

# MARK: - API

_token = ("", 0)


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def token():
    """A short-lived JWT, signed with openssl so that no Python package is needed."""
    global _token
    if time.time() < _token[1] - 120:
        return _token[0]
    [key] = glob.glob(os.path.expanduser("~/.appstoreconnect/private_keys/AuthKey_*.p8"))
    now = int(time.time())
    head = {"alg": "ES256", "kid": re.search(r"AuthKey_(\w+)\.p8", key)[1], "typ": "JWT"}
    claims = {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"}
    message = ".".join(b64(json.dumps(part).encode()) for part in (head, claims))
    der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key], input=message.encode(), capture_output=True, check=True).stdout
    # DER to the raw r and s that JWTs use.
    r_end = 4 + der[3]
    r, s = der[4:r_end], der[r_end + 2:]
    signature = b"".join(n.lstrip(b"\0").rjust(32, b"\0") for n in (r, s))
    _token = (f"{message}.{b64(signature)}", now + 1100)
    return _token[0]


class Refused(Exception):
    pass


def call(method, path, body=None):
    url = path if path.startswith("http") else "https://api.appstoreconnect.apple.com" + (path if re.match(r"/v\d/", path) else "/v1" + path)
    request = urllib.request.Request(url, method=method, data=None if body is None else json.dumps(body).encode(),
                                     headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, context=CONTEXT, timeout=90) as response:
            content = response.read()
            return json.loads(content) if content else {}
    except urllib.error.HTTPError as error:
        content = error.read().decode(errors="replace")
        try:
            lines = []
            for e in json.loads(content)["errors"]:
                lines.append(f"{e.get('code')}: {e.get('detail')} {(e.get('source') or {}).get('pointer', '')}")
                for group in ((e.get("meta") or {}).get("associatedErrors") or {}).values():
                    lines += [f"  {a.get('code')}: {a.get('detail')}" for a in group]
            content = "\n".join(lines)
        except (ValueError, KeyError):
            pass
        raise Refused(f"{method} {path}: {error.code}\n{content[:1500]}") from None


def every(path):
    items = []
    while path:
        page = call("GET", path)
        items += page["data"]
        path = page.get("links", {}).get("next")
    return items


def link(kind, identifier):
    return {"data": {"type": kind, "id": identifier}}


def create(kind, attributes, **relationships):
    return call("POST", f"/{kind}", {"data": {"type": kind, "attributes": attributes, "relationships": relationships}})["data"]


def update(kind, identifier, attributes, relationships=None):
    data = {"type": kind, "id": identifier, "attributes": attributes}
    if relationships:
        data["relationships"] = relationships
    return call("PATCH", f"/{kind}/{identifier}", {"data": data})["data"]


def app_id():
    [app] = every(f"/apps?filter[bundleId]={BUNDLE_ID}")
    return app["id"]


def versions():
    editable = [v for v in every(f"/apps/{app_id()}/appStoreVersions") if v["attributes"]["appVersionState"] in ("PREPARE_FOR_SUBMISSION", "REJECTED", "METADATA_REJECTED")]
    return {v["attributes"]["platform"]: v for v in editable}


def localizations(version_id):
    return {l["attributes"]["locale"]: l for l in every(f"/appStoreVersions/{version_id}/appStoreVersionLocalizations")}


# MARK: - Steps

def read_text():
    doc = DOC.read_text()
    text = {}
    for heading, locale in LOCALES.items():
        section = doc.split(f"### {heading}\n")[1].split("\n### ")[0].split("\n## ")[0]
        field = lambda name: re.search(rf"^- \*\*{name}:\*\* (.+)$", section, re.M)[1].strip()
        text[locale] = {
            "name": field("Name"), "subtitle": field("Subtitle"), "keywords": field("Keywords"),
            "promotionalText": field("Promotional text"), "description": re.search(r"```text\n(.*?)\n```", section, re.S)[1],
        }
        for name, limit in {"name": 30, "subtitle": 30, "keywords": 100, "promotionalText": 170, "description": 4000}.items():
            assert len(text[locale][name]) <= limit, f"{locale} {name} is too long"
    return text


def step_text():
    text = read_text()
    [info] = every(f"/apps/{app_id()}/appInfos")
    update("appInfos", info["id"], {}, {"primaryCategory": link("appCategories", CATEGORY)})
    current = {l["attributes"]["locale"]: l["id"] for l in every(f"/appInfos/{info['id']}/appInfoLocalizations")}
    for locale, words in text.items():
        values = {"name": words["name"], "subtitle": words["subtitle"], "privacyPolicyUrl": f"{SITE}/privacy"}
        if locale in current:
            update("appInfoLocalizations", current[locale], values)
        else:
            create("appInfoLocalizations", {"locale": locale, **values}, appInfo=link("appInfos", info["id"]))
    for platform, version in versions().items():
        update("appStoreVersions", version["id"], {"versionString": VERSION, "copyright": COPYRIGHT})
        current = localizations(version["id"])
        for locale, words in text.items():
            values = {k: words[k] for k in ("description", "keywords", "promotionalText")} | {"supportUrl": SITE, "marketingUrl": SITE}
            if locale in current:
                update("appStoreVersionLocalizations", current[locale]["id"], values)
            else:
                create("appStoreVersionLocalizations", {"locale": locale, **values}, appStoreVersion=link("appStoreVersions", version["id"]))
        print(platform, "text done")


def step_notes():
    """The folder holds the test configs, one for each platform. They're private: never commit them."""
    folder = pathlib.Path(sys.argv[2]).expanduser()
    section = DOC.read_text().split("## Notes for App Review\n")[1].split("\n## ")[0]
    template = re.search(r"```text\n(.*?)\n```", section, re.S)[1]
    for platform, (heading, file) in {"IOS": ("iPhone and iPad", "iPhone"), "TV_OS": ("Apple TV", "TV"), "MAC_OS": ("Mac", "Mac")}.items():
        steps = re.search(rf"\*\*{heading}:\*\*\n+```text\n(.*?)\n```", section, re.S)[1]
        config = (folder / f"review-{file}.conf").read_text().strip()
        assert config.startswith("[Interface]") and "[Peer]" in config and "PresharedKey" in config
        extra = re.search(r"\*\*Mac entitlement:\*\*\n+```text\n(.*?)\n```", section, re.S)[1] + "\n\n" if platform == "MAC_OS" else ""
        values = {"notes": template.replace("[EXTRA]", extra).replace("[STEPS]", steps).replace("[CONFIG]", config), "demoAccountRequired": False}
        assert len(values["notes"]) <= 4000
        version = versions()[platform]
        review = call("GET", f"/appStoreVersions/{version['id']}/appStoreReviewDetail").get("data")
        if review:
            update("appStoreReviewDetails", review["id"], values)
        else:
            create("appStoreReviewDetails", values, appStoreVersion=link("appStoreVersions", version["id"]))
        print(platform, "notes done")


def privacy_text(locale):
    """The privacy page as plain text."""
    page = (DOC.parent.parent / "website/warren/privacy/index.html").read_text()
    language = locale.split("-")[0]
    part = re.search(rf'<div data-l="{language}"[^>]*>(.*?)(?=<div data-l=|</main>|<script|</body>)', page, re.S)[1]
    part = re.sub(r"<!--.*?-->|<svg.*?</svg>|<nav.*?</nav>|<footer.*?</footer>", "", part, flags=re.S)
    part = re.sub(r'<a [^>]*href="(https?://[^"]+)"[^>]*>(.*?)</a>', lambda m: m[2] if m[2] in m[1] else f"{m[2]} ({m[1]})", part, flags=re.S)
    part = re.sub(r"<li[^>]*>", "\n• ", part)
    part = re.sub(r"</(h1|h2|h3|p|section|header|ul|div)>|<br ?/?>", "\n\n", part)
    text = html.unescape(re.sub(r"<[^>]+>", "", part))
    return re.sub(r"\n{3,}", "\n\n", "\n".join(line.strip() for line in text.split("\n"))).strip()


def step_tvprivacy():
    """The Apple TV store shows the policy as text, because a TV has no web browser."""
    [info] = every(f"/apps/{app_id()}/appInfos")
    for l in every(f"/appInfos/{info['id']}/appInfoLocalizations"):
        update("appInfoLocalizations", l["id"], {"privacyPolicyText": privacy_text(l["attributes"]["locale"])})
        print(l["attributes"]["locale"], "done")


def step_rating():
    [info] = every(f"/apps/{app_id()}/appInfos")
    rating = call("GET", f"/appInfos/{info['id']}/ageRatingDeclaration")["data"]
    levels = ["alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons", "medicalOrTreatmentInformation",
              "profanityOrCrudeHumor", "sexualContentGraphicAndNudity", "sexualContentOrNudity", "horrorOrFearThemes", "matureOrSuggestiveThemes",
              "violenceCartoonOrFantasy", "violenceRealisticProlongedGraphicOrSadistic", "violenceRealistic"]
    flags = ["advertising", "gambling", "healthOrWellnessTopics", "lootBox", "messagingAndChat", "parentalControls", "ageAssurance",
             "unrestrictedWebAccess", "userGeneratedContent", "datingAndRelationships", "sharedLocation", "socialMedia", "socialMediaAgeRestricted"]
    known = rating["attributes"]
    update("ageRatingDeclarations", rating["id"], {k: "NONE" for k in levels if k in known} | {k: False for k in flags if k in known})
    print("age rating done")


def step_price():
    app = app_id()
    free = [p for p in every(f"/apps/{app}/appPricePoints?filter[territory]=USA&limit=200") if float(p["attributes"]["customerPrice"]) == 0]
    call("POST", "/appPriceSchedules", {
        "data": {"type": "appPriceSchedules", "relationships": {
            "app": link("apps", app), "baseTerritory": link("territories", "USA"),
            "manualPrices": {"data": [{"type": "appPrices", "id": "${free}"}]}}},
        "included": [{"type": "appPrices", "id": "${free}", "attributes": {"startDate": None},
                      "relationships": {"appPricePoint": link("appPricePoints", free[0]["id"])}}]})
    print("price done")


def step_countries():
    territories = [t["id"] for t in every("/territories?limit=200")]
    assert NOT_SOLD_IN <= set(territories)
    call("POST", "/v2/appAvailabilities", {
        "data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
            "app": link("apps", app_id()),
            "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": f"${{{t}}}"} for t in territories]}}},
        "included": [{"type": "territoryAvailabilities", "id": f"${{{t}}}", "attributes": {"available": t not in NOT_SOLD_IN},
                      "relationships": {"territory": link("territories", t)}} for t in territories]})
    print(f"countries done: {len(territories) - len(NOT_SOLD_IN)} of {len(territories)}")


def upload(set_id, file):
    content = file.read_bytes()
    shot = create("appScreenshots", {"fileName": file.name, "fileSize": len(content)}, appScreenshotSet=link("appScreenshotSets", set_id))
    for part in shot["attributes"]["uploadOperations"]:
        chunk = content[part["offset"]:part["offset"] + part["length"]]
        request = urllib.request.Request(part["url"], method=part["method"], data=chunk, headers={h["name"]: h["value"] for h in part["requestHeaders"]})
        urllib.request.urlopen(request, context=CONTEXT, timeout=120).close()
    update("appScreenshots", shot["id"], {"uploaded": True, "sourceFileChecksum": hashlib.md5(content).hexdigest()})
    return shot["id"]


def step_images():
    """Uploads into empty sets only. To replace images, delete them on the website first."""
    folder = pathlib.Path(sys.argv[2]).expanduser()

    def fill(job):
        localization, locale, device, display = job
        files = sorted((folder / device / FOLDERS[locale]).glob("*.png"))
        assert files, f"No images for {device} {locale}"
        sets = {s["attributes"]["screenshotDisplayType"]: s["id"] for s in every(f"/appStoreVersionLocalizations/{localization}/appScreenshotSets")}
        set_id = sets.get(display) or create("appScreenshotSets", {"screenshotDisplayType": display},
                                             appStoreVersionLocalization=link("appStoreVersionLocalizations", localization))["id"]
        if every(f"/appScreenshotSets/{set_id}/appScreenshots"):
            return f"{device} {locale}: already has images, skipped"
        identifiers = [upload(set_id, file) for file in files]
        call("PATCH", f"/appScreenshotSets/{set_id}/relationships/appScreenshots", {"data": [{"type": "appScreenshots", "id": i} for i in identifiers]})
        return f"{device} {locale}: {len(identifiers)} uploaded"

    jobs = [(localization["id"], locale, device, display) for platform, version in versions().items()
            for locale, localization in localizations(version["id"]).items() if locale in FOLDERS
            for device, display in DISPLAYS[platform].items()]
    token()
    with ThreadPoolExecutor(4) as pool:
        print("\n".join(pool.map(fill, jobs)))


def step_show():
    app = app_id()
    [info] = every(f"/apps/{app}/appInfos")
    category = call("GET", f"/appInfos/{info['id']}/primaryCategory").get("data")
    print("category", category and category["id"], "| age rating", info["attributes"]["appStoreAgeRating"])
    for l in every(f"/appInfos/{info['id']}/appInfoLocalizations"):
        print(" ", {k: l["attributes"][k] for k in ("locale", "name", "subtitle", "privacyPolicyUrl")})
    for platform, version in versions().items():
        build = call("GET", f"/appStoreVersions/{version['id']}/build").get("data")
        print(platform, version["attributes"]["versionString"], version["attributes"]["appVersionState"], "build", build and build["attributes"]["version"], "|", version["attributes"]["copyright"])
        for locale, l in localizations(version["id"]).items():
            a = l["attributes"]
            print(" ", locale, {k: len(a[k] or "") for k in ("description", "keywords", "promotionalText")}, a["supportUrl"], a["marketingUrl"])
            for s in every(f"/appStoreVersionLocalizations/{l['id']}/appScreenshotSets"):
                shots = every(f"/appScreenshotSets/{s['id']}/appScreenshots")
                print("   ", s["attributes"]["screenshotDisplayType"], [(x["attributes"]["fileName"], x["attributes"]["assetDeliveryState"]["state"]) for x in shots])
    prices = every(f"/appPriceSchedules/{app}/manualPrices?include=appPricePoint")
    print("prices", len(prices))
    places = every(f"/v2/appAvailabilities/{app}/territoryAvailabilities?include=territory&limit=50")
    print("countries", sum(p["attributes"]["available"] for p in places), "on, off:", [p["relationships"]["territory"]["data"]["id"] for p in places if not p["attributes"]["available"]])


if __name__ == "__main__":
    steps = {name[5:]: step for name, step in list(globals().items()) if name.startswith("step_")}
    if len(sys.argv) < 2 or sys.argv[1] not in steps:
        sys.exit(__doc__)
    try:
        steps[sys.argv[1]]()
    except Refused as refused:
        sys.exit(str(refused))
