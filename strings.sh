#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

collect() {
  local dir="$1" repo="$PWD"
  rm -rf "$dir"
  mkdir -p "$dir"
  if ! (cd "$dir" && xcrun swiftc -j8 -swift-version 5 -parse-as-library -target arm64-apple-macos14.0 \
      -emit-localized-strings -emit-localized-strings-path . -c "$repo"/Sources/*.swift -module-name Ferry 2>&1 \
      | grep -E "error:"; exit "${PIPESTATUS[0]}"); then
    echo "Couldn't collect the strings: Sources/ doesn't compile."
    exit 1
  fi
  rm -f "$dir"/*.o
}

if [[ "${1:-}" == "--collect" ]]; then
  collect "$2"
  exit 0
fi

DATA="build/stringsdata"
echo "Collecting strings from Sources/…"
collect "$DATA"
/usr/bin/python3 - "$DATA" <<'PY'
import glob, json, os, plistlib, re, subprocess, sys

data = sys.argv[1]
entries = []   # (file, line, key, comment)
for path in glob.glob(os.path.join(data, "*.stringsdata")):
    doc = json.load(open(path, encoding="utf-8"))
    source = os.path.basename(doc["source"])
    for table, items in doc["tables"].items():
        for e in items:
            if e["key"]:
                entries.append((source, e["location"]["startingLine"], e["key"], e.get("comment") or ""))
entries.sort()

def numbered(key):
    """The English value: the key with its placeholders numbered (%1$@, %2$lld), so other languages can reorder them."""
    n = 0
    def number(m):
        nonlocal n
        if m.group(1) == "%": return "%%"
        n += 1
        return "%%%d$%s" % (n, m.group(1))
    return re.sub(r"%(@|lld|llu|ld|lu|lf|d|u|f|%)", number, key) if re.search(r"%(?!%)(@|lld|llu|ld|lu|lf|d|u|f)", key) else key

def quote(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\t", "\\t") + '"'

def unquote(s):
    out, i = [], 0
    while i < len(s):
        if s[i] == "\\" and i + 1 < len(s):
            out.append({"n": "\n", "t": "\t", '"': '"', "\\": "\\"}.get(s[i + 1], s[i + 1])); i += 2
        else:
            out.append(s[i]); i += 1
    return "".join(out)

def read(path):
    """A .strings file as {key: value}, read by plutil whatever the spacing, comments or line breaks. A file that isn't
    valid .strings stops the script before anything is written: nothing is dropped silently."""
    if not os.path.exists(path): return {}
    done = subprocess.run(["plutil", "-convert", "json", "-o", "-", path], capture_output=True, text=True)
    if done.returncode != 0:
        sys.exit("%s isn't valid .strings, so it was left alone:\n%s" % (path, done.stdout + done.stderr))
    return json.loads(done.stdout)

def plural_keys(lproj):
    """The keys of an lproj's Localizable.stringsdict (the texts with a count, which have no line in Localizable.strings)."""
    path = os.path.join(lproj, "Localizable.stringsdict")
    if not os.path.exists(path): return set()
    with open(path, "rb") as f: return set(plistlib.load(f))

order, seen, comments = [], set(), {}
for source, line, key, comment in entries:
    if comment: comments.setdefault(key, comment)
    if key not in seen:
        seen.add(key); order.append((source, key))

plurals = plural_keys("Resources/en.lproj")

def write(path, values, header):
    lines, last = [header, ""], None
    for source, key in order:
        if key not in values or key in plurals: continue
        if source != last:
            if last is not None: lines.append("")
            lines.append("/* " + source + " */"); last = source
        if key in comments: lines.append("/* " + comments[key].replace("*/", "* /") + " */")
        lines.append(quote(key) + " = " + quote(values[key]) + ";")
    open(path, "w", encoding="utf-8").write("\n".join(lines) + "\n")

write("Resources/en.lproj/Localizable.strings", {k: numbered(k) for _, k in order},
      "/* Ferry's interface in English, made by ./strings.sh from Sources/: don't edit by hand (guide/translations.md). */")
print("en: %d strings, %d with a count (Localizable.stringsdict)" % (len(order) - len(plurals), len(plurals)))
for key in sorted(plurals - set(k for _, k in order)): print("   Localizable.stringsdict has a key Sources/ no longer uses: " + quote(key)[:100])

for lproj in sorted(glob.glob("Resources/*.lproj")):
    lang = os.path.basename(lproj)[:-6]
    path = os.path.join(lproj, "Localizable.strings")
    if lang == "en" or not os.path.exists(path): continue
    have = read(path)
    keys = set(k for _, k in order)
    unused = sorted(set(have) - keys)
    missing = [k for _, k in order if k not in have and k not in plurals]
    write(path, have, "/* Ferry's interface in this language (guide/translations.md). Machine-translated, not yet reviewed. */")
    print("%s: %d strings, %d missing, %d no longer used (dropped)" % (lang, len([k for k in have if k in keys and k not in plurals]), len(missing), len(unused)))
    for k in missing[:20]: print("   missing: " + quote(k)[:100])
    if len(missing) > 20: print("   …")
    for k in sorted(plurals - plural_keys(lproj)): print("   missing in Localizable.stringsdict: " + quote(k)[:100])
PY
