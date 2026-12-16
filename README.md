# mudlet-batmud-ui (`BatMUD_UI`)

A native Mudlet Geyser UI package for [BatMUD](https://bat.org) powered by BatMUD's Batclient in-band protocol (`bc 1`).

## Features
- **Live Vitals & Cast Bar:** Real-time HP, SP, and EP gauges, spell/skill round progress bar, status alert banner (`STUNNED`, `UNCONSCIOUS`, `DEAD`), and combat target health bar.
- **3×3 Party Formation Grid:** Live party positions (`[1,1]`–`[3,3]`), member HP/SP, status badges, and party exp/hour summary.
- **Live Prot & Buff Timers:** Self-updating `MM:SS` countdown badges for active spells and effects (such as `greater darkness`), plus `[PROT DOWN]` alerts.
- **Side-by-Side City & Wilderness Map:** Cleanly aligned ASCII map and room description with dynamic font scaling.
- **Dedicated Channel & Combat Consoles:** Separates chat channels (`chan_*`) and battle spam (`spec_battle`) from the main window while suppressing prompt spam.

## Requirements
Requires a build of Mudlet with `setCustomEscapeDelimiters()` support (see [Mudlet/Mudlet PR](https://github.com) until merged into an official Mudlet release).

## Installation
1. Download **`BatMUD_UI.mpackage`** from the [Releases](../../releases) page.
2. Open Mudlet, connect to `batmud.bat.org` (port `23`), and drag-and-drop **`BatMUD_UI.mpackage`** onto the Mudlet window (or install it via **Package Manager** `Alt+O`).
3. Reconnect (`Alt+R`) to trigger the automatic Batclient protocol handshake.

## Commands
- **`mapfont <size>`** — Changes the font size of the side-by-side map and room description windows from the command line (for example, `mapfont 10` or `mapfont 12`). Your chosen size is saved automatically across sessions.

## License & Disclosure
- Released under the **MIT License**.
- Built with assistance from Google Gemini and tested live on BatMUD.
- Contributions and Pull Requests for additional widgets (clickable exits, custom themes, party targeting) are welcome!
