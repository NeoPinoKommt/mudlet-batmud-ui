BatUI = BatUI or {}
BatUI.WorldMap = BatUI.WorldMap or {
  tiles = {},      -- [continent][x][y] = "RRGGBB:char" (backward-compatible with "RRGGBB")
  pois = {},       -- [continent][key] = { x = x, y = y, name = "Name", manual = bool }
  dirty = {},      -- [continent] = true when new tiles or POIs need BMP re-encoding
  zoom = 3,        -- pixels per tile (clamped between minZoom and maxZoom)
  mode = "auto",   -- "auto", "fog", or "png"
  labels = "auto", -- "auto" (shown at zoom >= 8), "on" (always), or "off" (hover only)
  harvest = true,  -- passive background harvesting toggle
  visible = false, -- hidden by default for zero resource usage
  hoverText = nil, -- active mouse-hover POI/coordinate tooltip
}

BatUI.WorldMapDir = getMudletHomeDir() .. "/BatMUD_UI_data"
BatUI.WorldMapTilesFile = BatUI.WorldMapDir .. "/world_tiles.lua"
BatUI.WorldMapPoisFile = BatUI.WorldMapDir .. "/world_pois.lua"
BatUI.WorldMapUserPngDir = BatUI.WorldMapDir .. "/maps"

function BatUI.ensureWorldMapDirs()
  if not io.exists(BatUI.WorldMapDir) then
    lfs.mkdir(BatUI.WorldMapDir)
  end
  if not io.exists(BatUI.WorldMapUserPngDir) then
    lfs.mkdir(BatUI.WorldMapUserPngDir)
  end
end

function BatUI.saveWorldMap()
  BatUI.ensureWorldMapDirs()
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

-- Instant zero-checksum 24-bit BMP writer (~0.3 ms per frame, natively supported by Qt border-image)
local function u16le(v)
  return string.char(v % 256, math.floor(v / 256) % 256)
end

local function u32le(v)
  return string.char(
    v % 256,
    math.floor(v / 256) % 256,
    math.floor(v / 65536) % 256,
    math.floor(v / 16777216) % 256
  )
end

function BatUI.writeBmpRGB(path, width, height, bgrRows)
  -- bgrRows is ordered bottom-to-top, each row padded to a multiple of 4 bytes
  local rowStride = width * 3
  local padLen = (4 - (rowStride % 4)) % 4
  local padStr = string.rep("\000", padLen)
  local paddedRows = {}
  for i = #bgrRows, 1, -1 do
    table.insert(paddedRows, bgrRows[i] .. padStr)
  end
  local pixelData = table.concat(paddedRows)
  local fileSize = 54 + #pixelData

  local header = "BM"
    .. u32le(fileSize)
    .. "\000\000\000\000"
    .. u32le(54)
    .. u32le(40)
    .. u32le(width)
    .. u32le(height)
    .. u16le(1)
    .. u16le(24)
    .. u32le(0)
    .. u32le(#pixelData)
    .. u32le(2835)
    .. u32le(2835)
    .. u32le(0)
    .. u32le(0)

  local f = io.open(path, "wb")
  if f then
    f:write(header)
    f:write(pixelData)
    f:close()
    return true
  end
  return false
end

local hexBgrCache = {}
local function hexToBgrBytes(hex)
  local cached = hexBgrCache[hex]
  if cached then return cached end
  local r = tonumber(hex:sub(1, 2), 16) or 0
  local g = tonumber(hex:sub(3, 4), 16) or 0
  local b = tonumber(hex:sub(5, 6), 16) or 0
  local bytes = string.char(b, g, r)
  hexBgrCache[hex] = bytes
  return bytes
end

-- Complete 5x7 bitmap glyphs for all BatMUD overworld terrain symbols (shown at zoom >= 7)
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

-- 3x5 micro-font (~60% height of 5x7 glyphs) for baked-in gold POI labels at zoom >= 8
local MICRO_FONT_3X5 = {
  A = { "010", "101", "111", "101", "101" }, B = { "110", "101", "110", "101", "110" },
  C = { "011", "100", "100", "100", "011" }, D = { "110", "101", "101", "101", "110" },
  E = { "111", "100", "110", "100", "111" }, F = { "111", "100", "110", "100", "100" },
  G = { "011", "100", "101", "101", "011" }, H = { "101", "101", "111", "101", "101" },
  I = { "111", "010", "010", "010", "111" }, J = { "001", "001", "001", "101", "010" },
  K = { "101", "101", "110", "101", "101" }, L = { "100", "100", "100", "100", "111" },
  M = { "101", "111", "101", "101", "101" }, N = { "101", "111", "111", "101", "101" },
  O = { "010", "101", "101", "101", "010" }, P = { "110", "101", "110", "100", "100" },
  Q = { "010", "101", "101", "111", "011" }, R = { "110", "101", "110", "101", "101" },
  S = { "011", "100", "010", "001", "110" }, T = { "111", "010", "010", "010", "010" },
  U = { "101", "101", "101", "101", "111" }, V = { "101", "101", "101", "101", "010" },
  W = { "101", "101", "101", "111", "101" }, X = { "101", "101", "010", "101", "101" },
  Y = { "101", "101", "010", "010", "010" }, Z = { "111", "001", "010", "100", "111" },
  ["0"] = { "111", "101", "101", "101", "111" }, ["1"] = { "010", "110", "010", "010", "111" },
  ["2"] = { "110", "001", "010", "100", "111" }, ["3"] = { "110", "001", "010", "001", "110" },
  ["4"] = { "101", "101", "111", "001", "001" }, ["5"] = { "111", "100", "110", "001", "110" },
  ["6"] = { "011", "100", "110", "101", "010" }, ["7"] = { "111", "001", "010", "010", "010" },
  ["8"] = { "111", "101", "111", "101", "111" }, ["9"] = { "010", "101", "011", "001", "110" },
  ["-"] = { "000", "000", "111", "000", "000" }, ["'"] = { "010", "010", "000", "000", "000" },
  [" "] = { "000", "000", "000", "000", "000" },
}

function BatUI.markWorldMapDirty(cont)
  BatUI.WorldMap.dirty[cont] = true
  if BatUI.worldmapSaveTimerId then
    killTimer(BatUI.worldmapSaveTimerId)
  end
  BatUI.worldmapSaveTimerId = tempTimer(2.0, function()
    BatUI.saveWorldMap()
  end)
end

-- Adds a discovered entrance or manual player pin at (x, y), deduplicating multi-tile cities within 15 tiles
function BatUI.addWorldPoi(continent, x, y, name, isManual)
  if not continent or not x or not y or not name or name == "" then return end
  local cont = continent:lower()
  BatUI.WorldMap.pois[cont] = BatUI.WorldMap.pois[cont] or {}
  local cleanName = name:gsub("^%l", string.upper)

  -- For automatic area discoveries, skip if the same area name is already recorded within 15 tiles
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
  end
end

function BatUI.removeWorldPoi(continent, x, y)
  if not continent or not x or not y then return false end
  local cont = continent:lower()
  local key = string.format("%d,%d", x, y)
  if BatUI.WorldMap.pois[cont] and BatUI.WorldMap.pois[cont][key] then
    BatUI.WorldMap.pois[cont][key] = nil
    BatUI.markWorldMapDirty(cont)
    return true
  end
  return false
end

-- Records intermediate (X, Y) coordinates during fast server-side 'travel' bursts
function BatUI.recordTravelCoord(continent, x, y)
  if not BatUI.WorldMap.harvest or not continent or not x or not y then return end
  local cont = continent:lower()
  BatUI.WorldMap.tiles[cont] = BatUI.WorldMap.tiles[cont] or {}
  local mapGrid = BatUI.WorldMap.tiles[cont]
  mapGrid[x] = mapGrid[x] or {}
  if not mapGrid[x][y] then
    mapGrid[x][y] = "777777:r"
    BatUI.markWorldMapDirty(cont)
  end
end

-- Wandering mob/animal/player colors in BatMUD spec_map (never saved as permanent terrain)
local MOB_COLORS = {
  ["00FF00"] = true, -- passive animal/mob bright green (e.g. zebra, rhino)
  ["FF0000"] = true, -- aggressive mob bright red
  ["FF3333"] = true, -- aggressive mob light red
  ["00FFFF"] = true, -- player/NPC bright cyan
  ["FF00FF"] = true, -- magical/NPC magenta
  ["FFFFFF"] = true, -- player/marker white
}

-- Parses BatMUD's 19-char spec_map box and stores "RRGGBB:char:D" (day) or "RRGGBB:char:N" (night/red)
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
  local mapGrid = BatUI.WorldMap.tiles[cont]
  local added = false

  local startRow = math.max(1, centerRowIdx - 2)
  local endRow = math.min(#gridRows, centerRowIdx + 2)
  for r = startRow, endRow do
    -- North (r < centerRowIdx) = +dy; South (r > centerRowIdx) = -dy to match BatMUD Code 60 Y-axis
    local dy = r - centerRowIdx
    local row = gridRows[r]
    for c = 1, 19 do
      local cell = row[c]
        if cell and cell.ch ~= " " and cell.ch ~= "*" and not MOB_COLORS[cell.color] then
        local dx = c - 10
        local tx, ty = loc.x + dx, loc.y + dy
        mapGrid[tx] = mapGrid[tx] or {}

        local prev = mapGrid[tx][ty]
        local prevLocked = prev and prev:sub(10, 10) == "D"
        local isNightRed = (cell.color == "990000" or cell.color == "AA0000" or cell.color == "FF0000" or cell.color == "880000")
        local lockTag = isNightRed and "N" or "D"
        local val = cell.color .. ":" .. cell.ch .. ":" .. lockTag

        if not prevLocked then
          if prev ~= val then
            mapGrid[tx][ty] = val
            added = true
          end
        end
      end
    end
  end

  if added then
    BatUI.markWorldMapDirty(cont)
  end
end

-- Parses BatMUD's 21x13 'map' command output (273 mob-free tiles centered on '*' at col 11, row 7)
function BatUI.harvestBigMap(coloredRows)
  if not BatUI.WorldMap.harvest or not coloredRows or #coloredRows < 13 then return end

  local loc = BatUI.State and BatUI.State.location
  if not loc or loc.indoors or not loc.continent or not loc.x or not loc.y then return end

  -- Verify row 7 has '*' at column 11
  local centerRow = coloredRows[7]
  if not centerRow or not centerRow[11] or centerRow[11].ch ~= "*" then return end

  local cont = loc.continent:lower()
  BatUI.WorldMap.tiles[cont] = BatUI.WorldMap.tiles[cont] or {}
  local mapGrid = BatUI.WorldMap.tiles[cont]
  local added = false

  for r = 1, 13 do
    local dy = r - 7
    local row = coloredRows[r]
    if row and #row == 21 then
      for c = 1, 21 do
        local cell = row[c]
        if cell and cell.ch ~= " " and cell.ch ~= "*" then
          local dx = c - 11
          local tx, ty = loc.x + dx, loc.y + dy
          mapGrid[tx] = mapGrid[tx] or {}

          local prev = mapGrid[tx][ty]
          local prevLocked = prev and prev:sub(10, 10) == "D"
          local isNightRed = (cell.color == "990000" or cell.color == "AA0000" or cell.color == "FF0000" or cell.color == "880000")
          local lockTag = isNightRed and "N" or "D"
          local val = cell.color .. ":" .. cell.ch .. ":" .. lockTag

          if not prevLocked then
            if prev ~= val then
              mapGrid[tx][ty] = val
              added = true
            end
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

local function setPixel(buf, w, h, x, y, bgr)
  if x < 0 or x >= w or y < 0 or y >= h then return end
  buf[y * w + x + 1] = bgr
end

local function drawMicroLabel(buf, w, h, startX, startY, text, fgBgr, outlineBgr)
  local upper = text:upper():sub(1, 22)
  local cx = startX
  for i = 1, #upper do
    local ch = upper:sub(i, i)
    local glyph = MICRO_FONT_3X5[ch] or MICRO_FONT_3X5[" "]
    -- 1-pixel dark halo so warm-gold text stays readable over bright terrain glyphs
    for gy = 1, 5 do
      local rowStr = glyph[gy]
      for gx = 1, 3 do
        if rowStr:sub(gx, gx) == "1" then
          local px, py = cx + gx - 1, startY + gy - 1
          for oy = -1, 1 do
            for ox = -1, 1 do
              setPixel(buf, w, h, px + ox, py + oy, outlineBgr)
            end
          end
        end
      end
    end
    for gy = 1, 5 do
      local rowStr = glyph[gy]
      for gx = 1, 3 do
        if rowStr:sub(gx, gx) == "1" then
          setPixel(buf, w, h, cx + gx - 1, startY + gy - 1, fgBgr)
        end
      end
    end
    cx = cx + 4
  end
end

function BatUI.renderContinentMap(continent)
  continent = (continent or ""):lower()
  if continent == "" then return nil end

  BatUI.ensureWorldMapDirs()
  local outPath = string.format("%s/world_%s.bmp", BatUI.WorldMapDir, continent)
  local mapGrid = BatUI.WorldMap.tiles[continent] or {}
  local poiMap = BatUI.WorldMap.pois[continent] or {}

  local loc = BatUI.State and BatUI.State.location
  local px = (loc and loc.continent and loc.continent:lower() == continent) and loc.x or nil
  local py = (loc and loc.continent and loc.continent:lower() == continent) and loc.y or nil
  if not px or not py then return nil end

  local zoom = math.max(BatUI.worldmapMinZoom or 1, math.min(BatUI.worldmapMaxZoom or 10, BatUI.WorldMap.zoom or 3))
  local radiusX = math.max(18, math.floor(195 / zoom))
  local radiusY = math.max(16, math.floor(165 / zoom))
  local minX, maxX = px - radiusX, px + radiusX
  local minY, maxY = py - radiusY, py + radiusY
  local tilesW = maxX - minX + 1
  local tilesH = maxY - minY + 1
  local imgW = tilesW * zoom
  local imgH = tilesH * zoom

  -- Save current viewport bounds for accurate mouse-hover coordinate mapping
  BatUI.WorldMap.viewBounds = { minX = minX, maxX = maxX, minY = minY, maxY = maxY, zoom = zoom, cont = continent }

  local fogBgr = "\020\015\013"       -- #0D0F14 dark fog-of-war
  local tileBgBgr = "\029\024\022"    -- #16181D dark backing behind 5x7 terrain glyphs
  local playerBgr = "\255\255\000"    -- #00FFFF bright cyan player marker
  local goldBgr = "\117\232\255"      -- #FFE875 warm gold in BGR
  local outlineBgr = "\016\012\010"   -- #0A0C10 dark outline in BGR

  local buf = {}
  local totalPixels = imgW * imgH
  for idx = 1, totalPixels do
    buf[idx] = fogBgr
  end

  local drawTerrainGlyphs = (zoom >= 7)
  local glyphOffX = math.floor((zoom - 5) / 2)
  local glyphOffY = math.floor((zoom - 7) / 2)

  for ty = minY, maxY do
    local colIndexY = ty - minY
    local basePy = colIndexY * zoom
    for tx = minX, maxX do
      local basePx = (tx - minX) * zoom
      if tx == px and ty == py then
        local starGlyph = drawTerrainGlyphs and TERRAIN_GLYPHS_5X7["*"]
        if starGlyph then
          for dy = 0, zoom - 1 do
            for dx = 0, zoom - 1 do
              setPixel(buf, imgW, imgH, basePx + dx, basePy + dy, tileBgBgr)
            end
          end
          for gy = 1, 7 do
            local rStr = starGlyph[gy]
            for gx = 1, 5 do
              if rStr:sub(gx, gx) == "1" then
                setPixel(buf, imgW, imgH, basePx + glyphOffX + gx - 1, basePy + glyphOffY + gy - 1, playerBgr)
              end
            end
          end
        else
          for dy = 0, zoom - 1 do
            for dx = 0, zoom - 1 do
              setPixel(buf, imgW, imgH, basePx + dx, basePy + dy, playerBgr)
            end
          end
        end
      else
        local raw = mapGrid[tx] and mapGrid[tx][ty]
        if raw then
          local hex = raw:sub(1, 6)
          local ch = (#raw >= 8) and raw:sub(8, 8) or nil
          local cBgr = hexToBgrBytes(hex)
          local glyph = drawTerrainGlyphs and ch and TERRAIN_GLYPHS_5X7[ch]

          if glyph then
            for dy = 0, zoom - 1 do
              for dx = 0, zoom - 1 do
                setPixel(buf, imgW, imgH, basePx + dx, basePy + dy, tileBgBgr)
              end
            end
            for gy = 1, 7 do
              local rStr = glyph[gy]
              for gx = 1, 5 do
                if rStr:sub(gx, gx) == "1" then
                  setPixel(buf, imgW, imgH, basePx + glyphOffX + gx - 1, basePy + glyphOffY + gy - 1, cBgr)
                end
              end
            end
          else
            for dy = 0, zoom - 1 do
              for dx = 0, zoom - 1 do
                setPixel(buf, imgW, imgH, basePx + dx, basePy + dy, cBgr)
              end
            end
          end
        end
      end
    end
  end

  -- Draw gold diamond markers and optional 3x5 warm-gold labels for discovered/pinned POIs
  local labelMode = BatUI.WorldMap.labels or "auto"
  local showLabels = (labelMode == "on") or (labelMode == "auto" and zoom >= 8)

  for _, poi in pairs(poiMap) do
    if poi.x >= minX and poi.x <= maxX and poi.y >= minY and poi.y <= maxY then
      local cx = (poi.x - minX) * zoom + math.floor(zoom / 2)
      local cy = (poi.y - minY) * zoom + math.floor(zoom / 2)
      setPixel(buf, imgW, imgH, cx, cy, goldBgr)
      setPixel(buf, imgW, imgH, cx - 1, cy, goldBgr)
      setPixel(buf, imgW, imgH, cx + 1, cy, goldBgr)
      setPixel(buf, imgW, imgH, cx, cy - 1, goldBgr)
      setPixel(buf, imgW, imgH, cx, cy + 1, goldBgr)

      if showLabels and poi.name then
        drawMicroLabel(buf, imgW, imgH, cx + 4, cy - 2, poi.name, goldBgr, outlineBgr)
      end
    end
  end

  local bgrRows = {}
  for y = 0, imgH - 1 do
    local rowSlice = {}
    local rowBase = y * imgW
    for x = 1, imgW do
      rowSlice[x] = buf[rowBase + x]
    end
    bgrRows[y + 1] = table.concat(rowSlice)
  end

  if BatUI.writeBmpRGB(outPath, imgW, imgH, bgrRows) then
    BatUI.WorldMap.dirty[continent] = false
    return outPath
  end
  return nil
end

function BatUI.buildWorldMapWindow()
  if BatUI.GUI.worldMapWin then return end

  local savedX = BatUI.WorldMap.winX or 160
  local savedY = BatUI.WorldMap.winY or 90

  BatUI.GUI.worldMapWin = Geyser.Container:new({
    name = "BatUI_WorldMapWindow",
    x = savedX, y = savedY,
    width = "540px", height = "480px",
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

  BatUI.GUI.worldMapCanvas = Geyser.Label:new({
    name = "BatUI_WorldMapCanvas",
    x = "2px", y = "30px",
    width = "-4px", height = "-32px",
  }, BatUI.GUI.worldMapWin)
  BatUI.GUI.worldMapCanvas:setStyleSheet("background-color: #0d0f14; color: #88c0d0; font-size: 10pt;")
  BatUI.GUI.worldMapCanvas:echo("<center>Walk on the overworld to explore, or drop continent PNGs into BatMUD_UI_data/maps/</center>")

  -- Hover over canvas to inspect coordinates and nearby discovered/pinned POIs
  BatUI.GUI.worldMapCanvas:setMoveCallback(function(event)
    local vb = BatUI.WorldMap.viewBounds
    if not vb or not event then return end
    local cw = BatUI.GUI.worldMapCanvas:get_width()
    local ch = BatUI.GUI.worldMapCanvas:get_height()
    if cw <= 0 or ch <= 0 then return end

    local tilesW = vb.maxX - vb.minX + 1
    local tilesH = vb.maxY - vb.minY + 1
    local tx = vb.minX + math.floor((event.x / cw) * tilesW)
    local ty = vb.minY + math.floor((event.y / ch) * tilesH)

    local bestPoi, bestDist = nil, 999
    for _, poi in pairs(BatUI.WorldMap.pois[vb.cont] or {}) do
      local d = math.max(math.abs(poi.x - tx), math.abs(poi.y - ty))
      if d <= 2 and d < bestDist then
        bestPoi = poi
        bestDist = d
      end
    end

    local newHover
    if bestPoi then
      newHover = string.format("<span style='color:#ebcb8b'>%s (%d, %d)</span>", bestPoi.name, bestPoi.x, bestPoi.y)
    else
      newHover = string.format("<span style='color:#88c0d0'>Cursor: (%d, %d)</span>", tx, ty)
    end
    if BatUI.WorldMap.hoverText ~= newHover then
      BatUI.WorldMap.hoverText = newHover
      BatUI.updateWorldMapHeader()
    end
  end)

  -- Microsecond-accurate os.clock() notch guard for smooth, bounce-free wheel zoom (1x-10x)
  if BatUI.GUI.worldMapCanvas.setWheelCallback then
    local lastStepClock = 0
    BatUI.GUI.worldMapCanvas:setWheelCallback(function(event)
      local delta = (type(event) == "table" and event.angleDeltaY) or 0
      if delta == 0 then return end
      local now = os.clock()
      if (now - lastStepClock) < 0.08 then return end
      lastStepClock = now

      local dir = (delta > 0) and 1 or -1
      local minZ = BatUI.worldmapMinZoom or 1
      local maxZ = BatUI.worldmapMaxZoom or 10
      local curZ = BatUI.WorldMap.zoom or 3
      local nextZ = math.max(minZ, math.min(maxZ, curZ + dir))
      if nextZ ~= curZ then
        BatUI.WorldMap.zoom = nextZ
        local loc = BatUI.State and BatUI.State.location
        if loc and loc.continent then
          BatUI.WorldMap.dirty[loc.continent:lower()] = true
        end
        BatUI.refreshWorldMap(true)
      end
    end)
  end

  BatUI.GUI.worldMapWin:hide()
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
    "<b>%s</b> %s &nbsp;|&nbsp; Zoom: %dx &nbsp;|&nbsp; %s",
    contLabel, coordsStr, BatUI.WorldMap.zoom or 3, rightInfo
  ))
end

function BatUI.refreshWorldMap(forceRebuild)
  if not BatUI.WorldMap.visible or not BatUI.GUI.worldMapWin then return end
  BatUI.updateWorldMapHeader()

  local loc = BatUI.State and BatUI.State.location
  local cont = (loc and loc.continent and loc.continent:lower()) or "laenor"
  local contLabel = cont:gsub("^%l", string.upper)
  local mode = BatUI.WorldMap.mode or "auto"
  local userPng = string.format("%s/%s.png", BatUI.WorldMapUserPngDir, cont)
  local hasUserPng = io.exists(userPng)

  if (mode == "png" or (mode == "auto" and hasUserPng)) and hasUserPng then
    BatUI.GUI.worldMapCanvas:echo("")
    BatUI.GUI.worldMapCanvas:setStyleSheet(string.format(
      "background-color: #0d0f14; border-image: url(%s) 0 0 0 0 stretch stretch;",
      userPng:gsub("\\", "/")
    ))
    return
  end

  local curZoom = BatUI.WorldMap.zoom or 3
  local fogBmp = string.format("%s/world_%s.bmp", BatUI.WorldMapDir, cont)
  if forceRebuild or BatUI.WorldMap.dirty[cont] or BatUI.WorldMap.lastRenderedZoom ~= curZoom or not io.exists(fogBmp) then
    BatUI.renderContinentMap(cont)
    BatUI.WorldMap.lastRenderedZoom = curZoom
  end

  if io.exists(fogBmp) then
    BatUI.GUI.worldMapCanvas:echo("")
    BatUI.GUI.worldMapCanvas:setStyleSheet(string.format(
      "background-color: #0d0f14; border-image: url(%s) 0 0 0 0 stretch stretch;",
      fogBmp:gsub("\\", "/")
    ))
  else
    BatUI.GUI.worldMapCanvas:setStyleSheet("background-color: #0d0f14; color: #88c0d0; font-size: 10pt;")
    BatUI.GUI.worldMapCanvas:echo(string.format(
      "<center>No explored tiles for <b>%s</b> yet.<br>Step outside to begin fog-of-war harvesting.</center>",
      contLabel
    ))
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
  else
    BatUI.GUI.worldMapWin:hide()
  end
end
