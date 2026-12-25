BatUI = BatUI or {}
BatUI.FKeys = BatUI.FKeys or { visible = true, bindings = {}, keyIds = {}, boxes = {}, flashTimers = {}, container = nil, editor = nil, editIdx = 1, editMod = "none" }
BatUI.FKeysFile = getMudletHomeDir() .. "/BatMUD_UI_data/fkey_binds.lua"
local STYLE_IDLE = "QLabel { background-color: #181c24; border: 1px solid #323a48; border-radius: 3px; } QLabel:hover { background-color: #232936; border: 1px solid #5e81ac; }"
local STYLE_FLASH = "QLabel { background-color: #2e5077; border: 1px solid #88c0d0; border-radius: 3px; }"
local function getModOrder()
  local km = mudlet and mudlet.keymodifier or {}
  local s, c = km.Shift or 0x02000000, km.Control or 0x04000000
  return {
    { id = "none", short = "F", label = "F", mask = 0 },
    { id = "shift", short = "Shift", label = "Shift+F", mask = s },
    { id = "ctrl", short = "Ctrl", label = "Ctrl+F", mask = c },
    { id = "ctrl+shift", short = "Ctrl+Shift", label = "Ctrl+Shift+F", mask = c + s },
  }
end
local function normalizeMod(raw)
  if not raw or raw == "" or raw == "none" then return "none" end
  local m = raw:lower():gsub("%s+", "")
  if m == "shift" or m == "s" then return "shift" end
  if m == "ctrl" or m == "control" or m == "c" then return "ctrl" end
  if m == "ctrl+shift" or m == "shift+ctrl" or m == "cs" or m == "sc" then return "ctrl+shift" end
  return nil
end
local function fitPreview(cmd, maxChars)
  if not cmd or cmd == "" then return "" end
  local clean = cmd:gsub("^lua:", ""):gsub("^%s+", "")
  return (#clean > maxChars) and clean:sub(1, math.max(1, maxChars)) or clean
end
function BatUI.saveFKeys()
  if not io.exists(getMudletHomeDir() .. "/BatMUD_UI_data") then lfs.mkdir(getMudletHomeDir() .. "/BatMUD_UI_data") end
  table.save(BatUI.FKeysFile, { visible = BatUI.FKeys.visible and true or false, bindings = BatUI.FKeys.bindings or {} })
end
function BatUI.flashFKeyBox(idx)
  local box = BatUI.FKeys.boxes[idx]
  if not box or not box.bg then return end
  box.bg:setStyleSheet(STYLE_FLASH)
  if BatUI.FKeys.flashTimers[idx] then killTimer(BatUI.FKeys.flashTimers[idx]) end
  BatUI.FKeys.flashTimers[idx] = tempTimer(0.18, function()
    BatUI.FKeys.flashTimers[idx] = nil
    if BatUI.FKeys.boxes[idx] and BatUI.FKeys.boxes[idx].bg then BatUI.FKeys.boxes[idx].bg:setStyleSheet(STYLE_IDLE) end
  end)
end
function BatUI.executeFKey(mod, idx)
  BatUI.flashFKeyBox(idx)
  local slot = BatUI.FKeys.bindings[idx]
  local cmd = slot and slot[mod]
  if not cmd or cmd == "" then return end
  if cmd:sub(1, 4):lower() == "lua:" then
    local fn, err = loadstring(cmd:sub(5))
    if fn then
      local ok, runErr = pcall(fn)
      if not ok then cecho(string.format("\n<red>[BatUI F%d Error] %s\n", idx, tostring(runErr))) end
    else
      cecho(string.format("\n<red>[BatUI F%d Syntax Error] %s\n", idx, tostring(err)))
    end
  else
    for part in cmd:gmatch("[^;]+") do
      local trimmed = part:match("^%s*(.-)%s*$")
      if trimmed ~= "" then expandAlias(trimmed) end
    end
  end
end
function BatUI.registerAllFKeys()
  for _, id in ipairs(BatUI.FKeys.keyIds) do if id then killKey(id) end end
  BatUI.FKeys.keyIds = {}
  for idx = 1, 12 do
    local keyCode = mudlet and mudlet.key and mudlet.key["F" .. idx]
    if keyCode then
      for _, m in ipairs(getModOrder()) do
        local slot = BatUI.FKeys.bindings[idx]
        if m.id == "none" or (slot and slot[m.id] and slot[m.id] ~= "") then
          table.insert(BatUI.FKeys.keyIds, tempKey(m.mask, keyCode, function() BatUI.executeFKey(m.id, idx) end))
        end
      end
    end
  end
end
function BatUI.getFKeysBarWidth()
  local sideWidth = math.floor((BatUI.mapFontSize or 11) * 72)
  return math.max(360, getMainWindowSize() - sideWidth - 8)
end
function BatUI.updateTopBorder()
  if not BatUI.FKeys.visible then setBorderTop(0)
  elseif BatUI.FKeys.editor and not BatUI.FKeys.editor.hidden then setBorderTop(64)
  else setBorderTop(30) end
end
function BatUI.closeFKeyEditor()
  if BatUI.FKeys.editor then BatUI.FKeys.editor:hide() end
  BatUI.updateTopBorder()
end
function BatUI.selectFKeyEditorTab(mod)
  BatUI.FKeys.editMod = mod
  local idx = BatUI.FKeys.editIdx or 1
  local slot = BatUI.FKeys.bindings[idx] or {}
  if BatUI.FKeys.editTabs then
    for _, m in ipairs(getModOrder()) do
      local tab = BatUI.FKeys.editTabs[m.id]
      if tab then
        local active = (m.id == mod)
        tab:setStyleSheet(active and "QLabel { background-color: #3b4252; color: #88c0d0; border: 1px solid #88c0d0; border-radius: 3px; font-weight: bold; font-size: 8pt; }" or "QLabel { background-color: #1e222a; color: #9aa5b1; border: 1px solid #323a48; border-radius: 3px; font-size: 8pt; }")
      end
    end
  end
  if BatUI.FKeys.editInput then BatUI.FKeys.editInput:print(slot[mod] or "") end
end
function BatUI.openFKeyEditor(idx, mod)
  BatUI.FKeys.editIdx = idx or 1
  BatUI.FKeys.editMod = mod or "none"
  if not BatUI.FKeys.editor then
    local barW = BatUI.getFKeysBarWidth()
    local ed = Geyser.Container:new({ name = "BatUI_FKeyEditor", x = 2, y = 29, width = barW .. "px", height = "32px" })
    BatUI.FKeys.editor = ed
    local bg = Geyser.Label:new({ name = "BatUI_FKeyEditorBg", x = 0, y = 0, width = "100%", height = "100%" }, ed)
    bg:setStyleSheet("QLabel { background-color: #141820; border: 1px solid #4c566a; border-radius: 3px; }")
    BatUI.FKeys.editTabs = {}
    local tabX = 4
    for _, m in ipairs(getModOrder()) do
      local tabW = (m.id == "ctrl+shift") and 66 or 44
      local tab = Geyser.Label:new({ name = "BatUI_FKeyTab_" .. m.id, x = tabX, y = 4, width = tabW .. "px", height = "24px" }, ed)
      tab:echo("<center>" .. ((m.id == "none") and ("F" .. idx) or m.short) .. "</center>")
      tab:setClickCallback(function() BatUI.selectFKeyEditorTab(m.id) end)
      BatUI.FKeys.editTabs[m.id] = tab
      tabX = tabX + tabW + 3
    end
    local cmdLine = Geyser.CommandLine:new({ name = "BatUI_FKeyInput", x = tabX + 2, y = 4, width = "-58px", height = "24px" }, ed)
    cmdLine:setStyleSheet("QPlainTextEdit { background-color: #0f1218; color: #eceff4; border: 1px solid #5e81ac; border-radius: 3px; font-family: 'Consolas', 'DejaVu Sans Mono', monospace; font-size: 9pt; padding: 2px 4px; }")
    cmdLine:setAction(function(text) BatUI.setFKeyBinding(BatUI.FKeys.editMod, BatUI.FKeys.editIdx, text); BatUI.closeFKeyEditor() end)
    BatUI.FKeys.editInput = cmdLine
    local closeBtn = Geyser.Label:new({ name = "BatUI_FKeyEditorClose", x = "-52px", y = 4, width = "48px", height = "24px" }, ed)
    closeBtn:setStyleSheet("QLabel { background-color: #2e3440; color: #d8dee9; border: 1px solid #4c566a; border-radius: 3px; font-size: 8pt; } QLabel:hover { background-color: #bf616a; color: #ffffff; }")
    closeBtn:echo("<center>Done</center>")
    closeBtn:setClickCallback(function() BatUI.closeFKeyEditor() end)
  end
  if BatUI.FKeys.editTabs and BatUI.FKeys.editTabs["none"] then BatUI.FKeys.editTabs["none"]:echo("<center>F" .. BatUI.FKeys.editIdx .. "</center>") end
  BatUI.FKeys.editor:resize(BatUI.getFKeysBarWidth() .. "px", "32px")
  BatUI.FKeys.editor:show()
  BatUI.selectFKeyEditorTab(BatUI.FKeys.editMod)
  BatUI.updateTopBorder()
end
function BatUI.buildFKeysBar()
  if BatUI.FKeys.container then return end
  BatUI.FKeys.container = Geyser.Container:new({ name = "BatUI_FKeysBar", x = 2, y = 0, width = BatUI.getFKeysBarWidth() .. "px", height = "28px" })
  for idx = 1, 12 do
    local cell = Geyser.Container:new({ name = "BatUI_FKeyCell_" .. idx, x = string.format("%.4f%%", ((idx - 1) / 12) * 100), y = 0, width = string.format("%.4f%%", (1 / 12) * 100), height = "100%" }, BatUI.FKeys.container)
    local bg = Geyser.Label:new({ name = "BatUI_FKeyBg_" .. idx, x = 1, y = 1, width = "-2px", height = "-2px" }, cell)
    bg:setStyleSheet(STYLE_IDLE)
    bg:setClickCallback(function(ev)
      if ev and ev.button == "RightButton" then
        BatUI.openFKeyEditor(idx, "none")
      else
        BatUI.executeFKey("none", idx)
      end
    end)
    local topLbl = Geyser.Label:new({ name = "BatUI_FKeyTop_" .. idx, x = 2, y = 1, width = "-4px", height = "11px" }, cell)
    topLbl:setStyleSheet("background-color: transparent; color: #7f8c9a; font-family: 'Consolas', 'DejaVu Sans Mono', monospace; font-size: 7pt;")
    topLbl:echo("<center>F" .. idx .. "</center>")
    if topLbl.enableClickthrough then topLbl:enableClickthrough() end
    local botLbl = Geyser.Label:new({ name = "BatUI_FKeyBot_" .. idx, x = 2, y = 12, width = "-4px", height = "13px" }, cell)
    botLbl:setStyleSheet("background-color: transparent; color: #eceff4; font-family: 'Consolas', 'DejaVu Sans Mono', monospace; font-size: 7pt;")
    botLbl:echo("<center></center>")
    if botLbl.enableClickthrough then botLbl:enableClickthrough() end
    BatUI.FKeys.boxes[idx] = { cell = cell, bg = bg, top = topLbl, bot = botLbl }
  end
  BatUI.refreshFKeysBar()
  if not BatUI.FKeys.visible then BatUI.FKeys.container:hide() end
end
function BatUI.refreshFKeysBar()
  if not BatUI.FKeys.container then return end
  local boxW = math.floor(BatUI.getFKeysBarWidth() / 12) - 6
  local maxChars = math.max(4, math.floor(boxW / 5.4))
  for idx = 1, 12 do
    local box = BatUI.FKeys.boxes[idx]
    if box then
      local slot = BatUI.FKeys.bindings[idx]
      box.bot:echo("<center>" .. fitPreview(slot and slot["none"] or "", maxChars) .. "</center>")
    end
  end
end
function BatUI.resizeFKeysBar()
  if not BatUI.FKeys.container then return end
  local barW = BatUI.getFKeysBarWidth()
  BatUI.FKeys.container:resize(barW .. "px", "28px")
  if BatUI.FKeys.editor then BatUI.FKeys.editor:resize(barW .. "px", "32px") end
  BatUI.refreshFKeysBar()
  BatUI.updateTopBorder()
end
function BatUI.setFKeysVisible(show)
  BatUI.FKeys.visible = show and true or false
  if not BatUI.FKeys.container then BatUI.buildFKeysBar() end
  if BatUI.FKeys.visible then BatUI.refreshFKeysBar(); BatUI.FKeys.container:show(); BatUI.resizeFKeysBar()
  else BatUI.FKeys.container:hide(); BatUI.closeFKeyEditor() end
  BatUI.saveFKeys()
end
function BatUI.printFKeyInfo(idx)
  local slot = BatUI.FKeys.bindings[idx] or {}
  cecho(string.format("\n<cyan>[BatUI F%d Bindings]\n", idx))
  local any = false
  for _, m in ipairs(getModOrder()) do
    local val = slot[m.id]
    if val and val ~= "" then cecho(string.format("  <yellow>%s%d<reset>: <white>%s\n", m.label, idx, val)); any = true end
  end
  if not any then cecho("  <gray>(none bound — right-click F" .. idx .. " box to set)\n") end
end
function BatUI.setFKeyBinding(modRaw, idxRaw, cmdRaw)
  local mod = normalizeMod(modRaw)
  local idx = tonumber(idxRaw)
  if not mod or not idx or idx < 1 or idx > 12 then cecho("\n<yellow>[BatUI] Usage: fkey [shift|ctrl|ctrl+shift] <1-12> <command | lua:... | clear>\n"); return end
  BatUI.FKeys.bindings[idx] = BatUI.FKeys.bindings[idx] or {}
  local trimmed = (cmdRaw or ""):match("^%s*(.-)%s*$")
  local tag = (mod == "none") and "F" or (mod:gsub("^%l", string.upper) .. "+F")
  if trimmed == "" or trimmed:lower() == "clear" or trimmed:lower() == "off" then
    BatUI.FKeys.bindings[idx][mod] = nil
    cecho(string.format("\n<yellow>[BatUI] Cleared %s%d.\n", tag, idx))
  else
    BatUI.FKeys.bindings[idx][mod] = trimmed
    cecho(string.format("\n<green>[BatUI] Bound %s%d -> <white>%s\n", tag, idx, trimmed))
  end
  BatUI.registerAllFKeys(); BatUI.refreshFKeysBar(); BatUI.saveFKeys()
end
function BatUI.loadFKeys()
  if io.exists(BatUI.FKeysFile) then
    local saved = {}
    table.load(BatUI.FKeysFile, saved)
    if saved.visible ~= nil then BatUI.FKeys.visible = saved.visible and true or false end
    BatUI.FKeys.bindings = saved.bindings or {}
  end
  tempTimer(0.1, function()
    if BatUI.registerAllFKeys then BatUI.registerAllFKeys() end
    if BatUI.FKeys.visible then BatUI.setFKeysVisible(true) else setBorderTop(0) end
  end)
end
