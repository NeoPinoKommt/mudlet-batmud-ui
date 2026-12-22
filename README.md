# mudlet-batmud-ui (`BatMUD_UI`)

A native Mudlet Geyser UI package for [BatMUD](https://bat.org) powered by BatMUD's Batclient in-band protocol (`bc 1`).

## Features
- **Live Vitals & Cast Bar:** Real-time HP, SP, and EP gauges, spell/skill round progress bar, status alert banner (`STUNNED`, `UNCONSCIOUS`, `DEAD`), and combat target health bar.
- **3×3 Party Formation Grid:** Live party positions (`[1,1]`–`[3,3]`), member HP/SP, status badges, and party exp/hour summary.
- **Live Prot & Buff Timers:** Self-updating `MM:SS` countdown badges for active spells and effects (such as `greater darkness`), plus `[PROT DOWN]` alerts.
- **Side-by-Side City & Wilderness Map:** Cleanly aligned ASCII map and room description with dynamic font scaling.
- **Zero-Setup Indoor 2D Auto-Mapper (`Alt+M`):** Automatically maps dungeons, towns, and indoor buildings in Mudlet's built-in 2D Mapper (`Alt+M`) as you walk—no `start mapping`, `find prompt`, or regex triggers required.
- **Toggleable Overworld Continent Map (`worldmap`):** Floating, low-resource continent map window with pure-Lua fog-of-war exploration PNG generation, ocean/ferry horizon tracking, and optional user-supplied full continent PNG support.
- **Dedicated Channel & Combat Consoles:** Separates chat channels (`chan_*`) and battle spam (`spec_battle`) from the main window while suppressing prompt spam.

### Requirements

Requires a Mudlet build with custom escape delimiters (PR #13345) and `TLabel` in-RAM pixel canvas support (PR #13427):

- **Pre-built PR Test Builds** (available at the bottom of the [Mudlet PR #13427 page](https://github.com/Mudlet/Mudlet/pull/13427) under **Checks / Artifacts**, or in Mudlet 5.2.0+ once merged):
  - [Download for Windows](https://make.mudlet.org/snapshots/05849c/Mudlet-5.1.0-testing-pr13427-5d7316e-windows-64.zip)
  - [Download for macOS](https://make.mudlet.org/snapshots/90230e/Mudlet-5.1.0-testing-pr13427-5d7316e-arm64.dmg)
  - [Download for Linux](https://make.mudlet.org/snapshots/3eab76/Mudlet-5.1.0-testing-pr13427-5d7316e-linux-x64.AppImage.tar)
- Test builds run side-by-side without overwriting your stable Mudlet installation.


## Installation
1. Download and launch one of the Mudlet test builds above.
2. Connect to `batmud.bat.org` (port `23`) and log in to your character.
3. Drag and drop **`BatMUD_UI.mpackage`** onto the Mudlet window (or install it via **Package Manager** `Alt+O`).
4. **Disconnect and reconnect (`Alt+R`)** so BatMUD initializes the Batclient protocol stream and populates the side panels, party grid, and prot timers.

## Updating the Package
1. Download the newest **`BatMUD_UI.mpackage`** from [Releases](../../releases).
2. Drag and drop the new `.mpackage` onto the Mudlet window (Mudlet will automatically replace the previous version).
3. **Disconnect and reconnect (`Alt+R`)** to refresh the UI layout and reload all active game state from BatMUD.

## Party Targeting (`@partytarget`)
Click any occupied member card in the **3×3 Party Formation Grid** to select (or click again to deselect) your active client-side party target—highlighted with a cyan border.

- **Works with every spell, skill, and alias:** Any command containing **`@partytarget`** (for example, `cast 'cure serious wounds' @partytarget`) automatically substitutes the selected member's name before sending to BatMUD. You can also reference `BatUI.partyTarget` or `partytarget` directly in your own Mudlet Lua scripts and keybindings.
- **Safe fallback:** If you use `@partytarget` when no party member is selected yet, `BatUI` warns you locally and blocks sending an incomplete command to the server.

## Enemy Targeting (`@target` / `@lasttarget`)
`BatMUD_UI` automatically tracks your active combat target from BatMUD's target health bar protocol (code `70`).

- **Auto-sync with combat:** Whenever you fight an enemy or run BatMUD's `target <mob>` command, the sidebar **Target Health Bar** updates and **`@target`** (and **`@lasttarget`**) automatically store the enemy's name (`BatUI.target` / global `target`).
- **Pre-setting & sharing targets while resting:** If your party retreats to rest, `@lasttarget` remembers your previous enemy so a leader can announce it on party channel (for example, `party say Next target: @lasttarget`). Party members can pre-load `@target` locally with **`mt <name>`** (such as `mt orc chieftain`) and bind a Mudlet hotkey to `target @target` or `cast 'lava blast' at @target` to re-engage the instant they step back into the room.
- **Client-side pre-loading:** Pre-setting with `mt <name>` stores `@target` locally and will not update the server's Target Health Bar until you re-engage or send `target <name>` to BatMUD.

## Zero-Setup Indoor 2D Auto-Mapper & Live Location Bar
Normally, Mudlet's generic 2D mapper requires manual prompt detection (`find prompt` / `start mapping`) and text-parsing triggers—which do not work when BatMUD suppresses text prompts in Batclient mode. `BatMUD_UI` solves this by feeding BatMUD's structured room identifiers and exits directly into Mudlet's native 2D Mapper:

- **Instant `Alt+M` Mapping:** Simply press **`Alt+M`** to open Mudlet's 2D Mapper and walk into any dungeon, town, or indoor building (such as Dortlewall or Secladin). Rooms, multi-floor stairs (`up`/`down`), unexplored exit stubs, and special exits (`climb`, `forward`, `backward`, portals) are created and linked automatically as you explore.
- **Clean Separation From Overworld Travel:** Wilderness and continent travel (`REALM_MAP`) is automatically excluded so your indoor dungeon maps stay clean and uncluttered.
- **Unique Room Identification:** Uses BatMUD's server-side room hashes so maze rooms with identical titles never overwrite or stack on top of each other, and separate buildings inside the same town are spaced apart automatically.
- **Live Location & Exp Readout:** The sidebar header bar displays your active continent and `(X, Y)` coordinates on the overworld, your current area and room name indoors, and your unspent experience pool.

## Overworld Continent Map Viewer (`worldmap`)

BatMUD_UI includes a toggleable floating continent map window (`worldmap`) powered by Mudlet's native `TLabel` in-RAM pixel canvas for instant panning, zooming, and low-resource performance:

- **Drag-Pannable & Wheel-Zoomable Window (`worldmap`):** Hidden by default so merchants, crafters, and low-end machines spend zero rendering cycles. When open, drag the title bar to move the window, left-drag the map canvas to pan freely, scroll the mouse wheel (or run `worldmap zoom <0.5-16>`) to zoom smoothly between `0.5x` and `16x`, and click **[X]** or type `worldmap` again to close it.
- **In-RAM Canvas Engine & Crisp 8×8 Terrain Glyphs:** Passively records explored overworld terrain tiles (`#RRGGBB` colors and ASCII symbols) while filtering out wandering animals and aggro mobs, blitting 8×8 terrain glyphs directly onto an in-RAM `QImage` canvas per continent (`laenor`, `lucentium`, `desolathya`, `ocean`, etc.) with nearest-neighbor scaling and a red `@` player marker.
- **RAM-First Persistence (No Random Disk Access — Pros & Cons):** All explored tiles, canvas updates, and pin edits stay purely in RAM during active play and are flushed to disk only when closing/reopening `worldmap`, switching continents, exiting Mudlet cleanly, or running `worldmap save`:
  - **Pros:** Zero random disk I/O or micro-stutters while moving, fighting, or zooming, plus no constant PNG/Lua file rewrites on SSDs or cloud-synced profile folders.
  - **Cons:** Unsaved fog-of-war discoveries and new pins from the current session live in RAM and will be lost if Mudlet crashes or is force-closed abruptly—run `worldmap save` (or toggle `worldmap`) after major exploration runs to checkpoint your progress, and expect slightly higher RAM usage for large continents.
- **21×13 `map` Command Harvesting:** Typing `map` on the overworld arms a one-shot capture of BatMUD's 21×13 glance grid to harvest 273 mob-free tiles at once.
- **Auto-Discovered POIs, Click Inspection & Double-Click Pins:** Automatically marks discovered towns, dungeons, and cities with gold diamond badges (`world_pois.lua`), displays coordinates and place names in the header bar when clicked, and toggles warm-gold POI labels automatically at close zoom levels (or manually via `worldmap labels <auto|on|off>`). Double-click any empty tile to drop a custom `◆ Pin (x, y)` marker, double-click an existing manual pin to remove it, or use `worldmap pin <name>` and `worldmap unpin` at your current coordinates.
- **Optional User-Supplied Continent PNGs:** Drop your own PNG files (such as `laenor.png`) into `<Mudlet Profile Folder>/BatMUD_UI_data/maps/` to display them automatically in `auto` mode (or force them with `worldmap mode png`). Passive terrain harvesting continues in the background by default so your fog-of-war progress stays intact—or disable harvesting completely with `worldmap harvest off`.
- **Update-Safe Storage:** All explored tile data (`world_tiles.lua`), saved locations (`world_pois.lua`), cached fog-of-war canvas images (`world_<continent>.png`), and custom `maps/` PNGs live in `<Mudlet Profile Folder>/BatMUD_UI_data/` outside the `BatMUD_UI/` package folder, so updating `BatMUD_UI.mpackage` or upgrading Mudlet builds never erases your map progress.

## Commands

| Command | Description |
| :--- | :--- |
| **`mapfont <size>`** | Changes the font size of the side-by-side map and room description windows (e.g., `mapfont 10` or `mapfont 12`). Saved automatically across sessions. |
| **`pt`** | Displays your currently selected `@partytarget`. |
| **`pt <name>`** | Manually sets your client-side `@partytarget` to `<name>`. |
| **`pt clear`** | Clears the active `@partytarget`. |
| **`mt`** | Displays your active `@target` and remembered `@lasttarget`. |
| **`mt <name>`** | Manually pre-sets `@target` and `@lasttarget` to `<name>`. |
| **`mt clear`** | Clears both `@target` and `@lasttarget`. |
| **`mapfix`** | Optional fallback to redraw special-exit dotted lines in Mudlet's 2D Mapper (`Alt+M`) for rare edge cases (such as after importing a saved map or editing a different area while standing outside it); normally updates automatically when dragging rooms. |
| **`worldmap`** | Toggles the floating Overworld Continent Map window on or off. |
| **`worldmap zoom <1-10>`** | Sets the overworld map pixel zoom level (clamped between `worldmapMinZoom` and `worldmapMaxZoom` in `config.lua`). |
| **`worldmap mode <auto\|fog\|png>`** | Switches between `auto` (uses user-supplied `maps/<continent>.png` if present, otherwise fog-of-war `.bmp`), `fog` (generated fog-of-war `.bmp`), and `png` (user-supplied PNG only). |
| **`worldmap labels <auto\|on\|off>`** | Controls baked-in gold POI place names on the overworld map (`auto` shows them at zoom levels `8x`–`10x`, `on` always shows them, `off` uses mouse-hover tooltips only). |
| **`worldmap pin <name>`** | Drops a custom gold diamond marker and label at your current overworld `(X, Y)` coordinates. |
| **`worldmap unpin`** | Removes a custom map pin at your current overworld `(X, Y)` coordinates. |
| **`worldmap harvest <on\|off>`** | Enables or disables passive background overworld terrain harvesting. |
| **`worldmap save`** | Immediately saves explored overworld tiles and POIs to disk. |
| **`map`** | Sends `map` to BatMUD and captures the 21×13 glance grid (273 mob-free tiles) onto your overworld fog-of-war map. |

## License & Disclosure
- Released under the **MIT License**.
- Built with assistance from Google Gemini and tested live on BatMUD.
