# mudlet-batmud-ui (`BatMUD_UI`)

A native Mudlet Geyser UI package for [BatMUD](https://bat.org) powered by BatMUD's Batclient in-band protocol (`bc 1`).

## Features
- **Live Vitals & Cast Bar:** Real-time HP, SP, and EP gauges, spell/skill round progress bar, status alert banner (`STUNNED`, `UNCONSCIOUS`, `DEAD`), and combat target health bar.
- **3×3 Party Formation Grid:** Live party positions (`[1,1]`–`[3,3]`), member HP/SP, status badges, and party exp/hour summary.
- **Live Prot & Buff Timers:** Self-updating `MM:SS` countdown badges for active spells and effects (such as `greater darkness`), plus `[PROT DOWN]` alerts.
- **Side-by-Side City & Wilderness Map:** Cleanly aligned ASCII map and room description with dynamic font scaling.
- **Dedicated Channel & Combat Consoles:** Separates chat channels (`chan_*`) and battle spam (`spec_battle`) from the main window while suppressing prompt spam.

## Requirements & Test Builds
Requires a build of Mudlet with `setCustomEscapeDelimiters()` support from [Mudlet PR #13345](https://github.com) until merged into an official Mudlet release.

You can download and run the pre-built PR test snapshots directly (no installation required—just unzip/extract and run):
- **Windows (64-bit):** [Mudlet-5.1.0-testing-pr13345-62e3f43-windows-64.zip](https://make.mudlet.org/snapshots/feef48/Mudlet-5.1.0-testing-pr13345-62e3f43-windows-64.zip)
- **macOS (Apple Silicon / ARM64):** [Mudlet-5.1.0-testing-pr13345-62e3f43-arm64.dmg](https://make.mudlet.org/snapshots/d4c40b/Mudlet-5.1.0-testing-pr13345-62e3f43-arm64.dmg)
- **Linux (x64 AppImage):** [Mudlet-5.1.0-testing-pr13345-62e3f43-linux-x64.AppImage.tar](https://make.mudlet.org/snapshots/c74b49/Mudlet-5.1.0-testing-pr13345-62e3f43-linux-x64.AppImage.tar)

## Installation
1. Download and launch one of the Mudlet test builds above.
2. Connect to `batmud.bat.org` (port `23`) and log in to your character.
3. Drag and drop **`BatMUD_UI.mpackage`** onto the Mudlet window (or install it via **Package Manager** `Alt+O`).
4. **Disconnect and reconnect (`Alt+R`)** so BatMUD initializes the Batclient protocol stream and populates the side panels, party grid, and prot timers.

## Updating the Package
1. Download the newest **`BatMUD_UI.mpackage`** from [Releases](../../releases).
2. Drag and drop the new `.mpackage` onto the Mudlet window (Mudlet will automatically replace the previous version).
3. **Disconnect and reconnect (`Alt+R`)** to refresh the UI layout and reload all active game state from BatMUD.

## Commands
- **`mapfont <size>`** — Changes the font size of the side-by-side map and room description windows from the command line (for example, `mapfont 10` or `mapfont 12`). Your chosen size is saved automatically across sessions.

## Party Targeting (`@partytarget` / `@target`)
Click any occupied member card in the **3×3 Party Formation Grid** to select (or click again to deselect) your active client-side party target—highlighted with a cyan border.

- **Instant & zero round-trip lag:** Clicking between party members in a chaotic raid updates `BatUI.partyTarget` (and global `partytarget`) locally in 0 ms without sending `party target <name>` commands to the server.
- **Works with every spell, skill, and alias:** Any command containing **`@partytarget`** or **`@target`** (for example, `cast 'cure serious wounds' @partytarget` or `cast 'heal' @target`) automatically substitutes the selected member's name before sending to BatMUD. You can also reference `BatUI.partyTarget` or `partytarget` directly in your own Mudlet Lua scripts and keybindings.
- **Safe fallback:** If you use `@partytarget` or `@target` when no party member is selected yet, `BatUI` warns you locally and blocks sending an incomplete command to the server.

### Party Target Commands
- **`pt`** — Displays your currently selected party target.
- **`pt <name>`** — Manually sets your client-side party target to `<name>`.
- **`pt clear`** — Clears the active party target.

## License & Disclosure
- Released under the **MIT License**.
- Built with assistance from Google Gemini and tested live on BatMUD.
