#!/usr/bin/env python3
import json
import shutil
import sys
from pathlib import Path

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
                    "koffan-logo.webp": "cartography-logo.svg",
                    "Koffan Logo": "Cartography logo",
                    "Koffan Shopping List": "Cartography",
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
manifest["icons"] = [{
    "src": "/static/cartography-icon.svg",
    "sizes": "any",
    "type": "image/svg+xml",
    "purpose": "any"
}]
manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")

layout = root / "templates" / "layout.html"
replace_text(layout, {
    '<link rel="icon" type="image/png" href="/static/favicon-96.png" sizes="96x96">\n    <link rel="icon" type="image/png" href="/static/icon-192.png" sizes="192x192">\n    <link rel="icon" href="/static/favicon.ico" sizes="48x48">\n    <link rel="apple-touch-icon" href="/static/apple-touch-icon.png">':
    '<link rel="icon" type="image/svg+xml" href="/static/cartography-icon.svg">\n    <link rel="apple-touch-icon" href="/static/cartography-icon.svg">'
})

main = root / "main.go"
replace_text(main, {
    'favicon, err := fs.ReadFile(staticRootFS, "favicon.ico")': 'cartographyIcon, err := fs.ReadFile(staticRootFS, "cartography-icon.svg")',
    'c.Type("ico")': 'c.Type("svg")',
    'return c.Send(favicon)': 'return c.Send(cartographyIcon)',
})

sw = root / "static" / "sw.js"
replace_text(sw, {
    "'/static/icon-192.png'": "'/static/cartography-icon.svg'",
    "'/static/icon-512.png'": "'/static/cartography-icon.svg'",
    "'/static/favicon.ico'": "'/static/cartography-icon.svg'",
})

for old in ("koffan-logo.webp", "favicon-96.png", "icon-192.png", "icon-512.png", "apple-touch-icon.png", "favicon.ico"):
    (root / "static" / old).unlink(missing_ok=True)

shutil.copy2(Path("/branding/cartography-logo.svg"), root / "static" / "cartography-logo.svg")
shutil.copy2(Path("/branding/cartography-icon.svg"), root / "static" / "cartography-icon.svg")
