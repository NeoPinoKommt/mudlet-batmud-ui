BatUI = BatUI or {}
BatUI.WorldMap = BatUI.WorldMap or {
  tiles = {},         -- [continent][x][y] = "RRGGBB:char:D|N"
  pois = {},          -- [continent][key] = { x = x, y = y, name = "Name", manual = bool }
  dirty = {},         -- [continent] = true when new tiles or POIs need saving
  activeCont = nil,   -- currently loaded continent in TLabel canvas
  painted = {},       -- [continent][x][y] = last painted val in current canvas session
  zoom = 3,           -- camera zoom multiplier
  camX = nil,         -- current camera center X in canvas px
  camY = nil,         -- current camera center Y in canvas px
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
BatUI.WorldMapTilesetFile = BatUI.WorldMapDir .. "/world_tileset.png"
BatUI.WorldMapPoiSpriteFile = BatUI.WorldMapDir .. "/world_poi_sprite.png"

local CANVAS_NAME = "BatUI_WorldMapCanvas"
local OVERVIEW_CANVAS_NAME = "BatUI_WM_OverviewCanvas"
local POI_CANVAS_NAME = "BatUI_WM_PoiCanvas"
local MAX_POI_TEXT_LABELS = 25
local TILE_SIZE = 8
local OVERVIEW_TILE_SIZE = 2
local ATLAS_CHAR_INDEX = {}
local ROAD_CHARS = { ["+"] = true, ["-"] = true, ["|"] = true, ["/"] = true, ["\\"] = true }

local function getOverviewTileSrc(ch, rowIdx)
  local style = BatUI.worldmapOverviewStyle or "solid"
  if style == "glyph" then
    local colIdx = ATLAS_CHAR_INDEX[ch] or 0
    return colIdx * TILE_SIZE + 2, rowIdx * TILE_SIZE + 2
  end
  if ROAD_CHARS[ch] then
    return 2, rowIdx * TILE_SIZE + 2
  end
  return 15 * TILE_SIZE + 2, rowIdx * TILE_SIZE + 2
end

function BatUI.getActiveMapKey()
  local loc = BatUI.State and BatUI.State.location
  if not loc then return "laenor" end
  if loc.indoors and loc.lastOverworldMapKey then
    return loc.lastOverworldMapKey
  end
  return (loc.continent and loc.continent:lower()) or "laenor"
end

function BatUI.getActiveCoords()
  local loc = BatUI.State and BatUI.State.location
  if not loc then return nil, nil end
  if loc.indoors and loc.lastOverworldX and loc.lastOverworldY then
    return loc.lastOverworldX, loc.lastOverworldY
  end
  return loc.x, loc.y
end

function BatUI.ensureWorldMapDirs()
  if not io.exists(BatUI.WorldMapDir) then
    lfs.mkdir(BatUI.WorldMapDir)
  end
  if not io.exists(BatUI.WorldMapUserPngDir) then
    lfs.mkdir(BatUI.WorldMapUserPngDir)
  end
end

function BatUI.flushActiveCanvasPng()
  local cont = BatUI.WorldMap.activeCont
  if not cont or not BatUI.WorldMap.canvasCreated or BatUI.WorldMap.usingUserPng then return end
  if not BatUI.WorldMap.dirty[cont] then return end
  BatUI.ensureWorldMapDirs()
  local outPng = string.format("%s/world_%s.png", BatUI.WorldMapDir, cont)
  local outOverviewPng = string.format("%s/world_%s_overview.png", BatUI.WorldMapDir, cont)
  saveLabelCanvas(CANVAS_NAME, outPng)
  saveLabelCanvas(OVERVIEW_CANVAS_NAME, outOverviewPng)
  BatUI.WorldMap.dirty[cont] = false
end

function BatUI.saveWorldMap()
  BatUI.ensureWorldMapDirs()
  BatUI.flushActiveCanvasPng()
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

local function writeRgbPng(path, w, h, rgbRows, colorType)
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

  local ihdr = u32be(w) .. u32be(h) .. "\008" .. (colorType or "\002") .. "\000\000\000"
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

function BatUI.ensurePoiSprite()
  BatUI.ensureWorldMapDirs()
  if io.exists(BatUI.WorldMapPoiSpriteFile) then return true end
  local tr = "\000\000\000\000"
  local gd = "\235\203\139\255" -- #EBCB8B gold diamond
  local dk = "\022\024\029\220" -- subtle dark outline
  local pattern = {
    "...dd...",
    "..dggd..",
    ".dggggd.",
    "dggggggd",
    "dggggggd",
    ".dggggd.",
    "..dggd..",
    "...dd...",
  }
  local rows = {}
  for y = 1, 8 do
    local row = {}
    for x = 1, 8 do
      local c = pattern[y]:sub(x, x)
      row[#row + 1] = (c == "g" and gd) or (c == "d" and dk) or tr
    end
    rows[#rows + 1] = table.concat(row)
  end
  return writeRgbPng(BatUI.WorldMapPoiSpriteFile, 8, 8, rows, "\006")
end

function BatUI.rebakePoiOverlay(cont)
  if not BatUI.WorldMap.canvasCreated then return end
  cont = (cont or BatUI.WorldMap.activeCont or ""):lower()
  local b = BatUI.WorldMap.bounds and BatUI.WorldMap.bounds[cont]
  local w = (b and b.w or DEFAULT_CANVAS_TILES) * TILE_SIZE
  local h = (b and b.h or DEFAULT_CANVAS_TILES) * TILE_SIZE
  setLabelCanvas(POI_CANVAS_NAME, w, h)
  if BatUI.ensurePoiSprite() then
    for _, poi in pairs(BatUI.WorldMap.pois[cont] or {}) do
      local dx, dy = BatUI.tileToCanvasPx(cont, poi.x, poi.y)
      blitLabelTile(POI_CANVAS_NAME, dx, dy, BatUI.WorldMapPoiSpriteFile, 0, 0, TILE_SIZE, TILE_SIZE)
    end
  end
  if BatUI.WorldMap.camX and BatUI.WorldMap.camY then
    setLabelCanvasView(POI_CANVAS_NAME, BatUI.WorldMap.camX, BatUI.WorldMap.camY, BatUI.WorldMap.zoom or 3)
  end
end

function BatUI.markWorldMapDirty(cont)
  BatUI.WorldMap.dirty[cont] = true
end

function BatUI.addWorldPoi(continent, x, y, name, isManual, roomId)
  if not continent or not x or not y or not name or name == "" then return end
  local cont = continent:lower()
  BatUI.WorldMap.pois[cont] = BatUI.WorldMap.pois[cont] or {}
  local cleanName = name:gsub("^%l", string.upper)

  if not isManual then
    for _, existingPoi in pairs(BatUI.WorldMap.pois[cont]) do
      if existingPoi.name:lower() == cleanName:lower() then
        local dist = math.max(math.abs(existingPoi.x - x), math.abs(existingPoi.y - y))
        if dist <= 15 then
          if roomId and existingPoi.roomId ~= roomId then
            existingPoi.roomId = roomId
            BatUI.markWorldMapDirty(cont)
          end
          return
        end
      end
    end
  end

  local key = string.format("%d,%d", x, y)
  local existing = BatUI.WorldMap.pois[cont][key]
  if existing and existing.manual and not isManual then return end
  if not existing or existing.name ~= cleanName or existing.manual ~= (isManual == true) or (roomId and existing.roomId ~= roomId) then
    local savedRoomId = roomId or (existing and existing.roomId) or nil
    BatUI.WorldMap.pois[cont][key] = { x = x, y = y, name = cleanName, manual = (isManual == true), roomId = savedRoomId }
    BatUI.markWorldMapDirty(cont)
    if BatUI.WorldMap.canvasCreated and BatUI.WorldMap.activeCont == cont then
      BatUI.rebakePoiOverlay(cont)
      if BatUI.WorldMap.visible and BatUI.syncWorldMapMarkers then BatUI.syncWorldMapMarkers(cont) end
    end
  end
end

function BatUI.linkWorldPoiRoom(continent, x, y, name, roomId)
  if not continent or not x or not y or not name or not roomId then return end
  local cont = continent:lower()
  local cleanName = name:lower()
  for _, existingPoi in pairs(BatUI.WorldMap.pois[cont] or {}) do
    if existingPoi.name:lower() == cleanName then
      local dist = math.max(math.abs(existingPoi.x - x), math.abs(existingPoi.y - y))
      if dist <= 15 and (not existingPoi.roomId or not (roomExists and roomExists(existingPoi.roomId))) then
        existingPoi.roomId = roomId
        BatUI.markWorldMapDirty(cont)
        if BatUI.WorldMap.visible and BatUI.WorldMap.activeCont == cont and BatUI.syncWorldMapMarkers then
          BatUI.syncWorldMapMarkers(cont)
        end
        return
      end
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
    if BatUI.WorldMap.canvasCreated and BatUI.WorldMap.activeCont == cont then
      BatUI.rebakePoiOverlay(cont)
      BatUI.syncWorldMapMarkers(cont)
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
  ["00FFFF"] = true, ["CCFFFF"] = true, ["FF00FF"] = true, ["FFFFFF"] = true,
}

local function isTransientEntity(cell)
  return not cell or not cell.ch or cell.ch == " " or MOB_COLORS[cell.color] == true
end

local function isNightRedColor(hex)
  local r = tonumber(hex:sub(1, 2), 16) or 0
  local g = tonumber(hex:sub(3, 4), 16) or 0
  local b = tonumber(hex:sub(5, 6), 16) or 0
  return r >= 0x40 and g <= 0x20 and b <= 0x20
end

local function applyHarvestedTile(cont, tx, ty, cell)
  local mapGrid = BatUI.WorldMap.tiles[cont]
  mapGrid[tx] = mapGrid[tx] or {}
  local prev = mapGrid[tx][ty]
  local prevLocked = prev and prev:sub(10, 10) == "D"
  local isNightRed = isNightRedColor(cell.color)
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
  for line in rawBody:gmatch("[^\r\n]+") do
    local inner = line:match("^[|<](.-)[|>]")
    if inner then
      local cells = {}
      local curColor = "808080"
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
          table.insert(cells, { ch = inner:sub(i, i), color = curColor })
          i = i + 1
        end
      end
      if #cells == 19 then
        table.insert(gridRows, cells)
      end
    end
  end

  if #gridRows < 5 then return end
  local centerRowIdx, centerColIdx = nil, nil
  for rIdx, rowCells in ipairs(gridRows) do
    for cIdx, cell in ipairs(rowCells) do
      if cell.ch == "*" or cell.ch == "@" then
        centerRowIdx, centerColIdx = rIdx, cIdx
        break
      end
    end
    if centerRowIdx then break end
  end
  if not centerRowIdx or not centerColIdx then
    centerRowIdx = math.floor(#gridRows / 2) + 1
    centerColIdx = 10
  end

  -- Skip city REALM_MAP frames (no server X,Y coordinates) while recording city name for header
  local cityPrefix = rawBody:match("Loc:%s*([^(%r%n]+)%s*%(")
  if cityPrefix then
    cityPrefix = cityPrefix:match("^%s*(.-)%s*$")
    if cityPrefix ~= "" and cityPrefix:lower() ~= loc.continent:lower() then
      loc.cityName = cityPrefix
      return
    end
  end
  loc.cityName = nil

  local cont = BatUI.getActiveMapKey()
  loc.lastOverworldMapKey = cont
  loc.lastOverworldX = loc.x
  loc.lastOverworldY = loc.y

  local regionName = rawBody:match("Loc:%s*[^\r\n]+%s+in%s+([^\r\n]+)")
  if regionName then
    regionName = regionName:match("^%s*(.-)%s*$")
    local lowerReg = regionName:lower()
    if regionName ~= "" and not lowerReg:find(loc.continent:lower(), 1, true) then
      BatUI.addWorldPoi(cont, loc.x, loc.y, regionName, false)
    end
  end

  BatUI.WorldMap.tiles[cont] = BatUI.WorldMap.tiles[cont] or {}
  local added = false

  for r = centerRowIdx - 2, centerRowIdx + 2 do
    local dy = r - centerRowIdx
    local row = gridRows[r]
    for c = 1, 19 do
      local cell = row[c]
      if not (r == centerRowIdx and c == 10) and not isTransientEntity(cell) then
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

  local cont = BatUI.getActiveMapKey()
  BatUI.WorldMap.tiles[cont] = BatUI.WorldMap.tiles[cont] or {}
  local added = false

  for r = 1, 13 do
    local dy = r - 7
    local row = coloredRows[r]
    if row and #row == 21 then
      for c = 1, 21 do
        local cell = row[c]
        if not isTransientEntity(cell) then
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
local MAX_CANVAS_TILES = 2048 -- hard cap: 2048 * 8 = 16384 px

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
  if not BatUI.WorldMap.canvasCreated or BatUI.WorldMap.activeCont ~= cont then return end
  if not rawVal then return end

  local b = BatUI.WorldMap.bounds and BatUI.WorldMap.bounds[cont]
  if not b or x < b.ox or y < b.oy or x >= (b.ox + b.w) or y >= (b.oy + b.h) then
    BatUI.loadContinentIntoCanvas(cont, true)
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

  if blitLabelTile(CANVAS_NAME, destX, destY, BatUI.WorldMapTilesetFile, colIdx * TILE_SIZE, rowIdx * TILE_SIZE, TILE_SIZE, TILE_SIZE) then
    local ovSrcX, ovSrcY = getOverviewTileSrc(ch, rowIdx)
    blitLabelTile(OVERVIEW_CANVAS_NAME, (x - b.ox) * OVERVIEW_TILE_SIZE, (y - b.oy) * OVERVIEW_TILE_SIZE, BatUI.WorldMapTilesetFile, ovSrcX, ovSrcY, OVERVIEW_TILE_SIZE, OVERVIEW_TILE_SIZE)
    BatUI.WorldMap.painted[cont][x][y] = rawVal
  end
end

function BatUI.loadContinentIntoCanvas(cont, forceRepaint)
  cont = (cont or ""):lower()
  if cont == "" or not BatUI.WorldMap.canvasCreated then return end

  if not BatUI.WorldMap.tilesLoaded and BatUI.loadWorldMap then
    BatUI.loadWorldMap()
    BatUI.WorldMap.tilesLoaded = true
  end

  if BatUI.WorldMap.activeCont and BatUI.WorldMap.activeCont ~= cont then
    BatUI.flushActiveCanvasPng()
  end

  local mode = BatUI.WorldMap.mode or "auto"
  local userPng = string.format("%s/%s.png", BatUI.WorldMapUserPngDir, cont)
  local fogPng = string.format("%s/world_%s.png", BatUI.WorldMapDir, cont)
  local overviewPng = string.format("%s/world_%s_overview.png", BatUI.WorldMapDir, cont)

  if (mode == "png" or (mode == "auto" and io.exists(userPng))) and io.exists(userPng) then
    BatUI.WorldMap.bounds = BatUI.WorldMap.bounds or {}
    BatUI.WorldMap.bounds[cont] = { ox = 0, oy = 0, w = MAX_CANVAS_TILES, h = MAX_CANVAS_TILES }
    setLabelCanvas(CANVAS_NAME, userPng)
    if BatUI.GUI.worldMapOverviewCanvas then BatUI.GUI.worldMapOverviewCanvas:hide() end
    if BatUI.GUI.worldMapCanvas then BatUI.GUI.worldMapCanvas:show() end
    BatUI.WorldMap.activeCont = cont
    BatUI.WorldMap.usingUserPng = true
    BatUI.rebakePoiOverlay(cont)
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
  local ovPxW = maxTilesX * OVERVIEW_TILE_SIZE
  local ovPxH = maxTilesY * OVERVIEW_TILE_SIZE

  BatUI.WorldMap.usingUserPng = false
  local ovStyle = BatUI.worldmapOverviewStyle or "solid"
  local needsFullBake = forceRepaint or originChanged or (not io.exists(fogPng)) or (not io.exists(overviewPng)) or (BatUI.WorldMap.lastOvStyle ~= ovStyle)
  if not needsFullBake then
    setLabelCanvas(CANVAS_NAME, fogPng)
    setLabelCanvas(OVERVIEW_CANVAS_NAME, overviewPng)
  else
    setLabelCanvas(CANVAS_NAME, canvasPxW, canvasPxH)
    setLabelCanvas(OVERVIEW_CANVAS_NAME, ovPxW, ovPxH)
  end
  BatUI.WorldMap.lastOvStyle = ovStyle

  BatUI.WorldMap.activeCont = cont
  BatUI.WorldMap.painted[cont] = {}

  if needsFullBake and BatUI.ensureTilesetAtlas() then
    local mapGrid = BatUI.WorldMap.tiles[cont] or {}
    local bakedAny = false
    for tx, colTbl in pairs(mapGrid) do
      local nx = tonumber(tx)
      if nx and nx >= ox and nx < (ox + maxTilesX) and type(colTbl) == "table" then
        local destX = (nx - ox) * TILE_SIZE
        local ovDestX = (nx - ox) * OVERVIEW_TILE_SIZE
        for ty, rawVal in pairs(colTbl) do
          local ny = tonumber(ty)
          if ny and ny >= oy and ny < (oy + maxTilesY) and type(rawVal) == "string" then
            local hex = rawVal:sub(1, 6)
            local ch = (#rawVal >= 8) and rawVal:sub(8, 8) or " "
            local colIdx = ATLAS_CHAR_INDEX[ch] or 0
            local rowIdx = nearestAtlasColorRow(hex)
            blitLabelTile(CANVAS_NAME, destX, (ny - oy) * TILE_SIZE, BatUI.WorldMapTilesetFile, colIdx * TILE_SIZE, rowIdx * TILE_SIZE, TILE_SIZE, TILE_SIZE)
            local ovSrcX, ovSrcY = getOverviewTileSrc(ch, rowIdx)
            blitLabelTile(OVERVIEW_CANVAS_NAME, ovDestX, (ny - oy) * OVERVIEW_TILE_SIZE, BatUI.WorldMapTilesetFile, ovSrcX, ovSrcY, OVERVIEW_TILE_SIZE, OVERVIEW_TILE_SIZE)
            BatUI.WorldMap.painted[cont][nx] = BatUI.WorldMap.painted[cont][nx] or {}
            BatUI.WorldMap.painted[cont][nx][ny] = rawVal
            bakedAny = true
          end
        end
      end
    end
    if bakedAny then
      BatUI.WorldMap.dirty[cont] = true
      BatUI.flushActiveCanvasPng()
    end
  end

  BatUI.rebakePoiOverlay(cont)
  BatUI.syncWorldMapMarkers(cont)
end

local function syncLayerViews()
  local cx = BatUI.WorldMap.camX
  local cy = BatUI.WorldMap.camY
  local z = BatUI.WorldMap.zoom
  local ovThresh = BatUI.worldmapOverviewZoom or 0.25
  local useOv = (not BatUI.WorldMap.usingUserPng) and (ovThresh > 0) and (z <= ovThresh)
  if useOv then
    local ovScale = OVERVIEW_TILE_SIZE / TILE_SIZE
    setLabelCanvasView(OVERVIEW_CANVAS_NAME, cx * ovScale, cy * ovScale, z / ovScale)
    if BatUI.GUI.worldMapOverviewCanvas then BatUI.GUI.worldMapOverviewCanvas:show() end
    if BatUI.GUI.worldMapCanvas then BatUI.GUI.worldMapCanvas:hide() end
  else
    setLabelCanvasView(CANVAS_NAME, cx, cy, z)
    if BatUI.GUI.worldMapCanvas then BatUI.GUI.worldMapCanvas:show() end
    if BatUI.GUI.worldMapOverviewCanvas then BatUI.GUI.worldMapOverviewCanvas:hide() end
  end
  setLabelCanvasView(POI_CANVAS_NAME, cx, cy, z)
  if BatUI.syncWorldMapMarkers and BatUI.WorldMap.activeCont then
    BatUI.syncWorldMapMarkers(BatUI.WorldMap.activeCont)
  end
end

local function applyCanvasView(cx, cy, zoom, immediate)
  BatUI.WorldMap.camX = cx
  BatUI.WorldMap.camY = cy
  BatUI.WorldMap.zoom = zoom or BatUI.WorldMap.zoom or 3
  if immediate then
    if BatUI.WorldMap.viewTimerId then
      killTimer(BatUI.WorldMap.viewTimerId)
      BatUI.WorldMap.viewTimerId = nil
    end
    syncLayerViews()
    return
  end
  if not BatUI.WorldMap.viewTimerId then
    BatUI.WorldMap.viewTimerId = tempTimer(0.016, function()
      BatUI.WorldMap.viewTimerId = nil
      if BatUI.WorldMap.visible and BatUI.WorldMap.camX and BatUI.WorldMap.camY then
        syncLayerViews()
      end
    end)
  end
end

local function canvasToLabelPx(cx, cy)
  local canvas = BatUI.GUI.worldMapCanvas
  if not canvas or not BatUI.WorldMap.camX or not BatUI.WorldMap.camY then return nil, nil end
  local z = BatUI.WorldMap.zoom or 3
  local w = canvas.get_width()
  local h = canvas.get_height()
  local lx = (w / 2) + (cx - BatUI.WorldMap.camX) * z
  local ly = (h / 2) + (cy - BatUI.WorldMap.camY) * z
  return lx, ly
end

local function findMappedAreaRoom(poiOrName)
  local poiName = type(poiOrName) == "table" and poiOrName.name or poiOrName
  local savedRoom = type(poiOrName) == "table" and poiOrName.roomId or nil
  if savedRoom and roomExists and roomExists(savedRoom) then
    return nil, savedRoom
  end
  if not poiName or poiName == "" or not getAreaTable or not getAreaRooms then return nil, nil end
  local areas = getAreaTable()
  local areaId = areas and areas[poiName]
  if not areaId then
    local target = poiName:lower()
    for name, id in pairs(areas or {}) do
      if name:lower() == target then
        areaId = id
        break
      end
    end
  end
  if not areaId then return nil, nil end
  local rooms = getAreaRooms(areaId)
  if type(rooms) == "table" then
    local firstRoom = nil
    for _, rid in pairs(rooms) do
      if type(rid) == "number" then
        if not firstRoom or rid < firstRoom then
          firstRoom = rid
        end
        if getRoomName then
          local rname = (getRoomName(rid) or ""):lower()
          if rname:find("gate", 1, true) or rname:find("entrance", 1, true) then
            return areaId, rid
          end
        end
      end
    end
    if firstRoom then
      return areaId, firstRoom
    end
  end
  return nil, nil
end

function BatUI.syncWorldMapMarkers(cont)
  if not BatUI.WorldMap.canvasCreated or not BatUI.GUI.worldMapCanvas then return end
  cont = (cont or BatUI.WorldMap.activeCont or ""):lower()
  if cont == "" then return end

  if next(BatUI.WorldMap.pois) == nil and BatUI.loadWorldMap then
    BatUI.loadWorldMap()
  end

  BatUI.WorldMap.poiPool = BatUI.WorldMap.poiPool or {}
  local canvas = BatUI.GUI.worldMapCanvas
  local cw, ch = canvas.get_width(), canvas.get_height()
  local mode = BatUI.WorldMap.labels or "auto"
  local showText = (mode == "on") or (mode == "auto" and (BatUI.WorldMap.zoom or 3) >= 0.12)
  local half = math.floor(TILE_SIZE / 2)
  local centerX, centerY = cw / 2, ch / 2

  local candidates = {}
  if showText then
    for _, poi in pairs(BatUI.WorldMap.pois[cont] or {}) do
      local cx, cy = BatUI.tileToCanvasPx(cont, poi.x, poi.y)
      local lx, ly = canvasToLabelPx(cx + half, cy + half)
      if lx and ly and lx >= 5 and ly >= 9 and lx <= cw - 8 and ly <= ch - 12 then
        local dx, dy = lx - centerX, ly - centerY
        candidates[#candidates + 1] = { poi = poi, lx = lx, ly = ly, distSq = dx * dx + dy * dy }
      end
    end
    table.sort(candidates, function(a, b) return a.distSq < b.distSq end)
  end

  local maxLabels = BatUI.WorldMap.maxPoiLabels or MAX_POI_TEXT_LABELS
  local count = math.min(#candidates, maxLabels)
  for i = 1, count do
    local item = candidates[i]
    local poi = item.poi
    local lbl = BatUI.WorldMap.poiPool[i]
    if not lbl then
      lbl = Geyser.Label:new({
        name = "BatUI_WM_Pool_" .. i,
        x = 0, y = 0, width = "160px", height = "18px",
      }, BatUI.GUI.worldMapPoiCanvas)
      lbl:setStyleSheet("background-color: transparent; color: #ebcb8b; font-size: 8pt; font-weight: bold;")
      lbl.lastLeftClick = 0
      lbl.lastRightClick = 0
      lbl:setClickCallback(function(event)
        local p = lbl.poiData
        if not p then return end
        local btn = (event and event.button) or "LeftButton"
        local now = os.clock()
        if btn == "RightButton" then
          if (now - lbl.lastRightClick) <= 0.40 then
            lbl.lastRightClick = 0
            BatUI.removeWorldPoi(p.cont, p.x, p.y)
            BatUI.WorldMap.hoverText = string.format("<span style='color:#ebcb8b'>Removed marker: %s (%d, %d)</span>", p.name, p.x, p.y)
            BatUI.updateWorldMapHeader()
            return
          end
          lbl.lastRightClick = now
          BatUI.WorldMap.hoverText = string.format("<span style='color:#ebcb8b'>%s (%d, %d) — Right double-click to remove</span>", p.name, p.x, p.y)
          BatUI.updateWorldMapHeader()
          return
        end
        local _, roomId = findMappedAreaRoom(p)
        if (now - lbl.lastLeftClick) <= 0.40 then
          lbl.lastLeftClick = 0
          if roomId then
            if openMapWidget then openMapWidget() end
            if centerview then centerview(roomId) end
            BatUI.WorldMap.hoverText = string.format("<span style='color:#88c0d0'>Opened 2D Map: %s</span>", p.name)
          else
            BatUI.WorldMap.hoverText = string.format("<span style='color:#ebcb8b'>%s (%d, %d) has no 2D indoor map</span>", p.name, p.x, p.y)
          end
          BatUI.updateWorldMapHeader()
          return
        end
        lbl.lastLeftClick = now
        if roomId then
          BatUI.WorldMap.hoverText = string.format("<span style='color:#88c0d0'>%s (%d, %d) [2D Map — Left double-click to open]</span>", p.name, p.x, p.y)
        else
          BatUI.WorldMap.hoverText = string.format("<span style='color:#ebcb8b'>%s (%d, %d)</span>", p.name, p.x, p.y)
        end
        BatUI.updateWorldMapHeader()
      end)
      BatUI.WorldMap.poiPool[i] = lbl
    end
    local _, mappedRoomId = findMappedAreaRoom(poi)
    local isMapped = mappedRoomId ~= nil
    if lbl.lastMapped ~= isMapped then
      local col = isMapped and "#88c0d0" or "#ebcb8b"
      lbl:setStyleSheet("background-color: transparent; color: " .. col .. "; font-size: 8pt; font-weight: bold;")
      lbl.lastMapped = isMapped
    end
    lbl.poiData = { x = poi.x, y = poi.y, name = poi.name, manual = poi.manual, cont = cont }
    local col = isMapped and "#88c0d0" or "#ebcb8b"
    local richText = string.format("<span style='color:%s;'>%s</span>", col, poi.name)
    if lbl.lastEchoText ~= richText then
      lbl:echo(richText)
      lbl.lastEchoText = richText
    end
    lbl:move(math.floor(item.lx + 6), math.floor(item.ly - 9))
    if not lbl.isVisible then
      lbl:show()
      lbl.isVisible = true
    end
  end

  for i = count + 1, #BatUI.WorldMap.poiPool do
    local lbl = BatUI.WorldMap.poiPool[i]
    if lbl and lbl.isVisible then
      lbl:hide()
      lbl.isVisible = false
    end
  end

  BatUI.updatePlayerMarker()
end

function BatUI.updatePlayerMarker()
  if not BatUI.WorldMap.canvasCreated or not BatUI.GUI.worldMapCanvas then return end
  BatUI.WorldMap.markerLabels = BatUI.WorldMap.markerLabels or {}
  local playerLbl = BatUI.WorldMap.markerLabels["player"]

  local loc = BatUI.State and BatUI.State.location
  local cont = BatUI.getActiveMapKey()
  if not loc or loc.indoors or cont == "" or cont ~= BatUI.WorldMap.activeCont or not loc.x or not loc.y then
    if playerLbl then playerLbl:hide() end
    return
  end

  local b = BatUI.WorldMap.bounds and BatUI.WorldMap.bounds[cont]
  if not b or loc.x < b.ox or loc.y < b.oy or loc.x >= (b.ox + b.w) or loc.y >= (b.oy + b.h) then
    BatUI.loadContinentIntoCanvas(cont, true)
    return
  end

  local canvas = BatUI.GUI.worldMapCanvas
  local cw, ch = canvas.get_width(), canvas.get_height()
  local half = math.floor(TILE_SIZE / 2)
  local cx, cy = BatUI.tileToCanvasPx(cont, loc.x, loc.y)
  local lx, ly = canvasToLabelPx(cx + half, cy + half)

  local z = BatUI.WorldMap.zoom or 3
  local pxSize = math.max(12, math.min(64, math.floor(TILE_SIZE * z * 1.15)))
  local box = pxSize + 10
  local halfBox = math.floor(box / 2)

  if not lx or not ly or lx < halfBox or ly < halfBox or lx > cw - halfBox or ly > ch - halfBox then
    if playerLbl then playerLbl:hide() end
    return
  end

  if not playerLbl then
    playerLbl = Geyser.Label:new({
      name = "BatUI_WM_M_player",
      x = 0, y = 0, width = box .. "px", height = box .. "px",
    }, canvas)
    playerLbl:setStyleSheet("background-color: transparent; border: none; padding: 0px;")
    BatUI.WorldMap.markerLabels["player"] = playerLbl
  end

  if BatUI.WorldMap.lastPlayerPxSize ~= pxSize then
    playerLbl:resize(box .. "px", box .. "px")
    BatUI.WorldMap.lastPlayerPxSize = pxSize
  end

  playerLbl:echo(string.format(
    "<div style='text-align:center; color:#ff5555; font-size:%dpx; font-weight:bold; line-height:%dpx;'>*</div>",
    pxSize, box
  ))
  playerLbl:move(math.floor(lx - box / 2), math.floor(ly - box / 2))
  playerLbl:show()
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

  local draggingWin = false
  local dragOffsetX, dragOffsetY = 0, 0
  BatUI.GUI.worldMapHeader:setClickCallback(function(event)
    draggingWin = true
    dragOffsetX = event.x
    dragOffsetY = event.y
  end)
  BatUI.GUI.worldMapHeader:setMoveCallback(function(event)
    if not draggingWin then return end
    local newX = math.max(0, BatUI.GUI.worldMapWin.get_x() + (event.x - dragOffsetX))
    local newY = math.max(0, BatUI.GUI.worldMapWin.get_y() + (event.y - dragOffsetY))
    BatUI.WorldMap.winX = newX
    BatUI.WorldMap.winY = newY
    BatUI.GUI.worldMapWin:move(newX, newY)
  end)
  BatUI.GUI.worldMapHeader:setReleaseCallback(function()
    draggingWin = false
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

  BatUI.GUI.worldMapCanvas = Geyser.Label:new({
    name = CANVAS_NAME,
    x = "2px", y = "30px",
    width = (winW - 4) .. "px", height = (winH - 32) .. "px",
  }, BatUI.GUI.worldMapWin)
  BatUI.GUI.worldMapCanvas:setStyleSheet("background-color: #16181d;")
  BatUI.GUI.worldMapOverviewCanvas = Geyser.Label:new({
    name = OVERVIEW_CANVAS_NAME,
    x = "2px", y = "30px",
    width = (winW - 4) .. "px", height = (winH - 32) .. "px",
  }, BatUI.GUI.worldMapWin)
  BatUI.GUI.worldMapOverviewCanvas:setStyleSheet("background-color: #16181d;")
  BatUI.GUI.worldMapOverviewCanvas:hide()
  BatUI.GUI.worldMapPoiCanvas = Geyser.Label:new({
    name = POI_CANVAS_NAME,
    x = "2px", y = "30px",
    width = (winW - 4) .. "px", height = (winH - 32) .. "px",
  }, BatUI.GUI.worldMapWin)
  BatUI.GUI.worldMapPoiCanvas:setStyleSheet("QLabel { background: transparent; background-color: rgba(0, 0, 0, 0); border: none; }")
  BatUI.WorldMap.canvasCreated = true

  local panning = false
  local panMoved = false
  local panStartX, panStartY = 0, 0
  local panCamX, panCamY = 0, 0
  local panButton = nil
  local lastLeftTime, lastLeftTx, lastLeftTy = 0, nil, nil
  local lastRightTime, lastRightTx, lastRightTy = 0, nil, nil

  BatUI.GUI.worldMapPoiCanvas:setClickCallback(function(event)
    if event.button == "LeftButton" or event.button == "RightButton" then
      panning = true
      panButton = event.button
      panMoved = false
      panStartX = event.x
      panStartY = event.y
      panCamX = BatUI.WorldMap.camX or 0
      panCamY = BatUI.WorldMap.camY or 0
    end
  end)

  BatUI.GUI.worldMapPoiCanvas:setMoveCallback(function(event)
    if not panning then return end
    local dx = event.x - panStartX
    local dy = event.y - panStartY
    if math.abs(dx) > 3 or math.abs(dy) > 3 then
      panMoved = true
    end
    if panMoved then
      local z = BatUI.WorldMap.zoom or 3
      applyCanvasView(panCamX - (dx / z), panCamY - (dy / z), z)
    end
  end)

  BatUI.GUI.worldMapPoiCanvas:setReleaseCallback(function(event)
    local wasPan = panMoved
    if event.button == panButton then
      panning = false
      panButton = nil
      panMoved = false
    end
    if wasPan then return end

    local cont = BatUI.WorldMap.activeCont or "laenor"
    local mapX, mapY = getLabelCanvasCoord(POI_CANVAS_NAME, event.x, event.y)
    if not mapX or not mapY then return end
    local tx, ty = BatUI.canvasPxToTile(cont, mapX, mapY)
    local now = os.clock()
    local key = string.format("%d,%d", tx, ty)
    local existing = BatUI.WorldMap.pois[cont] and BatUI.WorldMap.pois[cont][key]

    if event.button == "RightButton" then
      if lastRightTx == tx and lastRightTy == ty and (now - lastRightTime) <= 0.40 then
        lastRightTime, lastRightTx, lastRightTy = 0, nil, nil
        if existing then
          BatUI.removeWorldPoi(cont, tx, ty)
          BatUI.WorldMap.hoverText = string.format("<span style='color:#ebcb8b'>Removed marker: %s (%d, %d)</span>", existing.name, tx, ty)
        else
          local pinName = string.format("Pin (%d, %d)", tx, ty)
          BatUI.addWorldPoi(cont, tx, ty, pinName, true)
          BatUI.WorldMap.hoverText = string.format("<span style='color:#a3be8c'>Pinned (%d, %d)</span>", tx, ty)
        end
        BatUI.updateWorldMapHeader()
        return
      end
      lastRightTime, lastRightTx, lastRightTy = now, tx, ty
      if existing then
        BatUI.WorldMap.hoverText = string.format("<span style='color:#ebcb8b'>%s (%d, %d) — Right double-click to remove</span>", existing.name, existing.x, existing.y)
      else
        BatUI.WorldMap.hoverText = string.format("<span style='color:#88c0d0'>Tile (%d, %d) — Right double-click to pin</span>", tx, ty)
      end
      BatUI.updateWorldMapHeader()
      return
    end

    if event.button == "LeftButton" then
      if lastLeftTx == tx and lastLeftTy == ty and (now - lastLeftTime) <= 0.40 then
        lastLeftTime, lastLeftTx, lastLeftTy = 0, nil, nil
        if existing then
          local _, roomId = findMappedAreaRoom(existing)
          if roomId then
            if openMapWidget then openMapWidget() end
            if centerview then centerview(roomId) end
            BatUI.WorldMap.hoverText = string.format("<span style='color:#88c0d0'>Opened 2D Map: %s</span>", existing.name)
          else
            BatUI.WorldMap.hoverText = string.format("<span style='color:#ebcb8b'>%s (%d, %d) has no 2D indoor map</span>", existing.name, tx, ty)
          end
          BatUI.updateWorldMapHeader()
        end
        return
      end
      lastLeftTime, lastLeftTx, lastLeftTy = now, tx, ty
    end

    if existing then
      local _, roomId = findMappedAreaRoom(existing)
      if roomId then
        BatUI.WorldMap.hoverText = string.format("<span style='color:#88c0d0'>%s (%d, %d) [2D Map — Left double-click to open]</span>", existing.name, existing.x, existing.y)
      else
        BatUI.WorldMap.hoverText = string.format("<span style='color:#ebcb8b'>%s (%d, %d)</span>", existing.name, existing.x, existing.y)
      end
    else
      BatUI.WorldMap.hoverText = string.format("<span style='color:#88c0d0'>Clicked (%s): (%d, %d)</span>", tostring(event.button), tx, ty)
    end
    BatUI.updateWorldMapHeader()
  end)

  BatUI.GUI.worldMapPoiCanvas:setWheelCallback(function(event)
    local z = BatUI.WorldMap.zoom or 3
    local delta = event.angleDeltaY or event.y or 0
    if delta > 0 then
      z = math.min(BatUI.worldmapMaxZoom or 16, z * 1.25)
    elseif delta < 0 then
      z = math.max(BatUI.worldmapMinZoom or 0.12, z / 1.25)
    end
    local cx = BatUI.WorldMap.camX or 0
    local cy = BatUI.WorldMap.camY or 0
    applyCanvasView(cx, cy, z)
  end)

  BatUI.GUI.worldMapWin:hide()
  BatUI.WorldMap.visible = false
end

function BatUI.updateWorldMapHeader()
  if not BatUI.GUI.worldMapHeader then return end
  local loc = BatUI.State and BatUI.State.location
  local cont = BatUI.getActiveMapKey()
  local displayTitle = cont:gsub("^%l", string.upper)

  local coordsStr = (loc and loc.x and loc.y) and string.format("(%d, %d)", loc.x, loc.y) or "(?, ?)"
  local rightInfo = BatUI.WorldMap.hoverText or string.format("Labels: %s | Harvest: %s", BatUI.WorldMap.labels or "auto", BatUI.WorldMap.harvest and "ON" or "OFF")
  if loc and loc.indoors and loc.area then
    local indoorName = loc.area:gsub("^%l", string.upper)
    rightInfo = string.format("Indoors: %s (Alt+M 2D Mapper) | %s", indoorName, rightInfo)
  elseif loc and loc.cityName then
    rightInfo = string.format("City: %s | %s", loc.cityName, rightInfo)
  end

  BatUI.GUI.worldMapHeader:echo(string.format(
    "<b>%s</b> %s &nbsp;|&nbsp; %s",
    displayTitle, coordsStr, rightInfo
  ))
end

function BatUI.refreshWorldMap(forceRebuild)
  if not BatUI.WorldMap.visible or not BatUI.GUI.worldMapWin then return end
  BatUI.updateWorldMapHeader()

  local cont = BatUI.getActiveMapKey()
  if BatUI.WorldMap.activeCont ~= cont or forceRebuild then
    BatUI.loadContinentIntoCanvas(cont, forceRebuild)
  else
    BatUI.syncWorldMapMarkers(cont)
  end

  local ax, ay = BatUI.getActiveCoords()
  if ax and ay then
    local lastCam = BatUI.WorldMap.lastCentered
    local moved = (not lastCam) or lastCam.cont ~= cont or lastCam.x ~= ax or lastCam.y ~= ay
    if forceRebuild or moved or not BatUI.WorldMap.camX or BatUI.WorldMap.camX == 0 then
      local half = math.floor(TILE_SIZE / 2)
      local cx, cy = BatUI.tileToCanvasPx(cont, ax, ay)
      applyCanvasView(cx + half, cy + half, BatUI.WorldMap.zoom or 3, true)
      BatUI.WorldMap.lastCentered = { cont = cont, x = ax, y = ay }
    end
  elseif forceRebuild or not BatUI.WorldMap.camX or BatUI.WorldMap.camX == 0 then
    local loc = BatUI.State and BatUI.State.location
    local targetX, targetY = nil, nil
    if loc and loc.area then
      local targetArea = loc.area:lower()
      for _, poi in pairs(BatUI.WorldMap.pois[cont] or {}) do
        if poi.name and poi.name:lower() == targetArea then
          targetX, targetY = poi.x, poi.y
          break
        end
      end
    end
    if targetX and targetY then
      local half = math.floor(TILE_SIZE / 2)
      local cx, cy = BatUI.tileToCanvasPx(cont, targetX, targetY)
      applyCanvasView(cx + half, cy + half, BatUI.WorldMap.zoom or 3, true)
    else
      local b = BatUI.WorldMap.bounds and BatUI.WorldMap.bounds[cont]
      local cx = b and ((b.w * TILE_SIZE) / 2) or 2048
      local cy = b and ((b.h * TILE_SIZE) / 2) or 2048
      applyCanvasView(cx, cy, BatUI.WorldMap.zoom or 3, true)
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
    BatUI.refreshWorldMap(true)
    tempTimer(0.02, function()
      if BatUI.WorldMap.visible and BatUI.GUI.worldMapWin then
        BatUI.refreshWorldMap(true)
      end
    end)
  else
    BatUI.flushActiveCanvasPng()
    BatUI.GUI.worldMapWin:hide()
  end
end

function BatUI.exportWorldMap(outPath)
  BatUI.ensureWorldMapDirs()
  local target = (outPath and outPath ~= "") and outPath or (BatUI.WorldMapDir .. "/worldmap_export.lua")
  table.save(target, { version = 1, exportedAt = os.time(), tiles = BatUI.WorldMap.tiles or {}, pois = BatUI.WorldMap.pois or {} })
  local tileCount, poiCount = 0, 0
  for _, cols in pairs(BatUI.WorldMap.tiles or {}) do
    for _, rows in pairs(cols) do
      for _ in pairs(rows) do tileCount = tileCount + 1 end
    end
  end
  for _, list in pairs(BatUI.WorldMap.pois or {}) do
    for _ in pairs(list) do poiCount = poiCount + 1 end
  end
  cecho(string.format("\n<green>[BatUI] Exported %d tiles and %d POIs -> <white>%s\n", tileCount, poiCount, target))
  return true
end

function BatUI.mergeWorldMap(srcPath)
  local target = (srcPath and srcPath ~= "") and srcPath or (BatUI.WorldMapDir .. "/worldmap_export.lua")
  local cleanPath = target:gsub("[/\\]+$", "")
  local inTiles, inPois = {}, {}
  if io.exists(cleanPath .. "/world_tiles.lua") or io.exists(cleanPath .. "/world_pois.lua") then
    if io.exists(cleanPath .. "/world_tiles.lua") then table.load(cleanPath .. "/world_tiles.lua", inTiles) end
    if io.exists(cleanPath .. "/world_pois.lua") then table.load(cleanPath .. "/world_pois.lua", inPois) end
  elseif io.exists(cleanPath) then
    local bundle = {}
    table.load(cleanPath, bundle)
    if bundle.tiles or bundle.pois then inTiles = bundle.tiles or {}; inPois = bundle.pois or {} else inTiles = bundle end
  else
    cecho(string.format("\n<red>[BatUI] Merge source not found: <white>%s\n", target))
    return false
  end
  BatUI.WorldMap.tiles = BatUI.WorldMap.tiles or {}
  BatUI.WorldMap.pois = BatUI.WorldMap.pois or {}
  local addedTiles, upgradedTiles, addedPois, touchedConts = 0, 0, 0, {}
  for cont, cols in pairs(inTiles) do
    if type(cols) == "table" then
      local cKey = cont:lower()
      BatUI.WorldMap.tiles[cKey] = BatUI.WorldMap.tiles[cKey] or {}
      for x, rows in pairs(cols) do
        if type(rows) == "table" and type(x) == "number" then
          BatUI.WorldMap.tiles[cKey][x] = BatUI.WorldMap.tiles[cKey][x] or {}
          for y, val in pairs(rows) do
            if type(y) == "number" and type(val) == "string" then
              local cur = BatUI.WorldMap.tiles[cKey][x][y]
              if not cur then BatUI.WorldMap.tiles[cKey][x][y] = val; addedTiles = addedTiles + 1; touchedConts[cKey] = true
              elseif cur:sub(-2) == ":N" and val:sub(-2) == ":D" then BatUI.WorldMap.tiles[cKey][x][y] = val; upgradedTiles = upgradedTiles + 1; touchedConts[cKey] = true end
            end
          end
        end
      end
    end
  end
  for cont, list in pairs(inPois) do
    if type(list) == "table" then
      local cKey = cont:lower()
      BatUI.WorldMap.pois[cKey] = BatUI.WorldMap.pois[cKey] or {}
      for key, poi in pairs(list) do
        if type(poi) == "table" and poi.x and poi.y and poi.name then
          local cur = BatUI.WorldMap.pois[cKey][key]
          if not cur then
            BatUI.WorldMap.pois[cKey][key] = { x = poi.x, y = poi.y, name = poi.name, manual = poi.manual and true or false, roomId = poi.roomId }
            addedPois = addedPois + 1; touchedConts[cKey] = true
          elseif not cur.roomId and poi.roomId then cur.roomId = poi.roomId; touchedConts[cKey] = true end
        end
      end
    end
  end
  for cKey, _ in pairs(touchedConts) do
    BatUI.WorldMap.dirty[cKey] = true
    local cachedPng = string.format("%s/world_%s.png", BatUI.WorldMapDir, cKey)
    local cachedOvPng = string.format("%s/world_%s_overview.png", BatUI.WorldMapDir, cKey)
    if io.exists(cachedPng) then os.remove(cachedPng) end
    if io.exists(cachedOvPng) then os.remove(cachedOvPng) end
  end
  if BatUI.WorldMap.activeCont and touchedConts[BatUI.WorldMap.activeCont] then BatUI.WorldMap.canvasCreated = false; BatUI.WorldMap.canvasCont = nil end
  BatUI.saveWorldMap()
  if BatUI.WorldMap.visible and BatUI.refreshWorldMap then BatUI.refreshWorldMap(true) end
  cecho(string.format("\n<green>[BatUI] Merge complete: +%d new tiles, %d night->day upgrades, +%d new POIs.\n", addedTiles, upgradedTiles, addedPois))
  return true
end
