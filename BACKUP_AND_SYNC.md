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
*************************************************************
example backup lua script which can be called from mudlet batmud ui pkg: (backup_cloud.lua)
 
--[[
  Script:  backup_cloud.lua
  Purpose: Flushes live BatMUD_UI overworld and 2D indoor mapper data to disk, then
           copies all portable BatMUD_UI_data files into a destination backup folder
           (such as a cloud-synced folder, USB drive, or local backup directory).

  Setup Before First Use:
    1. Save this file inside your active Mudlet profile's `BatMUD_UI_data/my_scripts/`
       folder (edit with an external text editor, not Mudlet's built-in Script Editor,
       so it never auto-runs on save):
         <MudletProfileDir>/BatMUD_UI_data/my_scripts/backup_cloud.lua
    2. Set `BACKUP_DIR` below to your actual destination folder path:
       - Linux / Raspberry Pi OS example:
           os.getenv("HOME") .. "/your_favorite_cloud_folder/BatMUD_UI_backup"
       - Windows example (forward slashes work natively in Mudlet Lua):
           os.getenv("USERPROFILE") .. "/your_favorite_cloud_folder/BatMUD_UI_backup"

  How to Call from Mudlet:
    1. Direct one-liner in Mudlet's command bar:
         lua dofile(getMudletHomeDir() .. "/BatMUD_UI_data/my_scripts/backup_cloud.lua")

    2. Bind to Shift+Ctrl+F12 using BatMUD_UI's built-in `fkey` command (persists in
       `BatMUD_UI_data/fkey_binds.lua` across sessions and package updates):
         fkey ctrl+shift 12 lua dofile(getMudletHomeDir() .. "/BatMUD_UI_data/my_scripts/backup_cloud.lua")

    3. With the optional `run` alias (`^run (\S+)$`):
         run backup_cloud

  Exact Behavior & Notes:
    - Never auto-runs: Executes only when explicitly invoked by command or hotkey.
    - Immediate visual feedback: Prints `[Backup] Starting disk flush and folder backup...`
      and yields 50ms via `tempTimer` so Mudlet paints the status line before disk I/O runs.
    - Synchronous disk flush first: Calls `BatUI.saveWorldMap()` and `BatUI.exportMapper()`
      so `world_tiles.lua`, `world_pois.lua`, and `mapper_export.lua` are completely written
      and closed on disk before copying begins.
    - Clean filtering: Copies all data files (`world_tiles.lua`, `world_pois.lua`,
      `mapper_export.lua`, `fkey_binds.lua`, `world_*.png`, and `maps/` contents) while
      skipping `.git` and `my_scripts` so script repositories stay separate.
]]

-- Configure your destination folder here (e.g., Dropbox, OneDrive, Google Drive, or USB path)
local HOME = os.getenv("HOME") or os.getenv("USERPROFILE") or getMudletHomeDir()
local BACKUP_DIR = HOME .. "/your_favorite_cloud_folder/BatMUD_UI_backup"

cecho("\n<cyan>[Backup] Starting disk flush and folder backup...\n")

local function ensureDir(path)
  if io.exists(path) then return true end
  local parent = path:match("^(.*)[/\\][^/\\]+$")
  if parent and parent ~= "" and not io.exists(parent) then
    ensureDir(parent)
  end
  return lfs.mkdir(path)
end

local function copyFile(srcPath, dstPath)
  local src, err = io.open(srcPath, "rb")
  if not src then
    return false, err
  end
  local data = src:read("*a")
  src:close()

  local dst, werr = io.open(dstPath, "wb")
  if not dst then
    return false, werr
  end
  dst:write(data)
  dst:close()
  return true
end

local function copyDirRecursive(srcDir, dstDir, skipNames)
  if not ensureDir(dstDir) then
    return 0, "Could not create destination directory: " .. dstDir
  end

  local copied = 0
  for entry in lfs.dir(srcDir) do
    if entry ~= "." and entry ~= ".." and not (skipNames and skipNames[entry]) then
      local srcItem = srcDir .. "/" .. entry
      local dstItem = dstDir .. "/" .. entry
      local attr = lfs.attributes(srcItem)
      if attr and attr.mode == "directory" then
        local subCount, subErr = copyDirRecursive(srcItem, dstItem, skipNames)
        if subErr then return copied, subErr end
        copied = copied + subCount
      elseif attr and attr.mode == "file" then
        local ok, err = copyFile(srcItem, dstItem)
        if not ok then
          return copied, string.format("Failed copying %s: %s", entry, tostring(err))
        end
        copied = copied + 1
      end
    end
  end
  return copied, nil
end

-- Yield 50ms so Mudlet paints the startup message before flushing maps and copying files
tempTimer(0.05, function()
  if BatUI then
    if BatUI.saveWorldMap then
      BatUI.saveWorldMap()
    end
    if BatUI.exportMapper then
      BatUI.exportMapper()
    end
  end

  local srcDir = getMudletHomeDir() .. "/BatMUD_UI_data"
  if not io.exists(srcDir) then
    cecho(string.format("\n<red>[Backup] Source folder not found: %s\n", srcDir))
    return
  end

  local skip = {
    [".git"] = true,
    ["my_scripts"] = true,
  }

  local count, err = copyDirRecursive(srcDir, BACKUP_DIR, skip)
  if err then
    cecho(string.format("\n<red>[Backup] Error: %s\n", err))
  else
    cecho(string.format("<green>[Backup] Copied %d files -> %s\n", count, BACKUP_DIR))
  end
end)

************************************************************

and backup lua script example: (restore_cloud.lua)


--[[
  Script:  restore_cloud.lua
  Purpose: Safely restores and merges BatMUD_UI_data files from a backup folder
           (such as a cloud-synced folder, USB drive, or local backup directory)
           into the active Mudlet profile without losing local map exploration.

  Setup Before First Use:
    1. Save this file inside your active Mudlet profile's `BatMUD_UI_data/my_scripts/`
       folder (edit with an external text editor, not Mudlet's built-in Script Editor,
       so it never auto-runs on save):
         <MudletProfileDir>/BatMUD_UI_data/my_scripts/restore_cloud.lua
    2. Set `BACKUP_DIR` below to match the exact path configured in `backup_cloud.lua`:
       - Linux / Raspberry Pi OS example:
           os.getenv("HOME") .. "/your_favorite_cloud_folder/BatMUD_UI_backup"
       - Windows example (forward slashes work natively in Mudlet Lua):
           os.getenv("USERPROFILE") .. "/your_favorite_cloud_folder/BatMUD_UI_backup"

  How to Call from Mudlet:
    1. Direct one-liner in Mudlet's command bar:
         lua dofile(getMudletHomeDir() .. "/BatMUD_UI_data/my_scripts/restore_cloud.lua")

    2. Optional hotkey binding using BatMUD_UI's built-in `fkey` command (persists in
       `BatMUD_UI_data/fkey_binds.lua` across sessions and package updates):
         fkey ctrl+shift 11 lua dofile(getMudletHomeDir() .. "/BatMUD_UI_data/my_scripts/restore_cloud.lua")

    3. With the optional `run` alias (`^run (\S+)$`):
         run restore_cloud

  Exact Behavior & Safety Guarantees (Prevents Accidental Data Loss):
    - Never auto-runs: Executes only when explicitly invoked by command or hotkey.
    - Verifies backup folder first: Checks that `BACKUP_DIR` exists and contains files
      before touching any local profile data.
    - Immediate visual feedback: Prints `[Restore] Starting safe restore and map merge...`
      and yields 50ms via `tempTimer` so Mudlet paints the status line before disk I/O runs.
    - Protects existing local progress: Before copying incoming files, flushes current
      in-memory maps to disk and saves local copies (`world_tiles_local.lua`,
      `world_pois_local.lua`, `mapper_export_local.lua`) so no local tiles or rooms are
      ever overwritten without merging.
    - Automatic merge & reload order:
        1) Copies incoming backup files into `BatMUD_UI_data/` (skipping `.git` and `my_scripts`).
        2) Reloads `worldmap` with incoming tiles/POIs and merges `world_tiles_local.lua`
           + `world_pois_local.lua` back in so both machines' exploration combine.
        3) Runs `mapper merge` on both incoming `mapper_export.lua` and `mapper_export_local.lua`.
        4) Runs `mapfix` (if an indoor area is active) and `worldmap save` to persist the
           combined dataset, then removes the temporary `*_local.lua` files.
        5) Reloads `fkey_binds.lua` if `BatUI.loadFKeys` is available.
]]

-- Configure your backup source folder here (must match BACKUP_DIR in backup_cloud.lua)
local HOME = os.getenv("HOME") or os.getenv("USERPROFILE") or getMudletHomeDir()
local BACKUP_DIR = HOME .. "/your_favorite_cloud_folder/BatMUD_UI_backup"

cecho("\n<cyan>[Restore] Starting safe restore and map merge...\n")

local function ensureDir(path)
  if io.exists(path) then return true end
  local parent = path:match("^(.*)[/\\][^/\\]+$")
  if parent and parent ~= "" and not io.exists(parent) then
    ensureDir(parent)
  end
  return lfs.mkdir(path)
end

local function copyFile(srcPath, dstPath)
  local src, err = io.open(srcPath, "rb")
  if not src then
    return false, err
  end
  local data = src:read("*a")
  src:close()

  local dst, werr = io.open(dstPath, "wb")
  if not dst then
    return false, werr
  end
  dst:write(data)
  dst:close()
  return true
end

local function copyDirRecursive(srcDir, dstDir, skipNames)
  if not ensureDir(dstDir) then
    return 0, "Could not create destination directory: " .. dstDir
  end

  local copied = 0
  for entry in lfs.dir(srcDir) do
    if entry ~= "." and entry ~= ".." and not (skipNames and skipNames[entry]) then
      local srcItem = srcDir .. "/" .. entry
      local dstItem = dstDir .. "/" .. entry
      local attr = lfs.attributes(srcItem)
      if attr and attr.mode == "directory" then
        local subCount, subErr = copyDirRecursive(srcItem, dstItem, skipNames)
        if subErr then return copied, subErr end
        copied = copied + subCount
      elseif attr and attr.mode == "file" then
        local ok, err = copyFile(srcItem, dstItem)
        if not ok then
          return copied, string.format("Failed copying %s: %s", entry, tostring(err))
        end
        copied = copied + 1
      end
    end
  end
  return copied, nil
end

-- Yield 50ms so Mudlet paints the startup message before disk I/O and map merges run
tempTimer(0.05, function()
  if not io.exists(BACKUP_DIR) then
    cecho(string.format("\n<red>[Restore] Backup folder not found: %s\n", BACKUP_DIR))
    cecho("<yellow>[Restore] Check BACKUP_DIR at the top of restore_cloud.lua and try again.\n")
    return
  end

  local dstDir = getMudletHomeDir() .. "/BatMUD_UI_data"
  ensureDir(dstDir)

  -- 1. Flush current in-memory maps so any unsaved local exploration is captured first
  if BatUI then
    if BatUI.saveWorldMap then BatUI.saveWorldMap() end
    if BatUI.exportMapper then BatUI.exportMapper() end
  end

  -- 2. Preserve existing local map files before copying incoming backup files
  local localBackups = {
    { orig = dstDir .. "/world_tiles.lua",   temp = dstDir .. "/world_tiles_local.lua" },
    { orig = dstDir .. "/world_pois.lua",    temp = dstDir .. "/world_pois_local.lua" },
    { orig = dstDir .. "/mapper_export.lua", temp = dstDir .. "/mapper_export_local.lua" },
  }
  for _, item in ipairs(localBackups) do
    if io.exists(item.orig) then
      copyFile(item.orig, item.temp)
    end
  end

  -- 3. Copy incoming files from BACKUP_DIR into BatMUD_UI_data (never touching .git or my_scripts)
  local skip = {
    [".git"] = true,
    ["my_scripts"] = true,
  }
  local count, err = copyDirRecursive(BACKUP_DIR, dstDir, skip)
  if err then
    cecho(string.format("\n<red>[Restore] Copy failed: %s\n", err))
    return
  end
  if count == 0 then
    cecho(string.format("\n<yellow>[Restore] Backup folder was empty (%s); nothing restored.\n", BACKUP_DIR))
    return
  end

  cecho(string.format("<green>[Restore] Copied %d files from %s\n", count, BACKUP_DIR))

  -- 4. Reload & merge overworld tiles/POIs, 2D indoor rooms, and F-key bindings
  if BatUI then
    if BatUI.loadWorldMap then
      BatUI.loadWorldMap()
    end
    if BatUI.mergeWorldMap and io.exists(dstDir .. "/world_tiles_local.lua") then
      BatUI.mergeWorldMap(dstDir .. "/world_tiles_local.lua")
    end
    if BatUI.mergeMapper then
      if io.exists(dstDir .. "/mapper_export.lua") then
        BatUI.mergeMapper(dstDir .. "/mapper_export.lua")
      end
      if io.exists(dstDir .. "/mapper_export_local.lua") then
        BatUI.mergeMapper(dstDir .. "/mapper_export_local.lua")
      end
    end
    if BatUI.refreshAreaLines then
      BatUI.refreshAreaLines()
    end
    if BatUI.saveWorldMap then
      BatUI.saveWorldMap()
    end
    if BatUI.loadFKeys then
      BatUI.loadFKeys()
    end
  end

  -- 5. Remove temporary local merge files once combined data is saved
  for _, item in ipairs(localBackups) do
    if io.exists(item.temp) then
      os.remove(item.temp)
    end
  end

  cecho("<green>[Restore] Restore and map merge complete!\n")
end)

