BatUI = BatUI or {}
BatUI.WorldMap = BatUI.WorldMap or {
  tiles = {},      -- [continent][x][y] = "RRGGBB" hex color
  dirty = {},      -- [continent] = true when new tiles need PNG re-encoding
  zoom = 3,        -- pixels per tile (clamped between minZoom and maxZoom)
  mode = "auto",   -- "auto", "fog", or "png"
  harvest = true,  -- passive background harvesting toggle
  visible = false, -- hidden by default for zero resource usage
}

BatUI.WorldMapDir = getMudletHomeDir() .. "/BatMUD_UI_data"
BatUI.WorldMapTilesFile = BatUI.WorldMapDir .. "/world_tiles.lua"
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
end

function BatUI.loadWorldMap()
  BatUI.ensureWorldMapDirs()
  if io.exists(BatUI.WorldMapTilesFile) then
    local loaded = {}
    table.load(BatUI.WorldMapTilesFile, loaded)
    BatUI.WorldMap.tiles = loaded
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
  -- 24-bit BMP stores pixels in B, G, R byte order
  local bytes = string.char(b, g, r)
  hexBgrCache[hex] = bytes
  return bytes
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

-- Records intermediate (X, Y) coordinates during fast server-side 'travel' bursts
function BatUI.recordTravelCoord(continent, x, y)
  if not BatUI.WorldMap.harvest or not continent or not x or not y then return end
  local cont = continent:lower()
  BatUI.WorldMap.tiles[cont] = BatUI.WorldMap.tiles[cont] or {}
  local mapGrid = BatUI.WorldMap.tiles[cont]
  mapGrid[x] = mapGrid[x] or {}
  if not mapGrid[x][y] then
    -- Mark traversed road/sea tile with road grey (#777777) until spec_map refines it
    mapGrid[x][y] = "777777"
    BatUI.markWorldMapDirty(cont)
  end
end

-- Parses BatMUD's 19-char spec_map box and stores visible #RRGGBB tiles around '*'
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

  local cont = loc.continent:lower()
  BatUI.WorldMap.tiles[cont] = BatUI.WorldMap.tiles[cont] or {}
  local mapGrid = BatUI.WorldMap.tiles[cont]
  local added = false

  local startRow = math.max(1, centerRowIdx - 2)
  local endRow = math.min(#gridRows, centerRowIdx + 2)
  for r = startRow, endRow do
    local dy = r - centerRowIdx
    local row = gridRows[r]
    for c = 1, 19 do
      local cell = row[c]
      if cell and cell.ch ~= " " then
        local dx = c - 10
        local tx, ty = loc.x + dx, loc.y + dy
        mapGrid[tx] = mapGrid[tx] or {}
        if cell.ch ~= "*" or not mapGrid[tx][ty] or mapGrid[tx][ty] == "777777" then
          if mapGrid[tx][ty] ~= cell.color then
            mapGrid[tx][ty] = cell.color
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

function BatUI.renderContinentMap(continent)
  continent = (continent or ""):lower()
  if continent == "" then return nil end

  BatUI.ensureWorldMapDirs()
  local outPath = string.format("%s/world_%s.bmp", BatUI.WorldMapDir, continent)
  local mapGrid = BatUI.WorldMap.tiles[continent] or {}

  local loc = BatUI.State and BatUI.State.location
  local px = (loc and loc.continent and loc.continent:lower() == continent) and loc.x or nil
  local py = (loc and loc.continent and loc.continent:lower() == continent) and loc.y or nil
  if not px or not py then return nil end

  -- Player-centered camera: keeps zoom locked without zooming out to distant areas
  local zoom = math.max(BatUI.worldmapMinZoom or 1, math.min(BatUI.worldmapMaxZoom or 8, BatUI.WorldMap.zoom or 3))
  local radiusX = math.max(20, math.floor(195 / zoom))
  local radiusY = math.max(18, math.floor(165 / zoom))
  local minX, maxX = px - radiusX, px + radiusX
  local minY, maxY = py - radiusY, py + radiusY

  local imgW = (maxX - minX + 1) * zoom
  local imgH = (maxY - minY + 1) * zoom
  local fogBgr = "\020\015\013"    -- #0D0F14 in BGR
  local playerBgr = "\255\255\000" -- #00FFFF cyan marker in BGR
  local bgrRows = {}

  for ty = minY, maxY do
    local rowChunks = {}
    for tx = minX, maxX do
      local cellBgr
      if tx == px and ty == py then
        cellBgr = playerBgr
      else
        local hex = mapGrid[tx] and mapGrid[tx][ty]
        cellBgr = hex and hexToBgrBytes(hex) or fogBgr
      end
      table.insert(rowChunks, cellBgr:rep(zoom))
    end
    local singleScanline = table.concat(rowChunks)
    for _ = 1, zoom do
      table.insert(bgrRows, singleScanline)
    end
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

  -- Draggable title bar using Mudlet's native Geyser.Label mouse callbacks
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

  -- Standard 120-unit notch accumulator (filters sub-notch rebound jitter with zero clock dependencies)
  if BatUI.GUI.worldMapCanvas.setWheelCallback then
    local wheelAccum = 0

    BatUI.GUI.worldMapCanvas:setWheelCallback(function(event)
      local delta = 0
      if type(event) == "table" then
        delta = event.angleDeltaY or (event.angleDelta and event.angleDelta.y) or event.y or 0
      elseif type(event) == "number" then
        delta = event
      end
      if delta == 0 then return end

      wheelAccum = wheelAccum + delta
      local step = 0
      if wheelAccum >= 120 then
        step = 1
        wheelAccum = wheelAccum - 120
      elseif wheelAccum <= -120 then
        step = -1
        wheelAccum = wheelAccum + 120
      end
      if step == 0 then return end

      local minZ = BatUI.worldmapMinZoom or 1
      local maxZ = BatUI.worldmapMaxZoom or 8
      local curZ = BatUI.WorldMap.zoom or 3
      local nextZ = math.max(minZ, math.min(maxZ, curZ + step))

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

function BatUI.refreshWorldMap(forceRebuild)
  if not BatUI.WorldMap.visible or not BatUI.GUI.worldMapWin then return end

  local loc = BatUI.State and BatUI.State.location
  local cont = (loc and loc.continent and loc.continent:lower()) or "laenor"
  local contLabel = cont:gsub("^%l", string.upper)
  local coordsStr = (loc and loc.x and loc.y) and string.format("(%d, %d)", loc.x, loc.y) or "(?, ?)"

  BatUI.GUI.worldMapHeader:echo(string.format(
    "<b>%s</b> %s &nbsp;|&nbsp; Zoom: %dx &nbsp;|&nbsp; Mode: %s &nbsp;|&nbsp; Harvest: %s",
    contLabel, coordsStr, BatUI.WorldMap.zoom or 3, BatUI.WorldMap.mode or "auto",
    BatUI.WorldMap.harvest and "ON" or "OFF"
  ))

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
