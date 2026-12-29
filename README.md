# mudlet-batmud-ui (`BatMUD_UI`)

A native Mudlet Geyser UI package for [BatMUD](https://bat.org) powered by BatMUD's Batclient in-band protocol (`bc 1`).

## Features
- **Live Vitals & Cast Bar:** Real-time HP, SP, and EP gauges, spell/skill round progress bar, status alert banner (`STUNNED`, `UNCONSCIOUS`, `DEAD`), and combat target health bar.
- **3×3 Party Formation Grid:** Live party positions (`[1,1]`–`[3,3]`), member HP/SP, status badges, and party exp/hour summary.
- **Live Prot & Buff Timers:** Self-updating `MM:SS` countdown badges for active spells and effects (such as `greater darkness`), plus `[PROT DOWN]` alerts.
- **Side-by-Side City & Wilderness Map:** Cleanly aligned ASCII map and room description with dynamic font scaling.
- **Zero-Setup Indoor 2D Auto-Mapper (`Alt+M`):** Automatically maps dungeons, towns, and indoor buildings in Mudlet's built-in 2D Mapper (`Alt+M`) as you walk—no `start mapping`, `find prompt`, or regex triggers required.
- **Toggleable Overworld Continent Map (`worldmap`):** Floating continent map with live fog-of-war exploration, dual-layer `TLabel` rendering (`500+` markers at 60 FPS), left/right drag-panning, mouse-wheel zoom, right double-click marker removal, and optional full-continent PNG support.
- **2D Mapper Map Preview From Worldmap:** Mapped indoor locations display their worldmap labels left double-clicking a diamond location marker opens Mudlet's 2D Mapper (`Alt+M`) and previews that area's entry/gatehouse room without moving your character in-game.
- **Dedicated Channel & Combat Consoles:** Separates chat channels (`chan_*`) and battle spam (`spec_battle`) from the main window while suppressing prompt spam.

### Requirements

Requires a Mudlet build with custom escape delimiters (PR #13345 - merged) and `TLabel` in-RAM pixel canvas support (PR #13427) (or **Mudlet 5.2.0+** once merged):

* **Option 1 — Permanent Fork Release Builds (`v5.1.0-label-canvas`):**
  * [Download for Windows x64 (`Mudlet-5.1.0-windows-64.zip`)](https://github.com/NeoPinoKommt/Mudlet/releases/download/v5.1.0-label-canvas.2/Mudlet-5.1.0-windows-64.zip)
  * [Download for Raspberry Pi 500+ / Linux ARM64 (`Mudlet-5.1.0-linux-arm64.tar.gz`)](https://github.com/NeoPinoKommt/Mudlet/releases/download/v5.1.0-label-canvas.2/Mudlet-5.1.0-linux-arm64.tar.gz)
  * **Pros:** Direct 1-click downloads that **never expire**, require no GitHub account login, and include a pre-built Raspberry Pi 500+ (`arm64`) binary.
  * **Cons:** Hosted on a personal fork (`NeoPinoKommt/Mudlet` and created there on github workflows) rather than upstream `Mudlet/Mudlet`, and **unsigned** (on Windows, click **More info → Run anyway** on the SmartScreen prompt).

* **Option 2 — Upstream Mudlet PR #13427 CI Builds (Windows / macOS / Linux x64):**
  * [Download for Windows](https://make.mudlet.org/snapshots/da9c52/Mudlet-5.1.0-testing-pr13427-f84d521-windows-64.zip)
  * [Download for macOS](https://make.mudlet.org/snapshots/2c88c9/Mudlet-5.1.0-testing-pr13427-f84d521-arm64.dmg)
  * [Download for Linux](https://make.mudlet.org/snapshots/d9428d/Mudlet-5.1.0-testing-pr13427-f84d521-linux-x64.AppImage.tar)
  * **Pros:** Built directly by upstream `Mudlet/Mudlet` CI and includes **macOS** and **Linux x64** builds.
  * **Cons:** GitHub Actions artifacts **expire after 90 days**, require a GitHub login if downloaded from Actions directly, and are also **unsigned** (SmartScreen prompt on Windows).

* Both options run side-by-side in their own folder without overwriting your stable Mudlet installation.

## Installation
1. Download and launch one of the Mudlet test builds above.
2. Connect to `batmud.bat.org` (port `23`) and log in to your character.
3. Drag and drop **`BatMUD_UI.mpackage`** onto the Mudlet window (or install it via **Package Manager** `Alt+O`).
4. **Disconnect and reconnect (`Alt+R`)** so BatMUD initializes the Batclient protocol stream and populates the side panels, party grid, and prot timers.
5. **If Mudlet Base UI overlaps the right panel on a new profile:** Run `baseui hide` once in the Mudlet command line (remembered across sessions) so `Alt+M` opens Mudlet's standard floating 2D Mapper window cleanly.

## F1–F12 Macro Strip (`fkeys`)
* **12-Box Top Macro Bar:** Displays `F1`–`F12` along the top of the main text window (enabled by default; toggle anytime with **`fkeys`** / **`fkeys on`** / **`fkeys off`**).
* **48-Key Modifier Bank:** Supports **`F1`–`F12`**, **`Shift + F1`–`F12`**, **`Ctrl + F1`–`F12`**, and **`Ctrl + Shift + F1`–`F12`** for MUD commands (semicolon-separated) or inline Lua (`lua:...`).
* **Visual Feedback & Inline Editor:** Pressing any `F1`–`F12` key or left-clicking its box flashes the key (`0.18s`) to confirm execution. **Right-click** any `F1`–`F12` box to open the inline editor with clickable `F1` / `Shift` / `Ctrl` / `Ctrl+Shift` tabs—type a command or `lua:...` and press **Enter** to save (or leave blank / type `clear` to unbind).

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

BatMUD_UI includes a floating continent map (`worldmap`) designed for effortless exploration without slowing down gameplay:

- **How Fog-of-War Exploration Works:** Every continent (`laenor`, `lucentium`, `desolathya`, `ocean`, etc.) starts unexplored in darkness and uncovers itself automatically as you travel. Even while the `worldmap` window is hidden, every step you walk or sail records the surrounding terrain—filtering out wandering animals and monsters so your map stays clean. Want to reveal a wider area at once? Type `map` on the overworld to capture BatMUD's 21×13 glance grid (273 tiles) in a single command.
- **Smooth Pan, Zoom & Crisp Terrain Symbols:** Type `worldmap` to open or close the map window (hidden by default so city crafting or low-end PCs use zero rendering resources). Drag the title bar to move the window, left-drag anywhere on the map to pan, and scroll the mouse wheel (or use `worldmap zoom <0.5-16>`) to zoom smoothly from a continent-wide overview down to individual `8×8` terrain symbols with your red `@` marker at your current spot.
- **Auto-Discovered Locations, Click Info & Double-Click Pins:** Towns, cities, and dungeons you visit are automatically saved and marked with gold diamonds (`world_pois.lua`). Click any marker to display its name and coordinates in the map header bar, or zoom in close to see place names directly on the map (`worldmap labels <auto|on|off>`). Double-click any empty spot to drop a personal `◆ Pin (x, y)` marker, double-click an existing pin to remove it, or use `worldmap pin <name>` and `worldmap unpin` where you stand.
- **Zero-Lag RAM Caching (No Random Disk Access — Pros & Cons):** Explored tiles and pins stay in memory during active travel and are saved to disk only when closing or reopening `worldmap`, switching continents, exiting Mudlet cleanly, or typing `worldmap save`:
  - **Pros:** Zero disk stutter while running, sailing, or zooming, and no constant file rewrites on SSDs or cloud-synced folders (like OneDrive/Dropbox).
  - **Cons:** Unsaved discoveries from the current session are lost if Mudlet crashes or is force-closed—run `worldmap save` (or toggle `worldmap`) after long exploration trips to save a checkpoint, and expect a few extra megabytes of RAM usage per visited continent.
- **Optional Full-Continent PNG Maps:** Prefer a complete map without fog of war? Drop your own PNG files (such as `laenor.png`) into `<Mudlet Profile Folder>/BatMUD_UI_data/maps/` to display them automatically (`worldmap mode auto`), or switch between fog-of-war and custom PNGs anytime with `worldmap mode <auto|fog|png>`. Background exploration keeps recording your personal fog-of-war progress even while viewing a custom PNG (unless you turn it off with `worldmap harvest off`).
- **Update-Safe Map Data:** All explored terrain (`world_tiles.lua`), saved locations (`world_pois.lua`), cached map images (`world_<continent>.png`), and custom `maps/` PNGs live in `<Mudlet Profile Folder>/BatMUD_UI_data/` outside the `BatMUD_UI/` package folder, so updating `BatMUD_UI.mpackage` or upgrading Mudlet never erases your exploration progress.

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
| **`worldmap export [path]`** | Exports all explored overworld tiles and POIs into a single portable `worldmap_export.lua` file (defaults to `BatMUD_UI_data/worldmap_export.lua`). |
| **`worldmap merge [path]`** | Non-destructively merges a `worldmap_export.lua` file or another `BatMUD_UI_data` folder into your active overworld map (defaults to `BatMUD_UI_data/worldmap_export.lua`; adds missing tiles/POIs and upgrades night tiles to daytime without overwriting existing data). |
| **`map`** | Sends `map` to BatMUD and captures the 21×13 glance grid (273 mob-free tiles) onto your overworld fog-of-war map. |
| **`fkeys`** | Toggles the 12-box `F1`–`F12` macro strip at the top of the main window on or off (saved across sessions). |
| **`fkeys <on\|off\|list\|help>`** | Explicitly shows/hides the `F1`–`F12` strip, lists all bound commands (`list`), or prints syntax help (`help`). |
| **`fkey <1-12> <cmd\|lua:...\|clear>`** | Binds a MUD command (`;` separates multiple commands) or inline Lua (`lua:...`) to `F1`–`F12`, or clears it (`clear`). Also supports `fkey shift <1-12> ...`, `fkey ctrl <1-12> ...`, and `fkey ctrl+shift <1-12> ...` (or right-click any `F1`–`F12` box to edit inline). |

### World Map Zoom Behavior

When you zoom far out on the World Map (`worldmap`) to view an entire continent, you may notice a single brief pause (around `0.1–0.3s`) the first time you pass the overview zoom threshold (`0.35x`):

- **Why this design:** Shrinking the `8×8` map tiles directly at far zoom can look jagged, so the effort is to generate a smoother overview image for far zooms and full-continent viewing. That smoothed overview takes a brief moment to calculate once, and is then kept in memory so panning and zooming across already-explored areas do not need to recalculate it.
- **Exploring new areas:** If you walk into brand-new, unexplored rooms while still zoomed way out (`below 0.35x`), the overview image has to recalculate on each new step. Zoom back in (`0.35x` or closer) when exploring uncharted territory so new rooms draw directly without recalculating the overview—and once an area is already explored, the map can stay at any zoom level with no extra overview calculations.

## Worldmap Architecture, 2D Mapper Integration & Performance Notes

* **Dual-Layer Canvas Rendering (`TLabel`):** The overworld map uses two synced `TLabel` pixel canvases (`BatUI_WorldMapCanvas` for terrain tiles and `BatUI_WM_PoiCanvas` for transparent `8×8` gold `◆` POI sprites) driven by `setLabelCanvasView` at 60 FPS (`16 ms` frame coalescing).
* **Constant-Cost Marker Scaling (`500+` POIs):** All discovered and manual `◆` markers are baked onto the single transparent `BatUI_WM_PoiCanvas` overlay, while place names are rendered by a reusable pool of `25` `Geyser.Label` widgets (`BatUI_WM_Pool_1..25`) sorted by distance from the camera center—keeping `8pt` text crisp at any zoom level without creating hundreds of child Qt widgets.
* **2D Mapper Integration & Color-Coded Markers:** Locations with mapped indoor rooms in Mudlet's 2D Mapper (`Alt+M`) display their text labels in **cyan**, while overworld-only regions and custom pins remain **gold**. Left double-clicking a cyan marker opens the 2D Mapper directly at that location's entry or gatehouse room (`roomId` linked automatically when stepping indoors; note that BatMUD cities use `REALM_MAP` for city streets, so only their gatehouse/entrance room appears in `Alt+M`).
* **Mouse Panning & Marker Removal:** Drag with either the **left** or **right** mouse button to pan (`> 3 px` drag threshold prevents accidental clicks). Left double-clicking an empty wilderness tile drops a personal `◆ Pin (x, y)` marker, and **right double-clicking** any marker removes it from `world_pois.lua` without affecting your saved `Alt+M` 2D Mapper rooms (revisiting the location re-links its 2D map automatically).
* **Initial Warm-up Behavior:** On the very first zoom-out on a continent, you may notice a brief one-time micro-stutter while Mudlet allocates the `25` pooled `QLabel` widgets and builds the C++ quarter-scale mipmap cache (`mCanvasQuarterCache` for `zoom < 0.5`). Once warmed up, subsequent panning and zooming reuse those cached buffers with zero per-frame allocations.

## License & Disclosure
- Released under the **MIT License**.
- Built with assistance from Google Gemini and tested live on BatMUD.
