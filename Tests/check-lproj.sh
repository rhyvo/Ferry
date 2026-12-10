#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# -ne 1 || "$1" == "-h" || "$1" == "--help" ]]; then
  sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
fi
lang="${1%.lproj}"
if [[ "$lang" == "en" ]]; then echo "en is the reference: check another language."; exit 2; fi
exec /usr/bin/python3 -I - "$lang" <<'PY'
import json, os, re, subprocess, sys

lang = sys.argv[1]
base, mine = "Resources/en.lproj", "Resources/%s.lproj" % lang
problems = []

def problem(file, text): problems.append("%s: %s" % (file, text))

if not os.path.isdir(mine):
    print("Resources/%s.lproj doesn't exist." % lang)
    sys.exit(1)

def load(folder, name):
    """The file as a dict (read by plutil, which also checks the syntax), or None after reporting why not."""
    path = os.path.join(folder, name)
    if not os.path.exists(path):
        problem(path, "is missing"); return None
    lint = subprocess.run(["plutil", "-lint", path], capture_output=True, text=True)
    if lint.returncode != 0:
        problem(path, "isn't valid: " + (lint.stdout + lint.stderr).strip().replace(path + ": ", "")); return None
    done = subprocess.run(["plutil", "-convert", "json", "-o", "-", path], capture_output=True, text=True)
    if done.returncode != 0:
        problem(path, "can't be read: " + (done.stdout + done.stderr).strip()); return None
    data = json.loads(done.stdout)
    if not data:
        problem(path, "is empty")
    return data

PERCENT = re.compile(r"%(?:([0-9]+)\$)?(@|lld|llu|ld|lu|lf|d|u|f|%)")
CURLY = re.compile(r"\{[A-Za-z][A-Za-z0-9]*\}")

def placeholders(text):
    """["1@", "2lld"]: number and type of each % placeholder, numbered by order where the text doesn't."""
    out, nxt = [], 1
    for m in PERCENT.finditer(text):
        if m.group(2) == "%": continue
        if m.group(1): out.append(m.group(1) + m.group(2))
        else: out.append("%d%s" % (nxt, m.group(2))); nxt += 1
    return sorted(out)

def numbered(text):
    every = len(re.findall(r"%(?!%)(?:[0-9]+\$)?(?:@|lld|llu|ld|lu|lf|d|u|f)", text))
    return every == len(re.findall(r"%[0-9]+\$(?:@|lld|llu|ld|lu|lf|d|u|f)", text))

STRAY = re.compile(r"%[-+#0']*[0-9]*(?:\.[0-9]+)?(?:hh|h|ll|l|q|L|z|t|j)?[diouxXeEfFgGaAcsSpnC@]")

def strays(text):
    """Sequences printf would read as a specifier that aren't Ferry's placeholders: "%0'da" (Turkish "0%" written
    locale-style). English's own, like "100% is", are allowed."""
    return sorted(STRAY.findall(PERCENT.sub("", text)))

CJK = {"ja", "zh-Hans", "zh-Hant"}   # no spaces between words or sentences: these may drop English's edge spaces

def short(text): return "“" + (text if len(text) <= 70 else text[:67] + "…") + "”"

def keys_match(file, english, other):
    missing = [k for k in english if k not in other]
    extra = [k for k in other if k not in english]
    for k in missing: problem(file, "missing key " + short(k))
    for k in extra: problem(file, "key not in English (the key must be English's exactly): " + short(k))

for name in ("Localizable.strings", "InfoPlist.strings"):
    english, other = load(base, name), load(mine, name)
    if english is None or other is None: continue
    file = "%s/%s" % (mine, name)
    keys_match(file, english, other)
    for key, value in other.items():
        if key not in english: continue
        wanted = english[key]
        if not value.strip() and wanted.strip():
            problem(file, "empty text for " + short(key)); continue
        if placeholders(value) != placeholders(wanted):
            problem(file, "%s has placeholders %s, English has %s" % (short(key), placeholders(value) or "none", placeholders(wanted) or "none"))
        elif len(placeholders(value)) > 1 and not numbered(value):
            problem(file, "%s has several placeholders, so number them (%%1$@, %%2$lld)" % short(key))
        if lang not in CJK and (value[:len(value) - len(value.lstrip())] != wanted[:len(wanted) - len(wanted.lstrip())]
                                or value[len(value.rstrip()):] != wanted[len(wanted.rstrip()):]) and wanted != wanted.strip():
            problem(file, "%s must keep English's leading and trailing spaces: %r, not %r" % (short(key), wanted, value))
        extra = list(strays(value))
        for e in strays(wanted):
            if e in extra: extra.remove(e)
        if extra:
            problem(file, "%s has %s, which printf would read as a placeholder; write the percent sign so nothing follows it that way (\"75 %%\" then a space and a letter is also risky: reword)" % (short(key), ", ".join("“%s”" % e for e in extra)))
        ones, wants = value.count("%%"), wanted.count("%%")
        if ones != wants and not (wants == 0 and placeholders(value)):
            problem(file, "%s has %d “%%%%” where English has %d (a text with no placeholder isn't formatted, so %%%% would show twice)" % (short(key), ones, wants))
        if placeholders(value) and "%" in PERCENT.sub("", value):
            problem(file, "%s has a bare %% in a text that is formatted (it has placeholders): write %%%%" % short(key))
        if sorted(CURLY.findall(value)) != sorted(CURLY.findall(wanted)):
            problem(file, "%s has %s, English has %s (keep the {curly} words exactly)" % (short(key), CURLY.findall(value) or "no {curly} words", CURLY.findall(wanted) or "none"))

CATEGORIES = {"zero", "one", "two", "few", "many", "other"}
NEEDED = {"en": {"one", "other"}, "de": {"one", "other"}, "nl": {"one", "other"}, "es": {"one", "other"}, "it": {"one", "other"},
          "fr": {"one", "other"}, "pt-BR": {"one", "other"}, "pt-PT": {"one", "other"}, "tr": {"one", "other"},
          "hi": {"one", "other"}, "ru": {"one", "few", "many", "other"}, "uk": {"one", "few", "many", "other"},
          "pl": {"one", "few", "many", "other"}, "ar": {"zero", "one", "two", "few", "many", "other"}}
TOKEN = re.compile(r"%(?:([0-9]+)\$)?(#@([A-Za-z0-9_]+)@|@|lld|llu|ld|lu|lf|d|u|f)")

def expand(file, key, entry):
    """{category: whole text} and the numbers of the arguments the plural variables take, or None after reporting."""
    fmt = entry.get("NSStringLocalizedFormatKey") if isinstance(entry, dict) else None
    if not isinstance(fmt, str):
        problem(file, short(key) + " has no NSStringLocalizedFormatKey"); return None
    nxt, counters, variables = 1, set(), []
    for m in TOKEN.finditer(fmt):
        number = m.group(1) or str(nxt)
        if not m.group(1): nxt += 1
        if m.group(3): variables.append((m.span(), m.group(3))); counters.add(number)
    if not variables:
        problem(file, short(key) + " has no %#@variable@ in its NSStringLocalizedFormatKey"); return None
    variants = []
    for span, name in variables:
        d = entry.get(name)
        if not (isinstance(d, dict) and d.get("NSStringFormatSpecTypeKey") == "NSStringPluralRuleType" and isinstance(d.get("NSStringFormatValueTypeKey"), str)):
            problem(file, "%s: %s must have NSStringFormatSpecTypeKey NSStringPluralRuleType and a NSStringFormatValueTypeKey" % (short(key), name)); return None
        v = {}
        for category, text in d.items():
            if category.startswith("NSString"): continue
            if category not in CATEGORIES or not isinstance(text, str):
                problem(file, "%s: %s has “%s”, which isn't zero, one, two, few, many or other" % (short(key), name, category)); continue
            v[category] = text
        variants.append(v)
    categories = {}
    for category in set(c for v in variants for c in v):
        text = fmt
        for (a, b), v in reversed(list(zip([s for s, _ in variables], variants))):
            text = text[:a] + v.get(category, v.get("other", "")) + text[b:]
        categories[category] = text
    return categories, counters

pe, pm = load(base, "Localizable.stringsdict"), load(mine, "Localizable.stringsdict")
if pe is not None and pm is not None:
    file = "%s/Localizable.stringsdict" % mine
    keys_match(file, pe, pm)
    needed = NEEDED.get(lang, {"other"})
    for key, entry in pm.items():
        if key not in pe: continue
        got, english = expand(file, key, entry), expand(base + "/Localizable.stringsdict", key, pe[key])
        if got is None or english is None: continue
        categories, _ = got
        if "other" not in categories: problem(file, short(key) + " has no “other”")
        lacking = needed - set(categories)
        if lacking: problem(file, "%s needs %s for this language; add %s" % (short(key), sorted(needed), sorted(lacking)))
        wanted = set(placeholders(key))
        counters = set(w for w in wanted if re.match(r"[0-9]+", w).group(0) in english[1])
        for category, text in categories.items():
            found = set(placeholders(text))
            if not text.strip(): problem(file, "%s (%s) is empty" % (short(key), category))
            elif not found <= wanted or not (wanted - counters) <= found:
                problem(file, "%s (%s) has placeholders %s; the key has %s (the plural number itself may be left out)" % (short(key), category, sorted(found) or "none", sorted(wanted)))
            elif len(wanted) > 1 and found and not numbered(text):
                problem(file, "%s (%s) has several placeholders, so number them (%%1$@, %%2$lld)" % (short(key), category))

if problems:
    print("%s: %d problem%s" % (lang, len(problems), "" if len(problems) == 1 else "s"))
    for p in problems[:200]: print("  " + p)
    if len(problems) > 200: print("  … and %d more" % (len(problems) - 200))
    sys.exit(1)
print("%s: OK" % lang)
PY
