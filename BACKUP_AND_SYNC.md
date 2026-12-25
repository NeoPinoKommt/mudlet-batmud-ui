## Backing Up, Syncing & Restoring Your Data

All personal progress, maps, and settings created by `BatMUD_UI` are stored inside a single portable folder inside your active Mudlet profile (`BatMUD_UI_data/`). Because it contains plain Lua tables and PNGs, you can back it up or move it between machines using any method you prefer (USB drive, `scp`, Git, Dropbox, Google Drive, OneDrive, etc.).

### 1. Locate Your `BatMUD_UI_data` Folder

Run this command inside Mudlet to print the exact path to your `BatMUD_UI_data` folder on any operating system (Windows, Linux, or macOS):

```lua
lua cecho("\n" .. getMudletHomeDir() .. "/BatMUD_UI_data\n")
```

### 2. Flush In-Memory Maps to Disk Before Backing Up

Before copying `BatMUD_UI_data/` to a USB drive, cloud folder, or another PC, run these two commands inside Mudlet so your latest in-memory overworld tiles, POIs, and 2D indoor rooms are written to disk:

```text
worldmap save
mapper export
```

### 3. What Lives Inside `BatMUD_UI_data/`

Copy the entire `BatMUD_UI_data/` folder to back up everything at once:

- `world_tiles.lua` — Explored overworld continent tiles (fog-of-war progress).
- `world_pois.lua` — Saved overworld Points of Interest and dungeon entrance links.
- `mapper_export.lua` — Portable export of all 2D indoor areas, rooms, exits, special exits, and labels.
- `fkey_binds.lua` — Saved custom F-key macros.
- `world_*.png` — Cached overworld map images and tile/POI sprites.
- `maps/` — Optional custom continent background images.

### 4. Restoring or Merging Onto Another Machine

#### Option A: Restoring Onto a Fresh Machine (No Local Map Progress Yet)

1. Close Mudlet on the target machine.
2. Copy your backed-up `BatMUD_UI_data/` folder into the target profile folder (replacing the empty `BatMUD_UI_data/` folder if Mudlet already created one).
3. Open Mudlet and run these commands to import your 2D indoor rooms and reload your overworld tiles:

```text
mapper merge
mapfix
worldmap reload
```

#### Option B: Merging Two Machines That Both Have New Exploration

Never blindly overwrite `world_tiles.lua` or `world_pois.lua` if both machines have new exploration—merge them instead so neither machine's progress is lost:

1. On the target machine, run `worldmap save` and `mapper export local_backup.lua` first to save its local progress.
2. Copy the incoming `world_tiles.lua`, `world_pois.lua`, and `mapper_export.lua` into `BatMUD_UI_data/` (keeping your local `world_tiles.lua` renamed as `world_tiles_local.lua` if combining two separate overworld files).
3. Inside Mudlet, run:

```text
worldmap merge
mapper merge
mapfix
worldmap save
```

*(If you kept `world_tiles_local.lua` or `local_backup.lua`, run `worldmap merge world_tiles_local.lua` and `mapper merge local_backup.lua` as well, then delete the temporary backup files.)*
