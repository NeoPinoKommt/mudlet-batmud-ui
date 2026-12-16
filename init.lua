BatUI = BatUI or {}

function BatUI.init()
  -- 1. Enable C++ in-band delimiter interception in Mudlet's TBuffer
  if setCustomEscapeDelimiters then
    setCustomEscapeDelimiters("\27<", "\27>", "\27|")
  else
    cecho("\n<red>[BatUI Error] This build of Mudlet lacks setCustomEscapeDelimiters().\n")
    return
  end

  -- 2. Build Geyser gauges, consoles, and 3x3 party grid
  BatUI.buildLayout()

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

  -- 4. Send Batclient magic handshake (\27bc 1\n\27<vbcp/1.0>) upon connecting
  if BatUI.connectHandlerId then
    killAnonymousEventHandler(BatUI.connectHandlerId)
  end
  BatUI.connectHandlerId = registerAnonymousEventHandler("sysConnectionEvent", function()
    tempTimer(0.5, function()
      send("\27bc 1\n\27<vbcp/1.0>", false)
    end)
  end)

  -- 5. In-game alias to adjust map & room description font size live (e.g., "mapfont 11")
  if BatUI.fontAliasId then
    killAlias(BatUI.fontAliasId)
  end
  BatUI.fontAliasId = tempAlias("^mapfont\\s+(\\d+)$", function()
    BatUI.setMapFontSize(matches[2])
    send("look", false)
  end)
end

BatUI.init()

if isConnected and isConnected() then
  tempTimer(0.5, function()
    send("\27bc 1\n\27<vbcp/1.0>", false)
  end)
end
