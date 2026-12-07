# Building from source

[← Back to the README](../README.md)

You need Xcode or the Xcode Command Line Tools.

```bash
git clone https://github.com/rhyvo/Ferry.git
cd Ferry
./build.sh
```

`build.sh` compiles Ferry and copies it to `/Applications`. Use `./build.sh --no-install` to only build it into `./build`, or `./make-release.sh` to make a `.dmg`.
