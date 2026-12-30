pcall(dofile, getMudletHomeDir() .. "/BatMUD_UI/config.lua")
BatUI = BatUI or {}

function BatUI.init()
  -- 1. Enable C++ in-band delimiter interception in Mudlet's TBuffer
  if setCustomEscapeDelimiters then
	setCustomEscapeDelimiters("\27<", "\27>", "\27|", {
	  reset = "00",
	  fg = "20",
	  bg = "21",
	  bold = "22",
	  italic = "23",
	  underline = "24",
	  blink = "25",
	  reset2 = "29",
	  inlineCodes = { "30", "31" },
	})
  else
    cecho("\n<red>[BatUI Error] This build of Mudlet lacks setCustomEscapeDelimiters().\n")
    return
  end

  -- 2. Build Geyser gauges, consoles, and 3x3 party grid
  BatUI.buildLayout()

  if BatUI.loadWorldMap then
    BatUI.loadWorldMap()
  end

  if BatUI.loadFKeys then
    BatUI.loadFKeys()
  end
  if BatUI.fkeysResizeHandlerId then
    killAnonymousEventHandler(BatUI.fkeysResizeHandlerId)
  end
  BatUI.fkeysResizeHandlerId = registerAnonymousEventHandler("sysWindowResizeEvent", function()
    if BatUI.resizeFKeysBar then BatUI.resizeFKeysBar() end
  end)

  -- 3. Register single fast event handler for sysCustomEscapeReceived
  if BatUI.eventHandlerId then
    killAnonymousEventHandler(BatUI.eventHandlerId)
  end

  BatUI.eventHandlerId = registerAnonymousEventHandler("sysCustomEscapeReceived", function(_, code, arg, body)
    local handler = BatUI.Handlers[code]
    if handler then
      handler(arg, body)
    end
  end)

  -- 4. Send Batclient magic handshake (\27bc 1\n\27<vbcp/1.0>) strictly upon connecting
  if BatUI.connectHandlerId then
    killAnonymousEventHandler(BatUI.connectHandlerId)
  end
  BatUI.connectHandlerId = registerAnonymousEventHandler("sysConnectionEvent", function()
    tempTimer(0.5, function()
      send("\27bc 1\n\27<vbcp/1.0>", false)
    end)
  end)

  -- 6. Save explored overworld tiles on disconnect
  if BatUI.worldmapSaveHandlerId then
    killAnonymousEventHandler(BatUI.worldmapSaveHandlerId)
  end
  BatUI.worldmapSaveHandlerId = registerAnonymousEventHandler("sysDisconnectionEvent", function()
    if BatUI.saveWorldMap then
      BatUI.saveWorldMap()
    end
  end)

  -- 7. In-game alias to adjust map & room description font size live (e.g., "mapfont 11")
  if BatUI.fontAliasId then
    killAlias(BatUI.fontAliasId)
  end
  BatUI.fontAliasId = tempAlias("^mapfont\\s+(\\d+)$", function()
    BatUI.setMapFontSize(matches[2])
    send("look", false)
  end)

  -- 8. Expand @partytarget, @target, and @lasttarget in outgoing commands before sending to BatMUD
  if BatUI.sendHandlerId then
    killAnonymousEventHandler(BatUI.sendHandlerId)
  end
  BatUI.sendHandlerId = registerAnonymousEventHandler("sysDataSendRequest", function(_, cmd)
    if not cmd then return end
    local hasParty = cmd:find("@partytarget", 1, true)
    local hasTarget = cmd:find("@target", 1, true)
    local hasLastTarget = cmd:find("@lasttarget", 1, true)
    if not hasParty and not hasTarget and not hasLastTarget then
      return
    end

    if hasParty and (not BatUI.partyTarget or BatUI.partyTarget == "") then
      cecho("\n<yellow>[BatUI] No party target selected! Click a party member in the 3x3 grid or use 'pt <name>'.\n")
      denyCurrentSend()
      return
    end
    if hasTarget and (not BatUI.target or BatUI.target == "") then
      cecho("\n<yellow>[BatUI] No enemy target active! Engage a target or use 'mt <name>'.\n")
      denyCurrentSend()
      return
    end
    if hasLastTarget and (not BatUI.lastTarget or BatUI.lastTarget == "") then
      cecho("\n<yellow>[BatUI] No previous enemy target recorded yet.\n")
      denyCurrentSend()
      return
    end

    local expanded = cmd
    if hasParty then
      expanded = expanded:gsub("@partytarget", BatUI.partyTarget)
    end
    if hasTarget then
      expanded = expanded:gsub("@target", BatUI.target)
    end
    if hasLastTarget then
      expanded = expanded:gsub("@lasttarget", BatUI.lastTarget)
    end
    denyCurrentSend()
    send(expanded, false)
  end)

  -- 9. Optional command-line party target helper: "pt" (show) or "pt <name>" (set/clear)
  if BatUI.ptAliasId then
    killAlias(BatUI.ptAliasId)
  end
  BatUI.ptAliasId = tempAlias("^pt(.*)$", function()
    local rest = matches[2] or ""
    if rest ~= "" and not rest:match("^%s") then
      send("pt" .. rest, false)
      return
    end
    local arg = rest:match("^%s*(.-)%s*$") or ""
    if arg == "" then
      if BatUI.partyTarget then
        cecho(string.format("\n<cyan>[BatUI] Current party target: <white>%s <gray>(use 'pt clear' to unset)\n", BatUI.partyTarget))
      else
        cecho("\n<yellow>[BatUI] No party target selected. Click a party cell or type 'pt <name>'.\n")
      end
    elseif arg:lower() == "clear" or arg:lower() == "none" then
      BatUI.setPartyTarget(nil)
    else
      BatUI.setPartyTarget(arg)
    end
  end)

  -- 10. Optional command-line enemy target helper: "mt" (show), "mt <name>" (pre-set), or "mt clear"
  if BatUI.mtAliasId then
    killAlias(BatUI.mtAliasId)
  end
  BatUI.mtAliasId = tempAlias("^mt(.*)$", function()
    local rest = matches[2] or ""
    if rest ~= "" and not rest:match("^%s") then
      send("mt" .. rest, false)
      return
    end
    local arg = rest:match("^%s*(.-)%s*$") or ""
    if arg == "" then
      local cur = BatUI.target or "none"
      local prev = BatUI.lastTarget or "none"
      cecho(string.format("\n<cyan>[BatUI] Current @target: <white>%s <gray>| @lasttarget: <white>%s\n", cur, prev))
    elseif arg:lower() == "clear" or arg:lower() == "none" then
      BatUI.target = nil
      BatUI.lastTarget = nil
      target = nil
      lasttarget = nil
      cecho("\n<yellow>[BatUI] Enemy target cleared.\n")
    else
      BatUI.target = arg
      BatUI.lastTarget = arg
      target = arg
      lasttarget = arg
      cecho(string.format("\n<cyan>[BatUI] Enemy target pre-set to: <white>%s\n", arg))
    end
  end)

  -- 11. Optional indoor 2D mapper helper: "mapfix" redraws special-exit dotted lines after dragging rooms
  if BatUI.mapfixAliasId then
    killAlias(BatUI.mapfixAliasId)
  end
  BatUI.mapfixAliasId = tempAlias("^mapfix$", function()
    if BatUI.refreshAreaLines then
      BatUI.refreshAreaLines()
      cecho("\n<green>[BatUI] Redrew special-exit lines for the current area.\n")
    end
  end)
end

  -- 12. Toggleable Overworld Continent Map Viewer, POI Pins & Fog-of-War Controls
  if BatUI.worldmapAliasId then
    killAlias(BatUI.worldmapAliasId)
  end
  BatUI.worldmapAliasId = tempAlias("^worldmap(.*)$", function()
    local rest = matches[2] or ""
    if rest ~= "" and not rest:match("^%s") then
      send("worldmap" .. rest, false)
      return
    end
    local rawArg = rest:match("^%s*(.-)%s*$") or ""
    local arg = rawArg:lower()

    if arg == "" then
      BatUI.toggleWorldMap()
    elseif arg == "save" then
      BatUI.saveWorldMap()
      cecho("\n<green>[BatUI] Saved overworld tiles and POIs to BatMUD_UI_data/.\n")
    elseif arg:match("^zoom%s+%d+$") then
      local z = tonumber(arg:match("^zoom%s+(%d+)$"))
      local minZ, maxZ = BatUI.worldmapMinZoom or 1, BatUI.worldmapMaxZoom or 10
      BatUI.WorldMap.zoom = math.max(minZ, math.min(maxZ, z))
      local loc = BatUI.State and BatUI.State.location
      if loc and loc.continent then
        BatUI.WorldMap.dirty[loc.continent:lower()] = true
      end
      cecho(string.format("\n<cyan>[BatUI] Overworld map zoom set to %dx (bounds: %dx–%dx).\n", BatUI.WorldMap.zoom, minZ, maxZ))
      BatUI.refreshWorldMap(true)
    elseif arg == "mode auto" or arg == "mode fog" or arg == "mode png" then
      BatUI.WorldMap.mode = arg:match("^mode%s+(%S+)$")
      cecho(string.format("\n<cyan>[BatUI] Overworld map mode set to: <white>%s\n", BatUI.WorldMap.mode))
      BatUI.refreshWorldMap(true)
    elseif arg == "labels auto" or arg == "labels on" or arg == "labels off" then
      BatUI.WorldMap.labels = arg:match("^labels%s+(%S+)$")
      local loc = BatUI.State and BatUI.State.location
      if loc and loc.continent then
        BatUI.WorldMap.dirty[loc.continent:lower()] = true
      end
      cecho(string.format("\n<cyan>[BatUI] Overworld map POI labels set to: <white>%s\n", BatUI.WorldMap.labels))
      BatUI.refreshWorldMap(true)
    elseif arg == "harvest on" or arg == "harvest off" then
      BatUI.WorldMap.harvest = (arg == "harvest on")
      cecho(string.format("\n<cyan>[BatUI] Background terrain harvesting: <white>%s\n", BatUI.WorldMap.harvest and "ON" or "OFF"))
      BatUI.refreshWorldMap(false)
    elseif rawArg:match("^[Pp][Ii][Nn]%s+.+$") then
      local pinName = rawArg:match("^[Pp][Ii][Nn]%s+(.+)$")
      local loc = BatUI.State and BatUI.State.location
      if loc and not loc.indoors and loc.continent and loc.x and loc.y then
        BatUI.addWorldPoi(loc.continent, loc.x, loc.y, pinName, true)
        cecho(string.format("\n<green>[BatUI] Pinned '<white>%s<green>' at %s (%d, %d).\n", pinName, loc.continent, loc.x, loc.y))
        BatUI.refreshWorldMap(true)
      else
        cecho("\n<yellow>[BatUI] You must be standing on the overworld to drop a map pin.\n")
      end
    elseif arg == "unpin" then
      local loc = BatUI.State and BatUI.State.location
      if loc and not loc.indoors and loc.continent and loc.x and loc.y then
        if BatUI.removeWorldPoi(loc.continent, loc.x, loc.y) then
          cecho(string.format("\n<yellow>[BatUI] Removed map pin at %s (%d, %d).\n", loc.continent, loc.x, loc.y))
          BatUI.refreshWorldMap(true)
        else
          cecho("\n<yellow>[BatUI] No map pin found at your current coordinates.\n")
        end
      else
        cecho("\n<yellow>[BatUI] You must be standing on the overworld to remove a map pin.\n")
      end
    elseif arg == "export" or arg:match("^export%s+") then
      local outPath = rawArg:match("^[Ee][Xx][Pp][Oo][Rr][Tt]%s+(.+)$")
      if BatUI.exportWorldMap then BatUI.exportWorldMap(outPath) end
    elseif arg == "merge" or arg:match("^merge%s+") then
      local srcPath = rawArg:match("^[Mm][Ee][Rr][Gg][Ee]%s+(.+)$")
      if BatUI.mergeWorldMap then BatUI.mergeWorldMap(srcPath) end
    else
      cecho("\n<yellow>[BatUI] Usage: worldmap | zoom <1-10> | mode <auto|fog|png> | labels <auto|on|off> | pin <name> | unpin | harvest <on|off> | save | export [file] | merge [file|dir]\n")
    end
  end)
  
  if BatUI.mapperAliasId then killAlias(BatUI.mapperAliasId) end
  BatUI.mapperAliasId = tempAlias("^mapper(.*)$", function()
    local rawArg = (matches[2] or ""):match("^%s*(.-)%s*$")
    local arg = rawArg:lower()
    if arg == "export" or arg:match("^export%s+") then
      if BatUI.exportMapper then BatUI.exportMapper(rawArg:match("^[Ee][Xx][Pp][Oo][Rr][Tt]%s+(.+)$")) end
    elseif arg == "merge" or arg:match("^merge%s+") then
      if BatUI.mergeMapper then BatUI.mergeMapper(rawArg:match("^[Mm][Ee][Rr][Gg][Ee]%s+(.+)$")) end
    elseif arg == "save" then
      if saveMap then saveMap() end
      cecho("\n<green>[BatUI] 2D Mapper database saved.\n")
    else
      cecho("\n<yellow>[BatUI] Usage: mapper export [file] | mapper merge [file|dir] | mapper save\n")
    end
  end)

  -- 13. Capture BatMUD's 21x13 overworld 'map' command output ("You glance around.") for mob-free terrain harvesting
  if BatUI.bigMapTriggerId then
    killTrigger(BatUI.bigMapTriggerId)
  end
  BatUI.bigMapTriggerId = tempExactMatchTrigger("You glance around.", function()
    local loc = BatUI.State and BatUI.State.location
    if not loc or loc.indoors or not BatUI.WorldMap or not BatUI.WorldMap.harvest then return end

    local capturedRows = {}
    local lineCount = 0
    if BatUI.bigMapLineTrigId then
      killTrigger(BatUI.bigMapLineTrigId)
    end
    BatUI.bigMapLineTrigId = tempRegexTrigger("^.{21}$", function()
      lineCount = lineCount + 1
      local rawLine = getCurrentLine()
      local rowCells = {}
      for col = 1, 21 do
        selectString(rawLine:sub(col, col), 1)
        moveCursor(0, getLineNumber())
        selectSection(col - 1, 1)
        local r, g, b = getFgColor()
        local hex = string.format("%02X%02X%02X", r or 128, g or 128, b or 128)
        table.insert(rowCells, { ch = rawLine:sub(col, col), color = hex })
      end
      deselect()
      table.insert(capturedRows, rowCells)

      if lineCount >= 13 then
        killTrigger(BatUI.bigMapLineTrigId)
        BatUI.bigMapLineTrigId = nil
        if BatUI.harvestBigMap then
          BatUI.harvestBigMap(capturedRows)
        end
      end
    end, 13)
  end)
  
  -- 14. Toggle and configure 12-box F1-F12 macro strip
  if BatUI.fkeysToggleAliasId then killAlias(BatUI.fkeysToggleAliasId) end
  BatUI.fkeysToggleAliasId = tempAlias("^fkeys(?:\\s+(.*))?$", function()
    local arg = (matches[2] or ""):match("^%s*(.-)%s*$"):lower()
    if arg == "" or arg == "toggle" then
      BatUI.setFKeysVisible(not BatUI.FKeys.visible)
    elseif arg == "on" or arg == "show" then
      BatUI.setFKeysVisible(true)
    elseif arg == "off" or arg == "hide" then
      BatUI.setFKeysVisible(false)
    elseif arg == "list" then
      for idx = 1, 12 do BatUI.printFKeyInfo(idx) end
    else
      cecho("\n<yellow>[BatUI] Usage: fkeys [on|off|toggle|list]\n")
    end
  end)

  if BatUI.fkeyBindAliasId then killAlias(BatUI.fkeyBindAliasId) end
  BatUI.fkeyBindAliasId = tempAlias("^fkey(?:\\s+(.*))?$", function()
    local raw = (matches[2] or ""):match("^%s*(.-)%s*$")
    local mod, idx, cmd = raw:match("^(%a[%a%+]*)%s+(%d+)%s*(.*)$")
    if mod and idx then
      BatUI.setFKeyBinding(mod, idx, cmd)
      return
    end
    local idxOnly, cmdOnly = raw:match("^(%d+)%s*(.*)$")
    if idxOnly then
      BatUI.setFKeyBinding("none", idxOnly, cmdOnly)
    else
      cecho("\n<yellow>[BatUI] Usage: fkey [shift|ctrl|ctrl+shift] <1-12> <command | lua:... | clear>\n")
    end
  end)

BatUI.init()
