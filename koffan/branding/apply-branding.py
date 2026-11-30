#!/usr/bin/env python3
import json
import shutil
import sys
from pathlib import Path
from PIL import Image, ImageDraw

root = Path(sys.argv[1])

def replace_text(path: Path, replacements: dict[str, str]) -> None:
    try:
        source = path.read_text(encoding="utf-8")
    except (UnicodeDecodeError, OSError):
        return
    updated = source
    for old, new in replacements.items():
        updated = updated.replace(old, new)
    if updated != source:
        path.write_text(updated, encoding="utf-8")

for folder in ("templates", "static", "tailwind", "test"):
    base = root / folder
    if base.exists():
        for path in base.rglob("*"):
            if path.is_file() and path.suffix.lower() in {".html", ".js", ".css", ".json"}:
                replace_text(path, {
                    "pink": "blue",
                    "#f9a8d4": "#2563eb",
                    "#f472b6": "#2563eb",
                    "koffan-logo.webp": "cartography-mark.svg",
                    "Koffan Logo": "Cartography logo",
                    '<img src="/static/cartography-mark.svg" alt="Cartography logo" class="app-logo-home">': '<span class="flex items-center gap-2"><img src="/static/cartography-mark.svg" alt="" class="app-logo-home"><span class="text-xl font-bold tracking-tight text-stone-800 dark:text-white">Cartography</span></span>',
                    '<img src="/static/cartography-mark.svg" alt="Cartography logo" class="h-16 mx-auto mb-4">': '<div class="flex items-center justify-center gap-3 mb-4"><img src="/static/cartography-mark.svg" alt="" class="h-12 w-12"><span class="text-2xl font-bold tracking-tight text-stone-800 dark:text-white">Cartography</span></div>',
                    "Koffan Shopping List": "Cartography",
                    "Login - Koffan": "Login - Cartography",
                })

replace_text(root / "tailwind.config.js", {"#f9a8d4": "#2563eb"})

for path in (root / "i18n").glob("*.json"):
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        continue

    def brand(value):
        if isinstance(value, dict):
            return {key: brand(item) for key, item in value.items()}
        if isinstance(value, list):
            return [brand(item) for item in value]
        if isinstance(value, str):
            return value.replace("Koffan", "Cartography")
        return value

    path.write_text(json.dumps(brand(data), ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

manifest_path = root / "static" / "manifest.json"
manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
manifest["name"] = "Cartography"
manifest["short_name"] = "Cartography"
manifest["description"] = "Shared family shopping lists"
manifest["theme_color"] = "#2563eb"
manifest["icons"] = [
    {
        "src": "/static/cartography-icon-192.png",
        "sizes": "192x192",
        "type": "image/png",
        "purpose": "any"
    },
    {
        "src": "/static/cartography-icon-512.png",
        "sizes": "512x512",
        "type": "image/png",
        "purpose": "any"
    },
    {
        "src": "/static/cartography-icon.svg",
        "sizes": "any",
        "type": "image/svg+xml",
        "purpose": "any"
    }
]
manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")

layout = root / "templates" / "layout.html"
replace_text(layout, {
    "height: calc(2.5rem * var(--logo-scale));": "height: calc(1.75rem * var(--logo-scale));",
    "height: calc(3rem * var(--logo-scale));": "height: calc(2.5rem * var(--logo-scale));",
    "height: calc(2rem * var(--logo-scale));": "height: calc(1.5rem * var(--logo-scale));",
    '<link rel="icon" type="image/png" href="/static/favicon-96.png" sizes="96x96">\n    <link rel="icon" type="image/png" href="/static/icon-192.png" sizes="192x192">\n    <link rel="icon" href="/static/favicon.ico" sizes="48x48">\n    <link rel="apple-touch-icon" href="/static/apple-touch-icon.png">':
    '<link rel="icon" type="image/svg+xml" href="/static/cartography-icon.svg">\n    <link rel="icon" type="image/png" href="/static/cartography-icon-96.png" sizes="96x96">\n    <link rel="apple-touch-icon" href="/static/cartography-touch.png">'
})

main = root / "main.go"
replace_text(main, {
    'favicon, err := fs.ReadFile(staticRootFS, "favicon.ico")': 'favicon, err := fs.ReadFile(staticRootFS, "cartography-favicon.ico")',
})

sw = root / "static" / "sw.js"
replace_text(sw, {
    "'/static/koffan-logo.webp'": "'/static/cartography-logo.svg'",
    "'/static/icon-192.png'": "'/static/cartography-icon-192.png'",
    "'/static/icon-512.png'": "'/static/cartography-icon-512.png'",
    "'/static/favicon.ico'": "'/static/cartography-favicon.ico'",
})

for old in ("koffan-logo.webp", "favicon-96.png", "icon-192.png", "icon-512.png", "apple-touch-icon.png", "favicon.ico"):
    (root / "static" / old).unlink(missing_ok=True)

static = root / "static"
shutil.copy2(Path("/branding/cartography-logo.svg"), static / "cartography-logo.svg")
shutil.copy2(Path("/branding/cartography-mark.svg"), static / "cartography-mark.svg")
shutil.copy2(Path("/branding/cartography-icon.svg"), static / "cartography-icon.svg")

def make_icon(size: int) -> Image.Image:
    scale = size / 512
    image = Image.new("RGBA", (size, size), (239, 246, 255, 255))
    draw = ImageDraw.Draw(image)
    blue = (37, 99, 235, 255)
    white = (255, 255, 255, 255)
    draw.rounded_rectangle((0, 0, size - 1, size - 1), radius=int(112 * scale), fill=(239, 246, 255, 255))
    draw.ellipse((int(53 * scale), int(42 * scale), int(459 * scale), int(448 * scale)), fill=blue)
    draw.polygon([(int(100 * scale), int(290 * scale)), (int(412 * scale), int(290 * scale)), (int(256 * scale), int(488 * scale))], fill=blue)
    width = max(2, int(25 * scale))
    draw.line([(int(125 * scale), int(197 * scale)), (int(164 * scale), int(197 * scale)), (int(192 * scale), int(348 * scale)), (int(345 * scale), int(348 * scale)), (int(388 * scale), int(240 * scale)), (int(186 * scale), int(240 * scale))], fill=white, width=width, joint="curve")
    wheel = max(3, int(20 * scale))
    for x in (230, 335):
        cx, cy = int(x * scale), int(388 * scale)
        draw.ellipse((cx - wheel, cy - wheel, cx + wheel, cy + wheel), fill=white)
    return image

for size in (96, 180, 192, 512):
    make_icon(size).save(static / f"cartography-icon-{size}.png", format="PNG")
make_icon(512).save(static / "cartography-favicon.ico", format="ICO", sizes=[(16, 16), (32, 32), (48, 48)])
make_icon(180).save(static / "cartography-touch.png", format="PNG")
