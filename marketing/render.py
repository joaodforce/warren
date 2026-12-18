#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Makes the App Store images from promo.html, with Google Chrome.

    python3 marketing/render.py <screenshots> [device ...]

<screenshots> holds plain screenshots in <device>/<language>/, for example
tv/pt-BR/1-list.png. Take them with WARREN_TEST_DEMO=1: see TESTING.md. The images
go to <screenshots>/promo/<device>/<language>/.
"""
import pathlib, subprocess, sys, tempfile, urllib.parse
from concurrent.futures import ThreadPoolExecutor

CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
HERE = pathlib.Path(__file__).resolve().parent
SIZES = {"tv": (3840, 2160), "mac": (2880, 1800), "iphone": (1320, 2868), "ipad": (2064, 2752)}

# "Free" is here as the license, "free and open source", because Apple doesn't want
# prices in screenshots (guideline 2.3.7).
TEXT = {
    "en": {
        "own": {"tv": "Your own VPN, on your TV", "iphone": "Your own VPN, on your iPhone", "ipad": "Your own VPN, on your iPad", "mac": "Your own VPN, on your Mac"},
        "own_text": "Bring your own WireGuard server.", "tag": "Free and open source",
        "setup": "Set up in seconds", "setup_text": "Use your iPhone, a web page or the remote.",
        "add": "Add it your way", "add_text": "Scan a QR code, open a file or paste it.",
        "sync": "Add it once, use it everywhere", "sync_text": "Your tunnels sync through your own iCloud.",
        "private": "No ads, no tracking", "private_text": "And no accounts. Just you and your server.",
    },
    "pt-BR": {
        "own": {"tv": "Sua própria VPN, na sua TV", "iphone": "Sua própria VPN, no seu iPhone", "ipad": "Sua própria VPN, no seu iPad", "mac": "Sua própria VPN, no seu Mac"},
        "own_text": "Use seu próprio servidor WireGuard.", "tag": "Gratuito e de código aberto",
        "setup": "Pronto em segundos", "setup_text": "Use o iPhone, uma página web ou o controle.",
        "add": "Adicione do seu jeito", "add_text": "Escaneie um QR code, abra um arquivo ou cole.",
        "sync": "Adicione uma vez, use em tudo", "sync_text": "Seus túneis sincronizam pelo seu próprio iCloud.",
        "private": "Sem anúncios nem rastreamento", "private_text": "E sem contas. Só você e seu servidor.",
    },
    "es": {
        "own": {"tv": "Tu propia VPN, en tu TV", "iphone": "Tu propia VPN, en tu iPhone", "ipad": "Tu propia VPN, en tu iPad", "mac": "Tu propia VPN, en tu Mac"},
        "own_text": "Usa tu propio servidor WireGuard.", "tag": "Gratis y de código abierto",
        "setup": "Listo en segundos", "setup_text": "Usa tu iPhone, una página web o el control.",
        "add": "Agrégalo a tu manera", "add_text": "Escanea un código QR, abre un archivo o pégalo.",
        "sync": "Agrégalo una vez, úsalo en todo", "sync_text": "Tus túneles se sincronizan por tu propio iCloud.",
        "private": "Sin anuncios ni rastreo", "private_text": "Y sin cuentas. Solo tú y tu servidor.",
    },
}
# Each image: its text, and the screenshot in the frame.
IMAGES = {
    "tv": [("own", "1-list"), ("setup", "3-add"), ("private", "4-privacy")],
    "iphone": [("own", "1-list"), ("add", "3-add"), ("sync", "2-detail"), ("private", "4-privacy")],
    "ipad": [("own", "1-list"), ("add", "3-add"), ("sync", "2-detail"), ("private", "4-privacy")],
    "mac": [("own", "window-dark"), ("sync", "window-light")],
}


def render(job):
    source, device, language, number, text, shot = job
    image = source / device / language / f"{shot}.png"
    if not image.exists():
        return f"missing {image}"
    words = TEXT[language]
    title = words[text][device] if text == "own" else words[text]
    query = urllib.parse.urlencode({
        "device": device, "title": title, "text": words[f"{text}_text"], "shot": image.as_uri(),
        "tag": words["tag"] if text in ("own", "private") else "",
    })
    output = source / "promo" / device / language / f"{number}-{text}.png"
    output.parent.mkdir(parents=True, exist_ok=True)
    width, height = SIZES[device]
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as profile:
        subprocess.run([
            CHROME, "--headless", f"--user-data-dir={profile}", "--allow-file-access-from-files", "--hide-scrollbars",
            "--force-device-scale-factor=1", f"--window-size={width},{height}", f"--screenshot={output}",
            f"{(HERE / 'promo.html').as_uri()}?{query}",
        ], check=True, capture_output=True, timeout=60)
    return None


def main():
    source = pathlib.Path(sys.argv[1]).expanduser().resolve()
    jobs = [(source, device, language, number, text, shot)
            for device in sys.argv[2:] or IMAGES for language in TEXT
            for number, (text, shot) in enumerate(IMAGES[device], 1)]
    with ThreadPoolExecutor(4) as pool:
        problems = [p for p in pool.map(render, jobs) if p]
    print(f"{len(jobs) - len(problems)} of {len(jobs)} images")
    print("\n".join(problems))


main()
