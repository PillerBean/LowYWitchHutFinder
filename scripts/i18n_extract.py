"""WitchFinder i18n authoring helper.

Collects source strings used via qsTranslate("WitchFinder", "...") in QML and
I18n::t("...") in C++, and emits external Qt .ts catalogs for zh_CN, zh_TW and
en. Chinese source text is the key. Translations live in
scripts/i18n/translations.json; common labels are seeded from SlimeFinder's own
QML dictionaries where an exact match exists.

Usage:
  python scripts/i18n_extract.py --inventory   # seed/merge missing entries
  python scripts/i18n_extract.py --build       # require complete, write i18n/*.ts

The generated .ts files are the Qt translation sources; build-time lrelease
turns them into external i18n/*.qm files. Nothing is embedded in the exe.
"""
import argparse
import json
import os
import re
import sys

try:
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
except Exception:
    pass

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
QML_DIR = os.path.join(ROOT, "src", "ui", "qml")
UI_DIR = os.path.join(ROOT, "src", "ui")
SLIME_I18N = os.path.join(
    os.path.dirname(ROOT), "史莱姆区块查找器", "SlimeFinder", "assets", "i18n"
)
OUT_DIR = os.path.join(ROOT, "i18n")
WORK_DIR = os.path.join(ROOT, "scripts", "i18n")
TRANS_PATH = os.path.join(WORK_DIR, "translations.json")

QML_RE = re.compile(r'qsTranslate\s*\(\s*["\']WitchFinder["\']\s*,\s*"((?:[^"\\]|\\.)*)"\s*\)', re.S)
CPP_RE = re.compile(r'I18n::t\s*\(\s*"((?:[^"\\]|\\.)*)"\s*\)', re.S)


def unescape_c(s: str) -> str:
    out = []
    i = 0
    while i < len(s):
        c = s[i]
        if c == "\\" and i + 1 < len(s):
            n = s[i + 1]
            mapping = {"n": "\n", "t": "\t", "r": "\r", '"': '"', "\\": "\\"}
            if n in mapping:
                out.append(mapping[n])
                i += 2
                continue
            if n == "u" and i + 5 < len(s):
                try:
                    out.append(chr(int(s[i + 2 : i + 6], 16)))
                    i += 6
                    continue
                except ValueError:
                    pass
        out.append(c)
        i += 1
    return "".join(out)


def collect():
    used = []
    seen = set()
    files = []
    for dirpath, _dirs, fns in os.walk(QML_DIR):
        for fn in sorted(fns):
            if fn.endswith(".qml"):
                files.append(os.path.join(dirpath, fn))
    for p in files + [os.path.join(UI_DIR, "qml_bridge.cpp")]:
        text = open(p, encoding="utf-8-sig").read()
        pat = QML_RE if p.endswith(".qml") else CPP_RE
        for m in pat.finditer(text):
            src = unescape_c(m.group(1))
            if src not in seen:
                seen.add(src)
                used.append(src)
        if p.endswith(".qml"):
            for m in re.finditer(r"qsTranslate\s*\(", text):
                snippet = text[m.start() : m.start() + 180].split("\n")[0]
                if not QML_RE.match(text, m.start()):
                    print(
                        f"WARN non-literal qsTranslate in {os.path.relpath(p, ROOT)}: {snippet}",
                        file=sys.stderr,
                    )
    return used


def load_slime():
    en = {}
    tw = {}
    for name, target in (("qml-en-US.json", en), ("qml-zh-TW.json", tw)):
        p = os.path.join(SLIME_I18N, name)
        if os.path.exists(p):
            try:
                target.update(json.load(open(p, encoding="utf-8")))
            except Exception as exc:
                print(f"warn loading {p}: {exc}", file=sys.stderr)
    return en, tw


def placeholders(s):
    return sorted(re.findall(r"%\d+", s))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--inventory", action="store_true")
    ap.add_argument("--build", action="store_true")
    args = ap.parse_args()

    sources = collect()
    data = {}
    if os.path.exists(TRANS_PATH):
        data = json.load(open(TRANS_PATH, encoding="utf-8"))
    en_map, tw_map = {}, {}
    for src in sources:
        v = data.get(src, {})
        if v.get("en"):
            en_map[src] = v["en"]
        if v.get("zh_TW"):
            tw_map[src] = v["zh_TW"]

    sl_en, sl_tw = load_slime()
    missing_en, missing_tw = [], []
    for src in sources:
        if src not in en_map:
            cand = sl_en.get(src)
            if cand and placeholders(cand) == placeholders(src):
                en_map[src] = cand
        if src not in tw_map:
            cand = sl_tw.get(src)
            if cand and placeholders(cand) == placeholders(src):
                tw_map[src] = cand
        if src not in en_map:
            missing_en.append(src)
        if src not in tw_map:
            missing_tw.append(src)

    # Always keep the authoring file updated with all discovered strings and
    # any auto-seeded translations; human/LLM translation fills the blanks.
    os.makedirs(WORK_DIR, exist_ok=True)
    seed = {}
    for src in sources:
        seed[src] = {"en": en_map.get(src, ""), "zh_TW": tw_map.get(src, "")}
    json.dump(seed, open(TRANS_PATH, "w", encoding="utf-8"), ensure_ascii=False, indent=2)

    if args.inventory or not args.build:
        print(
            f"sources: {len(sources)}; missing en: {len(missing_en)}; missing zh_TW: {len(missing_tw)}"
        )
        for title, items in (("missing en", missing_en), ("missing zh_TW", missing_tw)):
            if items:
                print(f"\n--- {title} ---")
                for s in items:
                    print(repr(s))
        print(f"\nwrote authoring file: {TRANS_PATH}")
        return

    if missing_en or missing_tw:
        print(
            f"ERROR: {len(missing_en)} en and {len(missing_tw)} zh_TW translations are missing. "
            f"Fill {TRANS_PATH} and re-run.",
            file=sys.stderr,
        )
        sys.exit(1)

    for src, dst in list(en_map.items()) + list(tw_map.items()):
        if placeholders(src) != placeholders(dst):
            print(f"ERROR placeholder mismatch: {src!r} -> {dst!r}", file=sys.stderr)
            sys.exit(1)

    def esc(s):
        return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")

    for locale, mapping in (("zh_CN", None), ("zh_TW", tw_map), ("en", en_map)):
        lines = [
            '<?xml version="1.0" encoding="utf-8"?>',
            "<!DOCTYPE TS>",
            f'<TS version="2.1" language="{locale}" sourcelanguage="zh_CN">',
            "  <context>",
            "    <name>WitchFinder</name>",
        ]
        for src in sources:
            value = src if locale == "zh_CN" else mapping[src]
            lines += [
                "    <message>",
                f"      <source>{esc(src)}</source>",
                f"      <translation>{esc(value)}</translation>",
                "    </message>",
            ]
        lines += ["  </context>", "</TS>", ""]
        p = os.path.join(OUT_DIR, f"{locale}.ts")
        os.makedirs(OUT_DIR, exist_ok=True)
        with open(p, "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lines))
        print(f"wrote {p} ({len(sources)} messages)")


if __name__ == "__main__":
    main()
