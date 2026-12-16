# BatMUD_UI for Mudlet

A native Geyser UI package for playing [BatMUD](https://bat.org) on [Mudlet](https://mudlet.org) using BatMUD's Batclient in-band protocol (`bc 1`).

## Features
- **Live Vitals & Cast Bar:** Real-time HP, SP, EP gauges, spell/skill round progress bar, status alert banner (`STUNNED`, `UNCONSCIOUS`, `DEAD`), and combat target health bar.
- **3×3 Party Formation Grid:** Live party positions (`[1,1]`–`[3,3]`), member HP/SP, status badges, and party exp/hour summary.
- **Live Prot & Buff Timers (`64`):** Self-updating `MM:SS` countdown badges for active spells and effects (such as `greater darkness`), plus `[PROT DOWN]` alerts.
- **Side-by-Side City & Wilderness Map:** Cleanly aligned ASCII map and room description with dynamic font scaling (`mapfont <size>`).
- **Dedicated Channel & Combat Consoles:** Separates chat channels (`chan_*`) and battle spam (`spec_battle`) from the main window while suppressing prompt spam.

## Requirements
Requires a build of Mudlet with `setCustomEscapeDelimiters()` support (see [Mudlet PR](YOUR_PR_LINK) until merged into an official Mudlet release).

## Installation
1. Download **`BatMUD_UI.mpackage`** from the [Releases](../../releases) page.
2. Open Mudlet, connect to `batmud.bat.org` (port `23`), and drag-and-drop **`BatMUD_UI.mpackage`** onto the Mudlet window (or install it via **Package Manager** `Alt+O`).
3. Reconnect (`Alt+R`) to trigger the automatic Batclient protocol handshake.

## Commands
- `mapfont <size>` — Adjusts the map and room description font size (e.g., `mapfont 11`) and saves your preference automatically.

## Credits & Disclosure
- Built with assistance from Google Gemini and tested live on BatMUD.
- Contributions and Pull Requests for additional widgets (clickable exits, custom themes, party targeting) are welcome!
