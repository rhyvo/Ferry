# Security

## Supported versions

Only the latest Ferry release gets security fixes, for both Apple silicon and the Intel beta. Ferry tells you when a new version is out (1.1.0 and later).

## Reporting a problem

Please report security problems privately, not in a public issue:

1. Open the **Security** tab of this repository.
2. Click **Report a vulnerability** and describe the problem: what an attacker could do, how to reproduce it, and the Ferry version.

You'll get a reply in the report. Ferry is made by one person, so it may take a few days. Once a fix is released, the report can be made public, with credit to you if you want it.

## What counts

- **Ferry itself:** the app, its helpers, how it downloads and checks engines, components and updates, and how it stores your settings and sign-ins.
- **Not Ferry:** Wine, the engines and the graphics layers come from their own projects; please report problems in them there. Problems in Ferry's own Wine engine go to [rhyvo/ferry-wine](https://github.com/rhyvo/ferry-wine).

Wine isn't a sandbox: a Windows program run through Ferry can reach the files your Mac account can. Run only programs you trust. That's how Wine works, not a security bug in Ferry.
