#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
exec /usr/bin/python3 -I - "${1:-}" <<'PY'
import glob, json, os, re, subprocess, sys

def load(path):
    return json.loads(subprocess.run(["plutil", "-convert", "json", "-o", "-", path], capture_output=True, text=True, check=True).stdout)

ENFORCED = {"es", "fr", "it", "pt-BR", "pt-PT", "nl", "id", "vi", "ko", "zh-Hans", "zh-Hant"}
en = load("Resources/en.lproj/Localizable.strings")
source = open("Sources/SettingsCatalog.swift").read()
titles = {t for t in re.findall(r'make\("\w+", english\("((?:[^"\\]|\\.)*)"\)', source) if t in en and len(t) >= 8 and not t.startswith("Microsoft's")}
uses = {t: [k for k, v in en.items() if k != t and re.search(r"(?<![A-Za-z])" + re.escape(t) + r"(?![A-Za-z])", v)] for t in titles}
uses = {t: ks for t, ks in uses.items() if ks}
if len(uses) < 10:
    print("check-titles: found only %d quoted titles; the pattern for SettingsCatalog.swift needs a look" % len(uses)); sys.exit(1)

def plain(s): return s.replace("‏", "").replace("‎", "").casefold()

failed = 0
for folder in sorted(glob.glob("Resources/*.lproj")):
    lang = os.path.basename(folder)[:-6]
    if lang == "en": continue
    tr = load(folder + "/Localizable.strings")
    absent = sorted({x for t, ks in uses.items() for x in [t] + ks if x not in tr})
    if absent:
        print("%s: Localizable.strings lacks %d key(s) check-titles needs, such as “%s”; run Tests/check-lproj.sh %s" % (lang, len(absent), absent[0][:60], lang))
        sys.exit(1)
    bad = [(t, k) for t, ks in uses.items() for k in ks if plain(tr[t]) not in plain(tr[k])]
    if lang in ENFORCED:
        for t, k in bad:
            failed += 1
            print("%s: “%s” should contain its title “%s”" % (lang, tr[k][:70], tr[t]))
    elif bad and sys.argv[1] == "-v":
        for t, k in bad: print("(%s, not enforced) “%s” doesn't contain “%s”" % (lang, tr[k][:60], tr[t]))
print("check-titles: %d quoted titles, %s" % (len(uses), "%d problem(s)" % failed if failed else "OK"))
sys.exit(1 if failed else 0)
PY
