BatUI = BatUI or {}
BatUI.GUI = BatUI.GUI or {}
BatUI.ConfigFile = getMudletHomeDir() .. "/BatMUD_UI_config.lua"

function BatUI.saveConfig()
  table.save(BatUI.ConfigFile, { mapFontSize = BatUI.mapFontSize or 11 })
end

function BatUI.loadConfig()
  local cfg = {}
  if io.exists(BatUI.ConfigFile) then
    table.load(BatUI.ConfigFile, cfg)
  end
  BatUI.mapFontSize = cfg.mapFontSize or 11
end

function BatUI.setMapFontSize(size)
  size = math.max(6, math.min(20, tonumber(size) or 11))
  BatUI.mapFontSize = size

  local sideWidth = math.floor(size * 72)
  local mapHeight = math.floor(size * 22)

  setBorderRight(sideWidth + 5)
  BatUI.GUI.bottomBar:resize("-" .. (sideWidth + 10) .. "px", "60px")
  BatUI.GUI.sidebar:move("-" .. (sideWidth + 2) .. "px", 0)
  BatUI.GUI.sidebar:resize(sideWidth .. "px", "100%")

  BatUI.GUI.mapWin.height = mapHeight .. "px"
  BatUI.GUI.mapWin:setFontSize(size)
  BatUI.GUI.mapWin:resize(sideWidth .. "px", mapHeight .. "px")
  BatUI.GUI.sidebar:reposition()
  if BatUI.resizeFKeysBar then BatUI.resizeFKeysBar() end

  BatUI.saveConfig()
  cecho(string.format("\n<green>[BatUI] Map font size set to %d (Sidebar: %dpx, Map height: %dpx).\n", size, sideWidth, mapHeight))
end

--client-side party targeting
BatUI.partyTarget = BatUI.partyTarget or nil
partytarget = BatUI.partyTarget

function BatUI.refreshPartyHighlights()
  if not BatUI.GUI.partySlots then return end
  for y = 1, 3 do
    for x = 1, 3 do
      local cell = BatUI.GUI.partySlots[y] and BatUI.GUI.partySlots[y][x]
      local occupant = BatUI.State and BatUI.State.partyGrid and BatUI.State.partyGrid[y] and BatUI.State.partyGrid[y][x]
      if cell then
        if occupant and BatUI.partyTarget and occupant:lower() == BatUI.partyTarget:lower() then
          cell:setStyleSheet("background-color: #1e2d3d; border: 2px solid #88c0d0; color: #eceff4; font-size: 9pt; padding: 2px;")
        else
          cell:setStyleSheet("background-color: #16181d; border: 1px solid #2e3440; color: #d8dee9; font-size: 9pt; padding: 3px;")
        end
      end
    end
  end
end

function BatUI.setPartyTarget(name, silent)
  if not name or name == "" then
    BatUI.partyTarget = nil
    partytarget = nil
    BatUI.refreshPartyHighlights()
    if not silent then
      cecho("\n<yellow>[BatUI] Party target cleared.\n")
    end
    return
  end

  BatUI.partyTarget = name:lower()
  partytarget = BatUI.partyTarget
  BatUI.refreshPartyHighlights()
  if not silent then
    cecho(string.format("\n<cyan>[BatUI] Party target set to: <white>%s\n", BatUI.partyTarget))
  end
end

function BatUI.buildLayout()
  BatUI.loadConfig()

  local sideWidth = math.floor(BatUI.mapFontSize * 72)
  local mapHeight = math.floor(BatUI.mapFontSize * 22)

  setBorderRight(sideWidth + 5)
  setBorderBottom(65)

  -- 1. Bottom Vitals & Cast Bar Container
  BatUI.GUI.bottomBar = Geyser.HBox:new({
    name = "BatUI_BottomBar",
    x = 0, y = "-62px",
    width = "-" .. (sideWidth + 10) .. "px", height = "60px",
  })

  BatUI.GUI.hpBar = Geyser.Gauge:new({ name = "BatUI_HP" }, BatUI.GUI.bottomBar)
  BatUI.GUI.hpBar:setStyleSheet([[
    QProgressBar { background-color: #2b1111; border: 1px solid #552222; border-radius: 4px; text-align: center; color: white; font-weight: bold; }
    QProgressBar::chunk { background-color: #b82525; }
  ]])

  BatUI.GUI.spBar = Geyser.Gauge:new({ name = "BatUI_SP" }, BatUI.GUI.bottomBar)
  BatUI.GUI.spBar:setStyleSheet([[
    QProgressBar { background-color: #111b2b; border: 1px solid #223b55; border-radius: 4px; text-align: center; color: white; font-weight: bold; }
    QProgressBar::chunk { background-color: #2568b8; }
  ]])

  BatUI.GUI.epBar = Geyser.Gauge:new({ name = "BatUI_EP" }, BatUI.GUI.bottomBar)
  BatUI.GUI.epBar:setStyleSheet([[
    QProgressBar { background-color: #2b2611; border: 1px solid #554b22; border-radius: 4px; text-align: center; color: white; font-weight: bold; }
    QProgressBar::chunk { background-color: #b89b25; }
  ]])

  BatUI.GUI.castBar = Geyser.Gauge:new({ name = "BatUI_Cast" }, BatUI.GUI.bottomBar)
  BatUI.GUI.castBar:setText("Idle")
  BatUI.GUI.castBar:setValue(0, 100)

  -- 2. Right Sidebar Container
  BatUI.GUI.sidebar = Geyser.VBox:new({
    name = "BatUI_Sidebar",
    x = "-" .. (sideWidth + 2) .. "px", y = 0,
    width = sideWidth .. "px", height = "100%",
  })

  BatUI.GUI.statusBanner = Geyser.Label:new({
    name = "BatUI_StatusBanner",
    height = "26px",
    v_policy = Geyser.Fixed,
  }, BatUI.GUI.sidebar)
  BatUI.GUI.statusBanner:setStyleSheet("background-color: #1e1e1e; color: #88ff88; font-weight: bold; padding-left: 6px;")
  BatUI.GUI.statusBanner:echo("Status: OK")
  
  BatUI.GUI.locationBar = Geyser.Label:new({
    name = "BatUI_LocationBar",
    height = "24px",
    v_policy = Geyser.Fixed,
  }, BatUI.GUI.sidebar)
  BatUI.GUI.locationBar:setStyleSheet("background-color: #16181d; border-bottom: 1px solid #2e3440; color: #88c0d0; font-size: 9pt; padding-left: 6px;")
  BatUI.GUI.locationBar:echo("Location: Unknown | Exp: 0")

  BatUI.GUI.targetBar = Geyser.Gauge:new({
    name = "BatUI_TargetBar",
    height = "26px",
    v_policy = Geyser.Fixed,
  }, BatUI.GUI.sidebar)
  BatUI.GUI.targetBar:setStyleSheet([[
    QProgressBar { background-color: #222; border: 1px solid #444; text-align: center; color: white; }
    QProgressBar::chunk { background-color: #9e2a2b; }
  ]])
  BatUI.GUI.targetBar:setValue(0, 100, "No Target")

  -- 3. 9-Spot Party Formation Grid (3x3 slots for X=1..3, Y=1..3)
  BatUI.GUI.partyFrame = Geyser.VBox:new({
    name = "BatUI_PartyFrame",
    height = "190px",
    v_policy = Geyser.Fixed,
  }, BatUI.GUI.sidebar)

  BatUI.GUI.partySlots = {}
  for y = 1, 3 do
    local row = Geyser.HBox:new({ name = "BatUI_PartyRow_" .. y }, BatUI.GUI.partyFrame)
    BatUI.GUI.partySlots[y] = {}
    for x = 1, 3 do
      local cell = Geyser.Label:new({ name = string.format("BatUI_Party_%d_%d", x, y) }, row)
      cell:setStyleSheet("background-color: #16181d; border: 1px solid #2e3440; color: #d8dee9; font-size: 9pt; padding: 3px;")
      cell:echo(string.format("<center><span style='color:#4c566a'>[%d,%d] Empty</span></center>", x, y))
      local slotX, slotY = x, y
      cell:setClickCallback(function()
        local occupant = BatUI.State and BatUI.State.partyGrid and BatUI.State.partyGrid[slotY] and BatUI.State.partyGrid[slotY][slotX]
        if not occupant then return end
        if BatUI.partyTarget and BatUI.partyTarget:lower() == occupant:lower() then
          BatUI.setPartyTarget(nil)
        else
          BatUI.setPartyTarget(occupant)
        end
      end)
      BatUI.GUI.partySlots[y][x] = cell
    end
  end


  -- 4. Active Prots & Buff Timers Panel (Code 64)
  BatUI.GUI.protWin = Geyser.Label:new({
    name = "BatUI_ProtWin",
    height = "60px",
    v_policy = Geyser.Fixed,
  }, BatUI.GUI.sidebar)
  BatUI.GUI.protWin:setStyleSheet("background-color: #15171c; border: 1px solid #2e3440; color: #eceff4; font-size: 9pt; padding: 4px;")
  BatUI.GUI.protWin:echo("<span style='color:#616e88'>Active Effects: None</span>")

  -- 5. Dedicated MiniConsoles: Map, Channels, and Battle Spam
  local function getBestMonoFont()
    local fonts = getAvailableFonts()
    for _, name in ipairs({
      "Consolas",
      "Cascadia Mono",
      "DejaVu Sans Mono",
      "Bitstream Vera Sans Mono",
      "Liberation Mono",
      "Menlo",
    }) do
      if fonts[name] then
        return name
      end
    end
    return "Monospace"
  end

  BatUI.GUI.mapWin = Geyser.MiniConsole:new({
    name = "BatUI_MapWin",
    height = mapHeight .. "px",
    v_policy = Geyser.Fixed,
    autoWrap = false,
    color = "#0d0f12",
    font = getBestMonoFont(),
    fontSize = BatUI.mapFontSize,
  }, BatUI.GUI.sidebar)

  BatUI.GUI.chatWin = Geyser.MiniConsole:new({
    name = "BatUI_ChatWin",
    height = "180px",
    autoWrap = true,
    color = "#111317",
    fontSize = 10,
  }, BatUI.GUI.sidebar)

  BatUI.GUI.battleWin = Geyser.MiniConsole:new({
    name = "BatUI_BattleWin",
    autoWrap = true,
    color = "#141010",
    fontSize = 9,
  }, BatUI.GUI.sidebar)
end
