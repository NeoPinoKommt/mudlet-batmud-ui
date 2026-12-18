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
      reset2 = "29"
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

  -- 3. Register single fast event handler for sysCustomEscapeEvent
  if BatUI.eventHandlerId then
    killAnonymousEventHandler(BatUI.eventHandlerId)
  end

  BatUI.eventHandlerId = registerAnonymousEventHandler("sysCustomEscapeEvent", function(_, code, arg, body)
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

  -- 5. Clean up C++ delimiter hooks if the package is uninstalled
  if BatUI.uninstallHandlerId then
    killAnonymousEventHandler(BatUI.uninstallHandlerId)
  end
  BatUI.uninstallHandlerId = registerAnonymousEventHandler("sysUninstallPackage", function(_, pkgName)
    if pkgName == "BatMUD_UI" and clearCustomEscapeDelimiters then
      clearCustomEscapeDelimiters()
    end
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

  -- 12. Toggleable Overworld Continent Map Viewer & Fog-of-War Controls
  if BatUI.worldmapAliasId then
    killAlias(BatUI.worldmapAliasId)
  end
  BatUI.worldmapAliasId = tempAlias("^worldmap(.*)$", function()
    local rest = matches[2] or ""
    if rest ~= "" and not rest:match("^%s") then
      send("worldmap" .. rest, false)
      return
    end
    local arg = (rest:match("^%s*(.-)%s*$") or ""):lower()
    if arg == "" then
      BatUI.toggleWorldMap()
    elseif arg == "save" then
      BatUI.saveWorldMap()
      cecho("\n<green>[BatUI] Saved explored overworld tiles to BatMUD_UI_data/world_tiles.lua.\n")
    elseif arg:match("^zoom%s+%d+$") then
      local z = tonumber(arg:match("^zoom%s+(%d+)$"))
      local minZ, maxZ = BatUI.worldmapMinZoom or 1, BatUI.worldmapMaxZoom or 8
      BatUI.WorldMap.zoom = math.max(minZ, math.min(maxZ, z))
      cecho(string.format("\n<cyan>[BatUI] Overworld map zoom set to %dx (bounds: %dx–%dx).\n", BatUI.WorldMap.zoom, minZ, maxZ))
      BatUI.refreshWorldMap(true)
    elseif arg == "mode auto" or arg == "mode fog" or arg == "mode png" then
      BatUI.WorldMap.mode = arg:match("^mode%s+(%S+)$")
      cecho(string.format("\n<cyan>[BatUI] Overworld map mode set to: <white>%s\n", BatUI.WorldMap.mode))
      BatUI.refreshWorldMap(true)
    elseif arg == "harvest on" or arg == "harvest off" then
      BatUI.WorldMap.harvest = (arg == "harvest on")
      cecho(string.format("\n<cyan>[BatUI] Background terrain harvesting: <white>%s\n", BatUI.WorldMap.harvest and "ON" or "OFF"))
      BatUI.refreshWorldMap(false)
    else
      cecho("\n<yellow>[BatUI] Usage: worldmap | worldmap zoom <1-8> | worldmap mode <auto|fog|png> | worldmap harvest <on|off> | worldmap save\n")
    end
  end)

BatUI.init()
