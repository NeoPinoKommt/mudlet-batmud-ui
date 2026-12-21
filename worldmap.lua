BatUI = BatUI or {}
BatUI.WorldMap = BatUI.WorldMap or {
  tiles = {},         -- [continent][x][y] = "RRGGBB:char:D|N"
  pois = {},          -- [continent][key] = { x = x, y = y, name = "Name", manual = bool }
  dirty = {},         -- [continent] = true when new tiles or POIs need saving
  activeCont = nil,   -- currently loaded continent in TImageViewport
  painted = {},       -- [continent][x][y] = last painted val in current viewport session
  zoom = 3,           -- camera zoom multiplier
  mode = "auto",      -- "auto", "fog", or "png"
  labels = "auto",    -- "auto", "on", or "off"
  harvest = true,     -- passive background harvesting toggle
  visible = false,    -- hidden by default for zero resource usage
  hoverText = nil,    -- active click/POI info in header
}

BatUI.WorldMapDir = getMudletHomeDir() .. "/BatMUD_UI_data"
BatUI.WorldMapTilesFile = BatUI.WorldMapDir .. "/world_tiles.lua"
BatUI.WorldMapPoisFile = BatUI.WorldMapDir .. "/world_pois.lua"
BatUI.WorldMapUserPngDir = BatUI.WorldMapDir .. "/maps"
BatUI.WorldMapTilesetFile = BatUI.WorldMapDir .. "/wosetImageViewportClickCallbackrld_tileset.png"

local VIEWPORT_NAME = "BatUI_WorldMapViewport"
local TILE_SIZE = 8

function BatUI.ensureWorldMapDirs()
  if not io.exists(BatUI.WorldMapDir) then
    lfs.mkdir(BatUI.WorldMapDir)
  end
  if not io.exists(BatUI.WorldMapUserPngDir) then
    lfs.mkdir(BatUI.WorldMapUserPngDir)
  end
end

function BatUI.flushActiveViewportPng()
  local cont = BatUI.WorldMap.activeCont
  if not cont or not BatUI.WorldMap.viewportCreated then return end
  if not BatUI.WorldMap.dirty[cont] then return end
  BatUI.ensureWorldMapDirs()
  local outPng = string.format("%s/world_%s.png", BatUI.WorldMapDir, cont)
  saveImageViewport(VIEWPORT_NAME, outPng)
  BatUI.WorldMap.dirty[cont] = false
end

function BatUI.saveWorldMap()
  BatUI.ensureWorldMapDirs()
  BatUI.flushActiveViewportPng()
  table.save(BatUI.WorldMapTilesFile, BatUI.WorldMap.tiles)
  table.save(BatUI.WorldMapPoisFile, BatUI.WorldMap.pois)
end

function BatUI.loadWorldMap()
  BatUI.ensureWorldMapDirs()
  if io.exists(BatUI.WorldMapTilesFile) then
    local loadedTiles = {}
    table.load(BatUI.WorldMapTilesFile, loadedTiles)
    BatUI.WorldMap.tiles = loadedTiles
  end
  if io.exists(BatUI.WorldMapPoisFile) then
    local loadedPois = {}
    table.load(BatUI.WorldMapPoisFile, loadedPois)
    BatUI.WorldMap.pois = loadedPois
  end
end

-- Minimal uncompressed PNG encoder (Lua 5.1 compatible) used once to generate the 8x8 terrain glyph tileset atlas
local function bxor32(a, b)
  local res, p = 0, 1
  for _ = 1, 32 do
    local aa, bb = a % 2, b % 2
    if aa ~= bb then
      res = res + p
    end
    a = math.floor(a / 2)
    b = math.floor(b / 2)
    p = p * 2
  end
  return res
end

local crcTable = {}
for n = 0, 255 do
  local c = n
  for _ = 1, 8 do
    if (c % 2) == 1 then
      c = bxor32(math.floor(c / 2), 0xEDB88320)
    else
      c = math.floor(c / 2)
    end
  end
  crcTable[n] = c
end

local function crc32(str)
  local c = 0xFFFFFFFF
  for i = 1, #str do
    local idx = bxor32(c % 256, str:byte(i))
    c = bxor32(math.floor(c / 256), crcTable[idx])
  end
  return bxor32(c, 0xFFFFFFFF)
end

local function u32be(v)
  return string.char(
    math.floor(v / 16777216) % 256,
    math.floor(v / 65536) % 256,
    math.floor(v / 256) % 256,
    v % 256
  )
end

local function pngChunk(tag, data)
  return u32be(#data) .. tag .. data .. u32be(crc32(tag .. data))
end

local function writeRgbPng(path, w, h, rgbRows)
  local raw = {}
  for y = 1, h do
    raw[#raw + 1] = "\000" .. rgbRows[y]
  end
  local uncompressed = table.concat(raw)
  local zParts = { "\120\001" }
  local pos = 1
  local len = #uncompressed
  local s1, s2 = 1, 0
  for i = 1, len do
    s1 = (s1 + uncompressed:byte(i)) % 65521
    s2 = (s2 + s1) % 65521
  end
  while pos <= len do
    local chunkEnd = math.min(pos + 65534, len)
    local block = uncompressed:sub(pos, chunkEnd)
    local bfinal = (chunkEnd == len) and "\001" or "\000"
    local blen = #block
    local nlen = 65535 - blen
    zParts[#zParts + 1] = bfinal
      .. string.char(blen % 256, math.floor(blen / 256) % 256, nlen % 256, math.floor(nlen / 256) % 256)
      .. block
    pos = chunkEnd + 1
  end
  zParts[#zParts + 1] = u32be(s2 * 65536 + s1)

  local ihdr = u32be(w) .. u32be(h) .. "\008\002\000\000\000"
  local png = "\137PNG\r\n\026\n"
    .. pngChunk("IHDR", ihdr)
    .. pngChunk("IDAT", table.concat(zParts))
    .. pngChunk("IEND", "")

  local f = io.open(path, "wb")
  if not f then return false end
  f:write(png)
  f:close()
  return true
end

-- Complete 5x7 bitmap glyphs for all BatMUD overworld terrain symbols
local TERRAIN_GLYPHS_5X7 = {
  ["f"] = { "01110", "01000", "11110", "01000", "01000", "01000", "01000" },
  ["F"] = { "11111", "10000", "11110", "10000", "10000", "10000", "10000" },
  ["^"] = { "00100", "01010", "10001", "00000", "00000", "00000", "00000" },
  ["~"] = { "00000", "00000", "01010", "10101", "00000", "00000", "00000" },
  ["="] = { "00000", "00000", "11111", "00000", "11111", "00000", "00000" },
  ["#"] = { "01010", "11111", "01010", "01010", "11111", "01010", "00000" },
  ["r"] = { "00000", "00000", "10110", "11001", "10000", "10000", "10000" },
  ["R"] = { "11110", "10001", "11110", "10100", "10010", "10001", "00000" },
  ["+"] = { "00000", "00100", "00100", "11111", "00100", "00100", "00000" },
  ["-"] = { "00000", "00000", "00000", "11111", "00000", "00000", "00000" },
  ["|"] = { "00100", "00100", "00100", "00100", "00100", "00100", "00100" },
  ["/"] = { "00001", "00010", "00100", "00100", "01000", "10000", "00000" },
  ["\\"] = { "10000", "01000", "00100", "00100", "00010", "00001", "00000" },
  ["z"] = { "00000", "00000", "11111", "00010", "00100", "01000", "11111" },
  ["?"] = { "01110", "10001", "00010", "00100", "00100", "00000", "00100" },
  ["."] = { "00000", "00000", "00000", "00000", "00000", "00100", "00000" },
  [","] = { "00000", "00000", "00000", "00000", "00100", "00100", "01000" },
  ["s"] = { "00000", "00000", "01111", "10000", "01110", "00001", "11110" },
  ["S"] = { "01111", "10000", "01110", "00001", "00001", "10001", "01110" },
  ["h"] = { "10000", "10000", "11110", "10001", "10001", "10001", "10001" },
  ["H"] = { "10001", "10001", "11111", "10001", "10001", "10001", "10001" },
  ["b"] = { "10000", "10000", "11110", "10001", "10001", "10001", "11110" },
  ["B"] = { "11110", "10001", "11110", "10001", "10001", "10001", "11110" },
  ["j"] = { "00010", "00000", "00110", "00010", "00010", "10010", "01100" },
  ["J"] = { "00111", "00010", "00010", "00010", "10010", "10010", "01100" },
  ["t"] = { "01000", "11110", "01000", "01000", "01000", "01001", "00110" },
  ["T"] = { "11111", "00100", "00100", "00100", "00100", "00100", "00100" },
  ["c"] = { "00000", "00000", "01110", "10001", "10000", "10001", "01110" },
  ["C"] = { "01110", "10001", "10000", "10000", "10000", "10001", "01110" },
  ["v"] = { "00000", "00000", "10001", "10001", "10001", "01010", "00100" },
  ["V"] = { "10001", "10001", "10001", "10001", "10001", "01010", "00100" },
  ["d"] = { "00001", "00001", "01111", "10001", "10001", "10001", "01111" },
  ["D"] = { "11110", "10001", "10001", "10001", "10001", "10001", "11110" },
  ["p"] = { "00000", "00000", "11110", "10001", "11110", "10000", "10000" },
  ["P"] = { "11110", "10001", "11110", "10000", "10000", "10000", "10000" },
  ["g"] = { "00000", "00000", "01111", "10001", "01111", "00001", "01110" },
  ["G"] = { "01110", "10001", "10000", "10111", "10001", "10001", "01111" },
  ["w"] = { "00000", "00000", "10001", "10001", "10101", "10101", "01010" },
  ["W"] = { "10001", "10001", "10001", "10101", "10101", "11011", "10001" },
  ["m"] = { "00000", "00000", "11010", "10101", "10101", "10001", "10001" },
  ["M"] = { "10001", "11011", "10101", "10101", "10001", "10001", "10001" },
  ["x"] = { "00000", "00000", "10001", "01010", "00100", "01010", "10001" },
  ["o"] = { "00000", "00000", "01110", "10001", "10001", "10001", "01110" },
  ["%"] = { "11001", "11010", "00100", "00100", "01011", "10011", "00000" },
  ["&"] = { "01100", "10010", "10100", "01000", "10101", "10010", "01101" },
  ["@"] = { "01110", "10001", "10111", "10101", "10111", "10000", "01110" },
  ["!"] = { "00100", "00100", "00100", "00100", "00100", "00000", "00100" },
  ["*"] = { "00000", "10101", "01110", "11111", "01110", "10101", "00000" },
  ["y"] = { "00000", "00000", "10001", "10001", "01111", "00001", "01110" },
}

-- Ordered glyph columns and color rows for the 8x8 PNG tileset atlas
local ATLAS_CHARS = {
  " ", "f", "F", "^", "~", "=", "#", "r", "R", "+", "-", "|", "/", "\\", "z", "?", ".", ",",
  "s", "S", "h", "H", "b", "B", "j", "J", "t", "T", "c", "C", "v", "V", "d", "D", "p", "P",
  "g", "G", "w", "W", "m", "M", "x", "o", "%", "&", "@", "!", "*", "y"
}
local ATLAS_CHAR_INDEX = {}
for idx, ch in ipairs(ATLAS_CHARS) do
  ATLAS_CHAR_INDEX[ch] = idx - 1
end

local ATLAS_COLORS = {
  "008000", "00AA00", "00FF00", "808000", "AAAA00", "FFFF00",
  "000080", "0000AA", "0000FF", "008080", "00AAAA", "00FFFF",
  "800000", "AA0000", "FF0000", "880000", "990000", "800080",
  "AA00AA", "FF00FF", "808080", "AAAAAA", "CCCCCC", "FFFFFF",
  "777777", "555555", "336633", "664422", "886633", "446688"
}
local ATLAS_COLOR_INDEX = {}
for idx, hex in ipairs(ATLAS_COLORS) do
  ATLAS_COLOR_INDEX[hex] = idx - 1
end

local function hexToRgbBytes(hex)
  local r = tonumber(hex:sub(1, 2), 16) or 128
  local g = tonumber(hex:sub(3, 4), 16) or 128
  local b = tonumber(hex:sub(5, 6), 16) or 128
  return string.char(r, g, b)
end

local function nearestAtlasColorRow(hex)
  local up = (hex or "808080"):upper()
  if ATLAS_COLOR_INDEX[up] then return ATLAS_COLOR_INDEX[up] end
  local r = tonumber(up:sub(1, 2), 16) or 128
  local g = tonumber(up:sub(3, 4), 16) or 128
  local b = tonumber(up:sub(5, 6), 16) or 128
  local bestIdx, bestDist = 20, math.huge
  for idx, cand in ipairs(ATLAS_COLORS) do
    local cr = tonumber(cand:sub(1, 2), 16)
    local cg = tonumber(cand:sub(3, 4), 16)
    local cb = tonumber(cand:sub(5, 6), 16)
    local d = (r - cr) ^ 2 + (g - cg) ^ 2 + (b - cb) ^ 2
    if d < bestDist then
      bestDist = d
      bestIdx = idx - 1
    end
  end
  ATLAS_COLOR_INDEX[up] = bestIdx
  return bestIdx
end

function BatUI.ensureTilesetAtlas()
  BatUI.ensureWorldMapDirs()
  if io.exists(BatUI.WorldMapTilesetFile) then return true end

  local cols = #ATLAS_CHARS
  local rows = #ATLAS_COLORS
  local w = cols * TILE_SIZE
  local h = rows * TILE_SIZE
  local bgRgb = "\022\024\029" -- #16181D dark backing behind glyphs
  local rgbRows = {}

  for rowIdx = 1, rows do
    local fgRgb = hexToRgbBytes(ATLAS_COLORS[rowIdx])
    for py = 0, TILE_SIZE - 1 do
      local rowPixels = {}
      for colIdx = 1, cols do
        local ch = ATLAS_CHARS[colIdx]
        local glyph = TERRAIN_GLYPHS_5X7[ch]
        for px = 0, TILE_SIZE - 1 do
          local lit = false
          if glyph and px >= 1 and px <= 5 and py >= 0 and py <= 6 then
            lit = (glyph[py + 1]:sub(px, px) == "1")
          elseif not glyph and px >= 1 and px <= 6 and py >= 1 and py <= 6 then
            lit = true
          end
          rowPixels[#rowPixels + 1] = lit and fgRgb or bgRgb
        end
      end
      rgbRows[#rgbRows + 1] = table.concat(rowPixels)
    end
  end

  return writeRgbPng(BatUI.WorldMapTilesetFile, w, h, rgbRows)
end

function BatUI.markWorldMapDirty(cont)
  BatUI.WorldMap.dirty[cont] = true
  if BatUI.worldmapSaveTimerId then
    killTimer(BatUI.worldmapSaveTimerId)
  end
  BatUI.worldmapSaveTimerId = tempTimer(2.0, function()
    BatUI.saveWorldMap()
  end)
end

function BatUI.addWorldPoi(continent, x, y, name, isManual)
  if not continent or not x or not y or not name or name == "" then return end
  local cont = continent:lower()
  BatUI.WorldMap.pois[cont] = BatUI.WorldMap.pois[cont] or {}
  local cleanName = name:gsub("^%l", string.upper)

  if not isManual then
    for _, existingPoi in pairs(BatUI.WorldMap.pois[cont]) do
      if existingPoi.name:lower() == cleanName:lower() then
        local dist = math.max(math.abs(existingPoi.x - x), math.abs(existingPoi.y - y))
        if dist <= 15 then
          return
        end
      end
    end
  end

  local key = string.format("%d,%d", x, y)
  local existing = BatUI.WorldMap.pois[cont][key]
  if existing and existing.manual and not isManual then return end
  if not existing or existing.name ~= cleanName or existing.manual ~= (isManual == true) then
    BatUI.WorldMap.pois[cont][key] = { x = x, y = y, name = cleanName, manual = (isManual == true) }
    BatUI.markWorldMapDirty(cont)
    BatUI.saveWorldMap()
    if BatUI.WorldMap.visible and BatUI.WorldMap.activeCont == cont and BatUI.syncWorldMapMarkers then
      BatUI.syncWorldMapMarkers(cont)
    end
  end
end

function BatUI.removeWorldPoi(continent, x, y)
  if not continent or not x or not y then return false end
  local cont = continent:lower()
  local key = string.format("%d,%d", x, y)
  if BatUI.WorldMap.pois[cont] and BatUI.WorldMap.pois[cont][key] then
    BatUI.WorldMap.pois[cont][key] = nil
    BatUI.markWorldMapDirty(cont)
    if BatUI.WorldMap.viewportCreated and BatUI.WorldMap.activeCont == cont then
      removeImageViewportMarker(VIEWPORT_NAME, "poi_" .. key)
    end
    return true
  end
  return false
end

function BatUI.recordTravelCoord(continent, x, y)
  if not BatUI.WorldMap.harvest or not continent or not x or not y then return end
  local cont = continent:lower()
  BatUI.WorldMap.tiles[cont] = BatUI.WorldMap.tiles[cont] or {}
  local mapGrid = BatUI.WorldMap.tiles[cont]
  mapGrid[x] = mapGrid[x] or {}
  if not mapGrid[x][y] then
    mapGrid[x][y] = "777777:r:N"
    BatUI.markWorldMapDirty(cont)
    if BatUI.WorldMap.visible and BatUI.WorldMap.activeCont == cont and BatUI.paintSingleWorldTile then
      BatUI.paintSingleWorldTile(cont, x, y, "777777:r:N")
    end
  end
end

local MOB_COLORS = {
  ["00FF00"] = true, ["FF0000"] = true, ["FF3333"] = true,
  ["00FFFF"] = true, ["FF00FF"] = true, ["FFFFFF"] = true,
}

local function applyHarvestedTile(cont, tx, ty, cell)
  local mapGrid = BatUI.WorldMap.tiles[cont]
  mapGrid[tx] = mapGrid[tx] or {}
  local prev = mapGrid[tx][ty]
  local prevLocked = prev and prev:sub(10, 10) == "D"
  local isNightRed = (cell.color == "990000" or cell.color == "AA0000" or cell.color == "FF0000" or cell.color == "880000")
  local lockTag = isNightRed and "N" or "D"
  local val = cell.color .. ":" .. cell.ch .. ":" .. lockTag

  if not prevLocked and prev ~= val then
    mapGrid[tx][ty] = val
    if BatUI.WorldMap.visible and BatUI.WorldMap.activeCont == cont and BatUI.paintSingleWorldTile then
      BatUI.paintSingleWorldTile(cont, tx, ty, val)
    end
    return true
  end
  return false
end

function BatUI.harvestSpecMap(rawBody)
  if not BatUI.WorldMap.harvest then return end
  if not rawBody or rawBody:find("NoMapSupport", 1, true) then return end

  local loc = BatUI.State and BatUI.State.location
  if not loc or loc.indoors or not loc.continent or not loc.x or not loc.y then return end

  local gridRows = {}
  local centerRowIdx = nil
  for line in rawBody:gmatch("[^\r\n]+") do
    local inner = line:match("^[|<](.-)[|>]")
    if inner then
      local cells = {}
      local curColor = "808080"
      local hasStar = false
      local i = 1
      while i <= #inner do
        local hex = inner:match("^#(%x%x%x%x%x%x)", i)
        if hex then
          curColor = hex:upper()
          i = i + 7
        elseif inner:sub(i, i + 1) == "#r" then
          curColor = "808080"
          i = i + 2
        else
          local ch = inner:sub(i, i)
          if ch == "*" then hasStar = true end
          table.insert(cells, { ch = ch, color = curColor })
          i = i + 1
        end
      end
      if #cells == 19 then
        table.insert(gridRows, cells)
        if hasStar then
          centerRowIdx = #gridRows
        end
      end
    end
  end

  if not centerRowIdx then return end

  loc.lastOverworldX = loc.x
  loc.lastOverworldY = loc.y

  local regionName = rawBody:match("Loc:%s*[^\r\n]+%s+in%s+([^\r\n]+)")
  if regionName then
    regionName = regionName:match("^%s*(.-)%s*$")
    local lowerReg = regionName:lower()
    if regionName ~= "" and not lowerReg:find(loc.continent:lower(), 1, true) then
      BatUI.addWorldPoi(loc.continent, loc.x, loc.y, regionName, false)
    end
  end

  local cont = loc.continent:lower()
  BatUI.WorldMap.tiles[cont] = BatUI.WorldMap.tiles[cont] or {}
  local added = false

  local startRow = math.max(1, centerRowIdx - 2)
  local endRow = math.min(#gridRows, centerRowIdx + 2)
  for r = startRow, endRow do
    local dy = r - centerRowIdx
    local row = gridRows[r]
    for c = 1, 19 do
      local cell = row[c]
      if cell and cell.ch ~= " " and cell.ch ~= "*" and not MOB_COLORS[cell.color] then
        if applyHarvestedTile(cont, loc.x + (c - 10), loc.y + dy, cell) then
          added = true
        end
      end
    end
  end

  if added then
    BatUI.markWorldMapDirty(cont)
  end
end

function BatUI.harvestBigMap(coloredRows)
  if not BatUI.WorldMap.harvest or not coloredRows or #coloredRows < 13 then return end

  local loc = BatUI.State and BatUI.State.location
  if not loc or loc.indoors or not loc.continent or not loc.x or not loc.y then return end

  local centerRow = coloredRows[7]
  if not centerRow or not centerRow[11] or centerRow[11].ch ~= "*" then return end

  local cont = loc.continent:lower()
  BatUI.WorldMap.tiles[cont] = BatUI.WorldMap.tiles[cont] or {}
  local added = false

  for r = 1, 13 do
    local dy = r - 7
    local row = coloredRows[r]
    if row and #row == 21 then
      for c = 1, 21 do
        local cell = row[c]
        if cell and cell.ch ~= " " and cell.ch ~= "*" then
          if applyHarvestedTile(cont, loc.x + (c - 11), loc.y + dy, cell) then
            added = true
          end
        end
      end
    end
  end

  if added then
    BatUI.markWorldMapDirty(cont)
    if BatUI.WorldMap.visible and BatUI.scheduleWorldMapRefresh then
      BatUI.scheduleWorldMapRefresh()
    end
  end
end

local DEFAULT_CANVAS_TILES = 512
local MAX_CANVAS_TILES = 2048 -- hard cap: 2048 * 8 = 16384 px (~1 GB max)

local function computeContinentBounds(cont)
  local minX, minY = math.huge, math.huge
  local maxX, maxY = -math.huge, -math.huge

  local function includeCoord(x, y)
    if not x or not y then return end
    if x < minX then minX = x end
    if y < minY then minY = y end
    if x > maxX then maxX = x end
    if y > maxY then maxY = y end
  end

  local loc = BatUI.State and BatUI.State.location
  if loc and loc.continent and loc.continent:lower() == cont then
    includeCoord(loc.x, loc.y)
  end
  for tx, colTbl in pairs(BatUI.WorldMap.tiles[cont] or {}) do
    local nx = tonumber(tx)
    if nx and type(colTbl) == "table" then
      for ty in pairs(colTbl) do
        local ny = tonumber(ty)
        if ny then includeCoord(nx, ny) end
      end
    end
  end
  for _, poi in pairs(BatUI.WorldMap.pois[cont] or {}) do
    includeCoord(poi.x, poi.y)
  end

  if minX == math.huge then
    return 0, 0, DEFAULT_CANVAS_TILES, DEFAULT_CANVAS_TILES
  end

  local pad = 128
  local ox = math.max(0, minX - pad)
  local oy = math.max(0, minY - pad)
  local w = math.min(MAX_CANVAS_TILES, math.max(DEFAULT_CANVAS_TILES, (maxX - ox) + pad))
  local h = math.min(MAX_CANVAS_TILES, math.max(DEFAULT_CANVAS_TILES, (maxY - oy) + pad))
  return ox, oy, w, h
end

function BatUI.tileToCanvasPx(cont, tx, ty)
  local b = BatUI.WorldMap.bounds and BatUI.WorldMap.bounds[cont]
  local ox = b and b.ox or 0
  local oy = b and b.oy or 0
  return (tx - ox) * TILE_SIZE, (ty - oy) * TILE_SIZE
end

function BatUI.canvasPxToTile(cont, px, py)
  local b = BatUI.WorldMap.bounds and BatUI.WorldMap.bounds[cont]
  local ox = b and b.ox or 0
  local oy = b and b.oy or 0
  return ox + math.floor(px / TILE_SIZE), oy + math.floor(py / TILE_SIZE)
end

function BatUI.paintSingleWorldTile(cont, x, y, rawVal)
  if not BatUI.WorldMap.viewportCreated or BatUI.WorldMap.activeCont ~= cont then return end
  if not rawVal then return end

  local b = BatUI.WorldMap.bounds and BatUI.WorldMap.bounds[cont]
  if not b or x < b.ox or y < b.oy or x >= (b.ox + b.w) or y >= (b.oy + b.h) then
    BatUI.loadContinentIntoViewport(cont, true)
    return
  end

  BatUI.WorldMap.painted[cont] = BatUI.WorldMap.painted[cont] or {}
  BatUI.WorldMap.painted[cont][x] = BatUI.WorldMap.painted[cont][x] or {}
  if BatUI.WorldMap.painted[cont][x][y] == rawVal then return end

  if not BatUI.ensureTilesetAtlas() then return end

  local hex = rawVal:sub(1, 6)
  local ch = (#rawVal >= 8) and rawVal:sub(8, 8) or " "
  local colIdx = ATLAS_CHAR_INDEX[ch] or 0
  local rowIdx = nearestAtlasColorRow(hex)
  local destX, destY = BatUI.tileToCanvasPx(cont, x, y)

  if paintImageViewportTile(VIEWPORT_NAME, destX, destY, BatUI.WorldMapTilesetFile, colIdx * TILE_SIZE, rowIdx * TILE_SIZE, TILE_SIZE, TILE_SIZE) then
    BatUI.WorldMap.painted[cont][x][y] = rawVal
  end
end

function BatUI.loadContinentIntoViewport(cont, forceRepaint)
  cont = (cont or ""):lower()
  if cont == "" or not BatUI.WorldMap.viewportCreated then return end

  if next(BatUI.WorldMap.tiles) == nil and BatUI.loadWorldMap then
    BatUI.loadWorldMap()
  end

  if BatUI.WorldMap.activeCont and BatUI.WorldMap.activeCont ~= cont then
    BatUI.flushActiveViewportPng()
  end

  local mode = BatUI.WorldMap.mode or "auto"
  local userPng = string.format("%s/%s.png", BatUI.WorldMapUserPngDir, cont)
  local fogPng = string.format("%s/world_%s.png", BatUI.WorldMapDir, cont)

  if (mode == "png" or (mode == "auto" and io.exists(userPng))) and io.exists(userPng) then
    BatUI.WorldMap.bounds = BatUI.WorldMap.bounds or {}
    BatUI.WorldMap.bounds[cont] = { ox = 0, oy = 0, w = MAX_CANVAS_TILES, h = MAX_CANVAS_TILES }
    setImageViewportSource(VIEWPORT_NAME, userPng)
    BatUI.WorldMap.activeCont = cont
    BatUI.WorldMap.usingUserPng = true
    BatUI.syncWorldMapMarkers(cont)
    return
  end

  local ox, oy, maxTilesX, maxTilesY = computeContinentBounds(cont)
  local prevB = BatUI.WorldMap.bounds and BatUI.WorldMap.bounds[cont]
  local originChanged = (not prevB) or prevB.ox ~= ox or prevB.oy ~= oy or prevB.w ~= maxTilesX or prevB.h ~= maxTilesY

  BatUI.WorldMap.bounds = BatUI.WorldMap.bounds or {}
  BatUI.WorldMap.bounds[cont] = { ox = ox, oy = oy, w = maxTilesX, h = maxTilesY }
  local canvasPxW = maxTilesX * TILE_SIZE
  local canvasPxH = maxTilesY * TILE_SIZE

  BatUI.WorldMap.usingUserPng = false
  local needsFullBake = forceRepaint or originChanged or not io.exists(fogPng)
  if not needsFullBake then
    setImageViewportSource(VIEWPORT_NAME, fogPng, canvasPxW, canvasPxH)
  else
    setImageViewportSource(VIEWPORT_NAME, "", canvasPxW, canvasPxH)
  end

  BatUI.WorldMap.activeCont = cont
  BatUI.WorldMap.painted[cont] = {}

  if needsFullBake and BatUI.ensureTilesetAtlas() then
    local mapGrid = BatUI.WorldMap.tiles[cont] or {}
    local bakedAny = false
    for tx, colTbl in pairs(mapGrid) do
      local nx = tonumber(tx)
      if nx and nx >= ox and nx < (ox + maxTilesX) and type(colTbl) == "table" then
        local destX = (nx - ox) * TILE_SIZE
        for ty, rawVal in pairs(colTbl) do
          local ny = tonumber(ty)
          if ny and ny >= oy and ny < (oy + maxTilesY) and type(rawVal) == "string" then
            local hex = rawVal:sub(1, 6)
            local ch = (#rawVal >= 8) and rawVal:sub(8, 8) or " "
            local colIdx = ATLAS_CHAR_INDEX[ch] or 0
            local rowIdx = nearestAtlasColorRow(hex)
            paintImageViewportTile(VIEWPORT_NAME, destX, (ny - oy) * TILE_SIZE, BatUI.WorldMapTilesetFile, colIdx * TILE_SIZE, rowIdx * TILE_SIZE, TILE_SIZE, TILE_SIZE)
            BatUI.WorldMap.painted[cont][nx] = BatUI.WorldMap.painted[cont][nx] or {}
            BatUI.WorldMap.painted[cont][nx][ny] = rawVal
            bakedAny = true
          end
        end
      end
    end
    if bakedAny then
      BatUI.WorldMap.dirty[cont] = true
    end
  end

  BatUI.syncWorldMapMarkers(cont)
end

function BatUI.syncWorldMapMarkers(cont)
  if not BatUI.WorldMap.viewportCreated then return end
  cont = (cont or BatUI.WorldMap.activeCont or ""):lower()
  if cont == "" then return end

  if next(BatUI.WorldMap.pois) == nil and BatUI.loadWorldMap then
    BatUI.loadWorldMap()
  end

  for id in pairs(BatUI.WorldMap.renderedMarkerIds or {}) do
    removeImageViewportMarker(VIEWPORT_NAME, id)
  end
  BatUI.WorldMap.renderedMarkerIds = {}

  local mode = BatUI.WorldMap.labels or "auto"
  local showText = (mode ~= "off")
  local half = math.floor(TILE_SIZE / 2)

  for key, poi in pairs(BatUI.WorldMap.pois[cont] or {}) do
    local id = "poi_" .. key
    local cx, cy = BatUI.tileToCanvasPx(cont, poi.x, poi.y)
    local label = showText and ("◆ " .. poi.name) or "◆"
    if addImageViewportMarker(VIEWPORT_NAME, id, cx + half, cy + half, label, true) then
      BatUI.WorldMap.renderedMarkerIds[id] = true
    end
  end
  BatUI.updatePlayerMarker()
end

function BatUI.updatePlayerMarker()
  if not BatUI.WorldMap.viewportCreated then return end
  local loc = BatUI.State and BatUI.State.location
  local cont = (loc and loc.continent and loc.continent:lower()) or ""
  if cont == "" or cont ~= BatUI.WorldMap.activeCont or not loc.x or not loc.y then
    removeImageViewportMarker(VIEWPORT_NAME, "player")
    return
  end

  local b = BatUI.WorldMap.bounds and BatUI.WorldMap.bounds[cont]
  if not b or loc.x < b.ox or loc.y < b.oy or loc.x >= (b.ox + b.w) or loc.y >= (b.oy + b.h) then
    BatUI.loadContinentIntoViewport(cont, true)
    return
  end

  local half = math.floor(TILE_SIZE / 2)
  local cx, cy = BatUI.tileToCanvasPx(cont, loc.x, loc.y)
  addImageViewportMarker(VIEWPORT_NAME, "player", cx + half, cy + half, "@", true)
end

function BatUI.buildWorldMapWindow()
  if BatUI.GUI.worldMapWin then return end

  local savedX = BatUI.WorldMap.winX or 160
  local savedY = BatUI.WorldMap.winY or 90
  local winW, winH = 540, 480

  BatUI.GUI.worldMapWin = Geyser.Container:new({
    name = "BatUI_WorldMapWindow",
    x = savedX, y = savedY,
    width = winW .. "px", height = winH .. "px",
  })

  BatUI.GUI.worldMapBg = Geyser.Label:new({
    name = "BatUI_WorldMapBg",
    x = 0, y = 0,
    width = "100%", height = "100%",
  }, BatUI.GUI.worldMapWin)
  BatUI.GUI.worldMapBg:setStyleSheet("background-color: #0d0f14; border: 2px solid #4c566a; border-radius: 4px;")

  BatUI.GUI.worldMapHeader = Geyser.Label:new({
    name = "BatUI_WorldMapHeader",
    x = "2px", y = "2px",
    width = "-34px", height = "28px",
  }, BatUI.GUI.worldMapWin)
  BatUI.GUI.worldMapHeader:setStyleSheet("background-color: #16181d; border-bottom: 1px solid #2e3440; color: #eceff4; font-size: 9pt; padding-left: 8px;")
  BatUI.GUI.worldMapHeader:echo("Overworld Map")

  local dragging = false
  local dragOffsetX, dragOffsetY = 0, 0
  BatUI.GUI.worldMapHeader:setClickCallback(function(event)
    dragging = true
    dragOffsetX = event.x
    dragOffsetY = event.y
  end)
  BatUI.GUI.worldMapHeader:setMoveCallback(function(event)
    if not dragging then return end
    local newX = math.max(0, BatUI.GUI.worldMapWin.get_x() + (event.x - dragOffsetX))
    local newY = math.max(0, BatUI.GUI.worldMapWin.get_y() + (event.y - dragOffsetY))
    BatUI.WorldMap.winX = newX
    BatUI.WorldMap.winY = newY
    BatUI.GUI.worldMapWin:move(newX, newY)
    moveWindow(VIEWPORT_NAME, newX + 2, newY + 30)
  end)
  BatUI.GUI.worldMapHeader:setReleaseCallback(function()
    dragging = false
  end)

  BatUI.GUI.worldMapCloseBtn = Geyser.Label:new({
    name = "BatUI_WorldMapCloseBtn",
    x = "-32px", y = "2px",
    width = "30px", height = "28px",
  }, BatUI.GUI.worldMapWin)
  BatUI.GUI.worldMapCloseBtn:setStyleSheet("background-color: #3b1d22; border-bottom: 1px solid #2e3440; color: #eceff4; font-weight: bold;")
  BatUI.GUI.worldMapCloseBtn:echo("<center>X</center>")
  BatUI.GUI.worldMapCloseBtn:setClickCallback(function()
    BatUI.toggleWorldMap(false)
  end)

  createImageViewport(VIEWPORT_NAME, savedX + 2, savedY + 30, winW - 4, winH - 32)
  BatUI.WorldMap.viewportCreated = true

  local lastClickTime = 0
  local lastClickTx, lastClickTy = nil, nil

  setImageViewportClickCallback(VIEWPORT_NAME, function(markerId, mapX, mapY, button)
    local cont = BatUI.WorldMap.activeCont or "laenor"
    local tx, ty = BatUI.canvasPxToTile(cont, mapX, mapY)
    local now = os.clock()

    if button == "left" and lastClickTx == tx and lastClickTy == ty and (now - lastClickTime) <= 0.40 then
      lastClickTime = 0
      lastClickTx, lastClickTy = nil, nil

      local key = string.format("%d,%d", tx, ty)
      local existing = BatUI.WorldMap.pois[cont] and BatUI.WorldMap.pois[cont][key]
      if existing and existing.manual then
        BatUI.removeWorldPoi(cont, tx, ty)
        BatUI.WorldMap.hoverText = string.format("<span style='color:#ebcb8b'>Removed pin at (%d, %d)</span>", tx, ty)
      else
        local pinName = string.format("Pin (%d, %d)", tx, ty)
        BatUI.addWorldPoi(cont, tx, ty, pinName, true)
        BatUI.WorldMap.hoverText = string.format("<span style='color:#a3be8c'>Pinned (%d, %d)</span>", tx, ty)
      end
      BatUI.updateWorldMapHeader()
      return
    end

    if button == "left" then
      lastClickTime = now
      lastClickTx, lastClickTy = tx, ty
    end

    local infoText
    if markerId and markerId:sub(1, 4) == "poi_" then
      local key = markerId:sub(5)
      local poi = BatUI.WorldMap.pois[cont] and BatUI.WorldMap.pois[cont][key]
      if poi then
        infoText = string.format("<span style='color:#ebcb8b'>%s (%d, %d)</span>", poi.name, poi.x, poi.y)
      end
    end

    if not infoText then
      infoText = string.format("<span style='color:#88c0d0'>Clicked (%s): (%d, %d)</span>", tostring(button), tx, ty)
    end
    BatUI.WorldMap.hoverText = infoText
    BatUI.updateWorldMapHeader()
  end)

  BatUI.GUI.worldMapWin:hide()
  hideWindow(VIEWPORT_NAME)
  BatUI.WorldMap.visible = false
end

function BatUI.updateWorldMapHeader()
  if not BatUI.GUI.worldMapHeader then return end
  local loc = BatUI.State and BatUI.State.location
  local cont = (loc and loc.continent and loc.continent:lower()) or "laenor"
  local contLabel = cont:gsub("^%l", string.upper)
  local coordsStr = (loc and loc.x and loc.y) and string.format("(%d, %d)", loc.x, loc.y) or "(?, ?)"
  local rightInfo = BatUI.WorldMap.hoverText or string.format("Labels: %s | Harvest: %s", BatUI.WorldMap.labels or "auto", BatUI.WorldMap.harvest and "ON" or "OFF")

  BatUI.GUI.worldMapHeader:echo(string.format(
    "<b>%s</b> %s &nbsp;|&nbsp; Drag to pan, wheel to zoom &nbsp;|&nbsp; %s",
    contLabel, coordsStr, rightInfo
  ))
end

function BatUI.refreshWorldMap(forceRebuild)
  if not BatUI.WorldMap.visible or not BatUI.GUI.worldMapWin then return end
  BatUI.updateWorldMapHeader()

  local loc = BatUI.State and BatUI.State.location
  local cont = (loc and loc.continent and loc.continent:lower()) or "laenor"

  if BatUI.WorldMap.activeCont ~= cont or forceRebuild then
    BatUI.loadContinentIntoViewport(cont, forceRebuild)
  else
    BatUI.syncWorldMapMarkers(cont)
  end

  if loc and loc.x and loc.y and loc.continent and loc.continent:lower() == cont then
    local lastCam = BatUI.WorldMap.lastCentered
    local moved = (not lastCam) or lastCam.cont ~= cont or lastCam.x ~= loc.x or lastCam.y ~= loc.y
    if forceRebuild or moved then
      local half = math.floor(TILE_SIZE / 2)
      local cx, cy = BatUI.tileToCanvasPx(cont, loc.x, loc.y)
      centerImageViewport(VIEWPORT_NAME, cx + half, cy + half, forceRebuild and (BatUI.WorldMap.zoom or 3) or nil)
      BatUI.WorldMap.lastCentered = { cont = cont, x = loc.x, y = loc.y }
    end
  end
end

function BatUI.scheduleWorldMapRefresh()
  if not BatUI.WorldMap.visible then return end
  if BatUI.worldmapRenderTimerId then return end
  BatUI.worldmapRenderTimerId = tempTimer(0.15, function()
    BatUI.worldmapRenderTimerId = nil
    BatUI.refreshWorldMap(false)
  end)
end

function BatUI.toggleWorldMap(showState)
  BatUI.buildWorldMapWindow()
  if showState == nil then
    BatUI.WorldMap.visible = not BatUI.WorldMap.visible
  else
    BatUI.WorldMap.visible = showState
  end

  if BatUI.WorldMap.visible then
    BatUI.GUI.worldMapWin:show()
    showWindow(VIEWPORT_NAME)
    BatUI.refreshWorldMap(true)
  else
    BatUI.flushActiveViewportPng()
    hideWindow(VIEWPORT_NAME)
    BatUI.GUI.worldMapWin:hide()
  end
end
