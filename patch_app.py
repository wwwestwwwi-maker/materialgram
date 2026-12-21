#!/usr/bin/env python3
"""Patch a decrypted Telegram .app for MaterialGram. All project assets live beside this script."""
from __future__ import annotations
import os, re, sys, plistlib
from pathlib import Path
from PIL import Image

APP_NAME = "MaterialGram"
ALT_ORDER = [
    "BlackClassicIcon", "BlackFilledIcon", "BlackIcon", "BlueClassicIcon",
    "BlueFilledIcon", "BlueIcon", "New1", "New2", "Premium",
    "PremiumBlack", "PremiumTurbo", "WhiteFilledIcon",
]
ROOT = Path(__file__).resolve().parent


def fail(message: str) -> None:
    raise SystemExit(f"ERROR: {message}")


def load_image(path: Path) -> Image.Image:
    if not path.is_file():
        fail(f"Не найден файл иконки: {path.name}")
    try:
        with Image.open(path) as im:
            im.load()
            if im.width != im.height:
                fail(f"Иконка {path.name} должна быть квадратной, сейчас {im.size}")
            return im.convert("RGBA")
    except Exception as exc:
        fail(f"Не удалось открыть {path.name}: {exc}")


def save_icon(source: Image.Image, path: Path, size: int) -> None:
    if size <= 0:
        fail(f"Некорректный размер иконки для {path.name}: {size}")
    path.parent.mkdir(parents=True, exist_ok=True)
    source.resize((size, size), Image.Resampling.LANCZOS).convert("RGB").save(path, "PNG")


def replace_icon_files(app: Path, names: list[str], source: Image.Image) -> int:
    """Replace referenced loose PNGs, preserving their existing pixel dimensions."""
    count = 0
    for name in names:
        if not isinstance(name, str) or not name:
            continue
        # Telegram icon filenames are usually at the .app root. Search recursively
        # because some builds place loose icon resources in subdirectories.
        pattern = re.compile(r"^" + re.escape(Path(name).stem) + r"(?:@\d+x)?(?:~ipad)?\.png$", re.IGNORECASE)
        candidates = [p for p in app.rglob("*.png") if pattern.match(p.name)]
        for path in candidates:
            try:
                with Image.open(path) as old:
                    w, h = old.size
                if w == h and w > 0:
                    save_icon(source, path, w)
                    count += 1
            except Exception:
                continue
    return count


def patch_localized_names(app: Path) -> int:
    changed = 0
    for strings in app.glob("*.lproj/InfoPlist.strings"):
        try:
            raw = strings.read_bytes()
            if raw.startswith(b"bplist"):
                data = plistlib.loads(raw)
                touched = False
                for key in ("CFBundleDisplayName", "CFBundleName"):
                    if key in data:
                        data[key] = APP_NAME
                        touched = True
                if touched:
                    strings.write_bytes(plistlib.dumps(data, fmt=plistlib.FMT_BINARY))
                    changed += 1
            else:
                text = raw.decode("utf-8")
                updated = re.sub(
                    r'("CFBundle(?:DisplayName|Name)"\s*=\s*)"(?:[^"\\]|\\.)*"',
                    lambda m: m.group(1) + '"' + APP_NAME + '"', text
                )
                if updated != text:
                    strings.write_text(updated, encoding="utf-8")
                    changed += 1
        except Exception as exc:
            print(f"WARNING: не удалось обновить {strings}: {exc}")
    return changed


def main() -> None:
    if len(sys.argv) != 2:
        fail("Использование: python3 patch_app.py <путь-к-Telegram.app>")
    app = Path(sys.argv[1]).resolve()
    if not app.is_dir() or app.suffix != ".app":
        fail(f"Путь приложения не найден или это не .app: {app}")
    plist = app / "Info.plist"
    if not plist.is_file():
        fail("В приложении отсутствует Info.plist")

    main_icon = load_image(ROOT / "icon_main.png")
    alternatives = [load_image(ROOT / f"icon_{i:02d}.png") for i in range(1, 13)]
    raw = plist.read_bytes()
    fmt = plistlib.FMT_BINARY if raw.startswith(b"bplist") else plistlib.FMT_XML
    try:
        data = plistlib.loads(raw)
    except Exception as exc:
        fail(f"Info.plist повреждён или не читается: {exc}")

    data["CFBundleDisplayName"] = APP_NAME
    data["CFBundleName"] = APP_NAME
    replaced_main = 0
    for key in ("CFBundleIcons", "CFBundleIcons~ipad"):
        block = data.get(key)
        if not isinstance(block, dict):
            continue
        primary = block.get("CFBundlePrimaryIcon")
        if not isinstance(primary, dict):
            continue
        names = primary.get("CFBundleIconFiles", [])
        if isinstance(names, list):
            replaced_main += replace_icon_files(app, names, main_icon)

    # Keep Telegram's icon metadata intact. This avoids breaking asset-catalog
    # and alternate-icon declarations on builds with a different plist layout.
    alt_count = 0
    icons = data.get("CFBundleIcons", {})
    alt = icons.get("CFBundleAlternateIcons", {}) if isinstance(icons, dict) else {}
    if isinstance(alt, dict):
        for index, key in enumerate(ALT_ORDER):
            entry = alt.get(key)
            if not isinstance(entry, dict):
                print(f"WARNING: альтернативная иконка отсутствует в Info.plist: {key}")
                continue
            names = entry.get("CFBundleIconFiles", [])
            if isinstance(names, list):
                alt_count += replace_icon_files(app, names, alternatives[index])

    # Fallback for Telegram builds that reference icon files through generated names.
    if replaced_main == 0:
        print("WARNING: loose primary icon files were not found; app may use Assets.car")
    if alt_count == 0:
        print("WARNING: no loose alternate icon PNGs were replaced")

    plist.write_bytes(plistlib.dumps(data, fmt=fmt, sort_keys=False))
    localized = patch_localized_names(app)
    print(f"OK: renamed app to {APP_NAME}")
    print(f"Primary icon PNGs replaced: {replaced_main}")
    print(f"Alternate icon PNGs replaced: {alt_count}")
    print(f"Localized plist files updated: {localized}")


if __name__ == "__main__":
    main()
