# Knowledge pack

Short Markdown documents the assistant searches before answering.

- `manifest.json`: `{"version": 1, "minFerry": "1.3.0", "files": ["how-it-works/wine.md", ...]}`. `files` are paths relative to this folder; a document's id is its path without `.md`.
- Each document starts with a front-matter block, then the text:

```
---
title: Objects blink or vanish on DirectX 11 games
tags: dx11, shards
---
Body text, a few short paragraphs.
```

- Search scores title hits x3, tag hits x2, body hits x1.
- Settings and Troubleshoot entries are generated from `SettingsCatalog` and `Symptom.guide`, not written here.
- `how-it-works/installing-microsoft-gdk-games` and `how-it-works/windows-vm-utm` are also shown as cards in + ▸ Add Xbox PC
  Game… (Sources/GuideLayout.swift), so they keep its shape: an intro paragraph; headings on lines of their own, ending in
  ":" or starting "Part N:"; "- title: detail" rows; "N. step" lines, with any detail on indented lines under them; any
  other line is a note. A doc that loses the shape shows as plain text there.
