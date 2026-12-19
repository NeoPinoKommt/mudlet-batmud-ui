BatUI = BatUI or {}

BatUI.State = BatUI.State or {
  vitals = { hp = 0, hpmax = 1, sp = 0, spmax = 1, ep = 0, epmax = 1 },
  party = {},
  partyGrid = { {}, {}, {} },
  prots = {},
  location = {
    continent = nil,
    x = nil,
    y = nil,
    z = nil,
    indoors = false,
    area = nil,
    roomTitle = nil,
    roomKey = nil,
    roomIds = {},
    exits = {},
    lastRoomId = nil,
  },
  char = {
    name = nil,
    race = nil,
    level = 0,
    expPool = 0,
  },
  customRelays = {},
  pendingWebLinks = {},
}

local function formatNumber(n)
  local s = tostring(math.floor(tonumber(n) or 0))
  return s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end

function BatUI.refreshLocationBar()
  if not BatUI.GUI.locationBar then return end
  local loc = BatUI.State.location
  local posText
  if loc.indoors and loc.area then
    local areaLabel = loc.area:gsub("^%l", string.upper)
    local titleLabel = (loc.roomTitle and loc.roomTitle ~= "") and (" — " .. loc.roomTitle) or ""
    posText = string.format("<b>%s</b>%s", areaLabel, titleLabel)
  elseif loc.continent and loc.x and loc.y then
    local contLabel = loc.continent:gsub("^%l", string.upper)
    posText = string.format("<b>%s</b> • %d, %d", contLabel, loc.x, loc.y)
  else
    posText = "Location: Unknown"
  end

  local expText = string.format("<span style='color:#ebcb8b'>Exp: %s</span>", formatNumber(BatUI.State.char.expPool))
  local relays = BatUI.State.customRelays or {}
  local repVal = relays.guild_rep or relays.reputation or relays.rep
  if repVal and tostring(repVal) ~= "" then
    local repText = string.format("<span style='color:#88c0d0'>Rep: %s</span>", tostring(repVal))
    BatUI.GUI.locationBar:echo(string.format("%s &nbsp;|&nbsp; %s &nbsp;|&nbsp; %s", posText, expText, repText))
  else
    BatUI.GUI.locationBar:echo(string.format("%s &nbsp;|&nbsp; %s", posText, expText))
  end
end

-- Helper: Render a single party member card into the 3x3 grid
local function refreshPartySlot(x, y, member)
  BatUI.State.partyGrid = BatUI.State.partyGrid or { {}, {}, {} }
  BatUI.State.partyGrid[y] = BatUI.State.partyGrid[y] or {}
  BatUI.State.partyGrid[y][x] = member and member.name or nil

  local slot = BatUI.GUI.partySlots[y] and BatUI.GUI.partySlots[y][x]
  if not slot then return end

  if not member then
    slot:echo(string.format("<center><span style='color:#4c566a'>[%d,%d] Empty</span></center>", x, y))
    if BatUI.refreshPartyHighlights then BatUI.refreshPartyHighlights() end
    return
  end

  local badges = {}
  if member.stunned == 1 then table.insert(badges, "<span style='color:#ebcb8b'>STUN</span>") end
  if member.unconscious == 1 then table.insert(badges, "<span style='color:#d08770'>UNCON</span>") end
  if member.dead == 1 then table.insert(badges, "<span style='color:#bf616a'>DEAD</span>") end
  if member.linkdead == 1 then table.insert(badges, "<span style='color:#b48ead'>LD</span>") end
  if member.resting == 1 then table.insert(badges, "<span style='color:#a3be8c'>REST</span>") end

  local statusLine = (#badges > 0) and table.concat(badges, " ") or string.format("Lv.%d %s", member.level, member.race)
  slot:echo(string.format(
    "<b>%s</b><br>HP: %d/%d<br>SP: %d/%d<br>%s",
    member.name, member.hp, member.maxhp, member.sp, member.maxsp, statusLine
  ))
  if BatUI.refreshPartyHighlights then BatUI.refreshPartyHighlights() end
end

-- Direction mappings for Mudlet's 2D Mapper (codes 31 & 99 BAT_MAPPER)
local DIR_INFO = {
  north     = { num = 1,  dx = 0,  dy = 1,  rev = "south" },
  n         = { num = 1,  dx = 0,  dy = 1,  rev = "south" },
  northeast = { num = 2,  dx = 1,  dy = 1,  rev = "southwest" },
  ne        = { num = 2,  dx = 1,  dy = 1,  rev = "southwest" },
  northwest = { num = 3,  dx = -1, dy = 1,  rev = "southeast" },
  nw        = { num = 3,  dx = -1, dy = 1,  rev = "southeast" },
  east      = { num = 4,  dx = 1,  dy = 0,  rev = "west" },
  e         = { num = 4,  dx = 1,  dy = 0,  rev = "west" },
  west      = { num = 5,  dx = -1, dy = 0,  rev = "east" },
  w         = { num = 5,  dx = -1, dy = 0,  rev = "east" },
  southeast = { num = 6,  dx = 1,  dy = -1, rev = "northwest" },
  se        = { num = 6,  dx = 1,  dy = -1, rev = "northwest" },
  southwest = { num = 7,  dx = -1, dy = -1, rev = "northeast" },
  sw        = { num = 7,  dx = -1, dy = -1, rev = "northeast" },
  south     = { num = 8,  dx = 0,  dy = -1, rev = "north" },
  s         = { num = 8,  dx = 0,  dy = -1, rev = "north" },
  up        = { num = 9,  dx = 0,  dy = 0,  dz = 1,  rev = "down" },
  u         = { num = 9,  dx = 0,  dy = 0,  dz = 1,  rev = "down" },
  down      = { num = 10, dx = 0,  dy = 0,  dz = -1, rev = "up" },
  d         = { num = 10, dx = 0,  dy = 0,  dz = -1, rev = "up" },
  ["in"]    = { num = 11, dx = 0,  dy = 0,  rev = "out" },
  enter     = { num = 11, dx = 0,  dy = 0,  rev = "out" },
  out       = { num = 12, dx = 0,  dy = 0,  rev = "enter" },
}

local function getOrCreateAreaId(areaName)
  local areas = getAreaTable()
  if areas[areaName] then
    return areas[areaName]
  end
  return addAreaName(areaName)
end

local function getNextEntranceOrigin(areaId)
  local rooms = getAreaRooms(areaId) or {}
  if #rooms == 0 then
    return 0, 0, 0
  end
  local maxY = nil
  for _, id in ipairs(rooms) do
    local _, ry, rz = getRoomCoordinates(id)
    if (rz or 0) == 0 then
      if maxY == nil or (ry or 0) > maxY then
        maxY = ry or 0
      end
    end
  end
  return 0, (maxY and (maxY + 18) or 0), 0
end

local function updateIndoorMapper(areaName, roomHash, moveDir, roomTitle, exitsCsv)
  if not createRoomID or not addRoom then return end

  local loc = BatUI.State.location
  local uniqueKey = areaName .. ":" .. roomHash
  local prevRoomId = loc.lastRoomId
  local roomId = loc.roomIds[uniqueKey]

  -- Check if a previous Mudlet map session already saved this hash in userData
  if not roomId and searchRoomUserData then
    local matches = searchRoomUserData("bat_hash", uniqueKey)
    if matches and matches[1] then
      roomId = matches[1]
      loc.roomIds[uniqueKey] = roomId
    end
  end

  if roomId and not roomExists(roomId) then
    roomId = nil
    loc.roomIds[uniqueKey] = nil
  end

  local areaId = getOrCreateAreaId(areaName)
  local isNew = false
  if not roomId then
    roomId = createRoomID()
    addRoom(roomId)
    loc.roomIds[uniqueKey] = roomId
    isNew = true
  end

  setRoomArea(roomId, areaId)
  if roomTitle and roomTitle ~= "" then
    setRoomName(roomId, roomTitle)
  end
  if setRoomUserData then
    setRoomUserData(roomId, "bat_hash", uniqueKey)
  end

  -- Position newly discovered rooms relative to previous room, or offset new disconnected entrances
  local cleanMove = moveDir and moveDir:match("^%s*(.-)%s*$")
  if cleanMove == "" then cleanMove = nil end
  local dirSpec = cleanMove and DIR_INFO[cleanMove:lower()]

  if isNew then
    if prevRoomId and roomExists(prevRoomId) and dirSpec then
      local px, py, pz = getRoomCoordinates(prevRoomId)
      setRoomCoordinates(roomId, (px or 0) + dirSpec.dx, (py or 0) + dirSpec.dy, (pz or 0) + (dirSpec.dz or 0))
    elseif prevRoomId and roomExists(prevRoomId) and cleanMove then
      local px, py, pz = getRoomCoordinates(prevRoomId)
      local step = (cleanMove:lower() == "backward") and -4 or 4
      setRoomCoordinates(roomId, (px or 0) + step, (py or 0) + step, (pz or 0))
    else
      local ox, oy, oz = getNextEntranceOrigin(areaId)
      setRoomCoordinates(roomId, ox, oy, oz)
    end
  end

  local function parseCsvSet(csv)
  local set = {}
  if not csv or csv == "" then return set end
  for item in csv:gmatch("[^,]+") do
    local k = item:match("^%s*(.-)%s*$"):lower()
    if k ~= "" then set[k] = true end
  end
  return set
end

local function updateRoomSpecialExitLabel(fromId)
  if not fromId or not roomExists or not roomExists(fromId) or not getSpecialExitsSwap then return end
  local areaId = getRoomArea and getRoomArea(fromId)
  if not areaId or areaId <= 0 then return end

  local listed = getRoomUserData and parseCsvSet(getRoomUserData(fromId, "listed_exits")) or {}
  local specials = getSpecialExitsSwap(fromId) or {}
  local hiddenCmds = {}
  for cmd, toId in pairs(specials) do
    if type(cmd) == "string" and cmd ~= "" and type(toId) == "number" and roomExists(toId) then
      if not listed[cmd:lower()] then
        table.insert(hiddenCmds, cmd)
      end
    end
  end
  table.sort(hiddenCmds)

  if getRoomUserData and deleteMapLabel then
    local oldId = tonumber(getRoomUserData(fromId, "special_label_id"))
    if oldId and oldId > 0 then
      pcall(deleteMapLabel, areaId, oldId)
    end
  end

  if #hiddenCmds == 0 then
    if setRoomUserData then
      setRoomUserData(fromId, "hidden_special_exits", "")
      setRoomUserData(fromId, "special_label_id", "")
    end
    return
  end

  local labelText = table.concat(hiddenCmds, " / ")
  if setRoomUserData then
    setRoomUserData(fromId, "hidden_special_exits", labelText)
  end

  local rx, ry, rz = getRoomCoordinates(fromId)
  if not rx or not ry or not rz then return end

  local labelId = nil
  if createMapLabel then
    local ok, res = pcall(createMapLabel, areaId, labelText, rx, ry, rz, 136, 192, 208, 0, 0, 0, 0, 8, true, true)
    if ok then labelId = res end
  elseif addMapLabel then
    local ok, res = pcall(addMapLabel, areaId, labelText, rx, ry, rz, 136, 192, 208, 0, 0, 0, 0, 8, true, true)
    if ok then labelId = res end
  end

  if labelId and setRoomUserData then
    setRoomUserData(fromId, "special_label_id", tostring(labelId))
  end
end

-- Link exit from previous room -> current room (standard compass/vertical OR native special exit)
  if prevRoomId and prevRoomId ~= roomId and roomExists(prevRoomId) and cleanMove then
    if dirSpec then
      setExit(prevRoomId, roomId, dirSpec.num)
      local revSpec = dirSpec.rev and DIR_INFO[dirSpec.rev]
      if revSpec then
        local existingExits = getRoomExits(roomId) or {}
        if not existingExits[dirSpec.rev] then
          setExit(roomId, prevRoomId, revSpec.num)
        end
      end
    elseif addSpecialExit then
      addSpecialExit(prevRoomId, roomId, cleanMove)
      if addCustomLine then
        local tx, ty, tz = getRoomCoordinates(roomId)
        if tx and ty and tz then
          addCustomLine(prevRoomId, { { tx, ty, tz } }, cleanMove, "dot line", { 136, 192, 208 }, false)
        end
      end
      updateRoomSpecialExitLabel(prevRoomId)
    end
  end

  -- Merge exits from BAT_MAPPER parts[8] (e.g. "east,south,out") with any Code 31 exits to draw stubs
  if exitsCsv and exitsCsv ~= "" then
    for ex in exitsCsv:gmatch("[^,]+") do
      local trimmed = ex:match("^%s*(.-)%s*$"):lower()
      if trimmed ~= "" then
        loc.exits[trimmed] = true
      end
    end
  end

  if setRoomUserData then
    local listed = parseCsvSet(getRoomUserData(roomId, "listed_exits"))
    for exitCmd, _ in pairs(loc.exits) do
      listed[exitCmd:lower()] = true
    end
    local keys = {}
    for k, _ in pairs(listed) do table.insert(keys, k) end
    table.sort(keys)
    setRoomUserData(roomId, "listed_exits", table.concat(keys, ","))
  end

  if setExitStub then
    local linkedExits = getRoomExits(roomId) or {}
    for exitCmd, _ in pairs(loc.exits) do
      local eSpec = DIR_INFO[exitCmd]
      if eSpec and not linkedExits[exitCmd] then
        setExitStub(roomId, eSpec.num, true)
      end
    end
  end

  loc.lastRoomId = roomId
  centerview(roomId)
end

function BatUI.refreshAreaLines(areaId)
  if not areaId then
    if BatUI.State.location.area and getAreaTable()[BatUI.State.location.area] then
      areaId = getAreaTable()[BatUI.State.location.area]
    elseif getPlayerRoom and getRoomArea then
      local curRoom = getPlayerRoom()
      if curRoom and curRoom > 0 then
        areaId = getRoomArea(curRoom)
      end
    end
  end
  if not areaId or not getAreaRooms1 or not getSpecialExitsSwap or not addCustomLine then return end

  for _, fromId in ipairs(getAreaRooms1(areaId) or {}) do
    local specials = getSpecialExitsSwap(fromId) or {}
    for cmd, toId in pairs(specials) do
      if type(toId) == "number" and roomExists(toId) then
        local tx, ty, tz = getRoomCoordinates(toId)
        if tx and ty and tz then
          if removeCustomLine then
            removeCustomLine(fromId, cmd)
          end
          addCustomLine(fromId, { { tx, ty, tz } }, cmd, "dot line", { 136, 192, 208 }, false)
        end
      end
    end
    updateRoomSpecialExitLabel(fromId)
  end
  updateMap()
end

if BatUI.mapLineWatcherId then
  killTimer(BatUI.mapLineWatcherId)
end

BatUI.lastCoordSnapshot = BatUI.lastCoordSnapshot or {}

BatUI.mapLineWatcherId = tempTimer(0.1, function()
  local curRoom = getPlayerRoom and getPlayerRoom()
  if not curRoom or curRoom <= 0 then return end
  local areaId = getRoomArea(curRoom)
  if not areaId or areaId <= 0 then return end

  local changed = false
  for _, rid in ipairs(getAreaRooms1(areaId) or {}) do
    local specials = getSpecialExitsSwap(rid)
    if specials and next(specials) then
      -- Track both source and destination room coordinates
      local roomsToCheck = { rid }
      for _, toId in pairs(specials) do
        if type(toId) == "number" then table.insert(roomsToCheck, toId) end
      end
      for _, checkId in ipairs(roomsToCheck) do
        local x, y, z = getRoomCoordinates(checkId)
        local key = string.format("%s,%s,%s", tostring(x), tostring(y), tostring(z))
        if BatUI.lastCoordSnapshot[checkId] ~= key then
          BatUI.lastCoordSnapshot[checkId] = key
          changed = true
        end
      end
    end
  end

  if changed then
    BatUI.refreshAreaLines(areaId)
  end
end, true)

-- Dispatch table indexed by 2-digit BatMUD control code
local function emitHechoWithLinks(consoleObj, body)
  if not body or body == "" then return end
  local pending = BatUI.State.pendingWebLinks or {}
  BatUI.State.pendingWebLinks = {}

  local targets = {}
  for _, item in ipairs(pending) do
    if item.label and item.label ~= "" and item.url and item.url ~= "" then
      table.insert(targets, { label = item.label, url = item.url })
    end
  end
  local clean = body:gsub("#%x%x%x%x%x%x", ""):gsub("#[rRbBiIuUsS]", "")
  for url in clean:gmatch("https?://[^%s<>\"%)\039]+") do
    local exists = false
    for _, t in ipairs(targets) do
      if t.label == url then exists = true break end
    end
    if not exists then
      table.insert(targets, { label = url, url = url })
    end
  end

  local function writePlain(chunk)
    if chunk == "" then return end
    if consoleObj then
      consoleObj:hecho(chunk)
    else
      hecho(chunk)
    end
  end

  local function writeLink(label, url)
    local styled = "#88c0d0#u" .. label .. "#r"
    local cmd = string.format("openUrl(%q)", url)
    if consoleObj and consoleObj.hechoLink then
      consoleObj:hechoLink(styled, cmd, url, true)
    elseif hechoLink then
      hechoLink(styled, cmd, url, true)
    else
      writePlain(styled)
    end
  end

  if #targets == 0 then
    writePlain(body)
    return
  end

  local pos = 1
  local len = #body
  while pos <= len do
    local bestStart, bestEnd, bestTarget = nil, nil, nil
    for _, t in ipairs(targets) do
      local s, e = body:find(t.label, pos, true)
      if s and (not bestStart or s < bestStart) then
        bestStart, bestEnd, bestTarget = s, e, t
      end
    end
    if not bestStart then
      writePlain(body:sub(pos))
      break
    end
    if bestStart > pos then
      writePlain(body:sub(pos, bestStart - 1))
    end
    writeLink(bestTarget.label, bestTarget.url)
    pos = bestEnd + 1
  end
end

BatUI.Handlers = {
  -- 05 / 06: Connection status
  ["05"] = function()
    cecho("\n<green>[BatMUD] Batclient protocol handshake active.\n")
  end,
  ["06"] = function(_, body)
    cecho("\n<red>[BatMUD] Connection failed: " .. body .. "\n")
  end,

  -- 10: Channel & special stream routing (body already has C++ #RRGGBB tags for hecho)
  ["10"] = function(arg, body)
    if arg == "spec_map" or arg == "map" then
      BatUI.GUI.mapWin:clear()
      BatUI.GUI.mapWin:hecho(body)
      if BatUI.WorldMap then
        BatUI.WorldMap.pendingSpecMap = body
        if BatUI.specMapHarvestTimerId then
          killTimer(BatUI.specMapHarvestTimerId)
        end
        BatUI.specMapHarvestTimerId = tempTimer(0.02, function()
          BatUI.specMapHarvestTimerId = nil
          if BatUI.WorldMap.pendingSpecMap and BatUI.harvestSpecMap then
            local pending = BatUI.WorldMap.pendingSpecMap
            BatUI.WorldMap.pendingSpecMap = nil
            BatUI.harvestSpecMap(pending)
            if BatUI.WorldMap.visible and BatUI.scheduleWorldMapRefresh then
              BatUI.scheduleWorldMapRefresh()
            end
          end
        end)
      end
    elseif arg == "spec_prompt" then
      return
    elseif arg == "spec_battle" or arg == "spec_skill" or arg == "spec_spell" then
      BatUI.GUI.battleWin:hecho(body)
    elseif arg:match("^chan_") then
      emitHechoWithLinks(BatUI.GUI.chatWin, body)
    else
      emitHechoWithLinks(nil, body)
    end
  end,

  -- 11: Clear active window
  ["11"] = function(arg)
    if arg == "map" or arg == "spec_map" then
      BatUI.GUI.mapWin:clear()
    end
  end,

  -- 30: External web hyperlink (<url>|<label>)
  ["30"] = function(arg, body)
    local url = (arg and arg ~= "") and arg or body
    local label = (body and body ~= "") and body or url
    if url and url:match("^https?://") and label and label ~= "" then
      BatUI.State.pendingWebLinks = BatUI.State.pendingWebLinks or {}
      table.insert(BatUI.State.pendingWebLinks, { url = url, label = label })
    end
  end,

  -- 31: Obvious room exits (accumulates exits for the current room)
  ["31"] = function(arg, body)
    local cmd = (arg and arg ~= "") and arg or body
    if cmd and cmd ~= "" then
      BatUI.State.location.exits[cmd:lower()] = true
    end
  end,

  -- 40 / 41 / 42: Spell & skill round progress bar
  ["40"] = function()
    BatUI.GUI.castBar:setValue(0, 100, "Idle")
  end,
  ["41"] = function(_, body)
    local spell, rounds = body:match("^(%S+)%s+(%d+)$")
    if spell then
      local r = tonumber(rounds) or 0
      BatUI.GUI.castBar:setValue(math.min(r * 20, 100), 100, string.format("Cast: %s (%dr)", spell, r))
    end
  end,
  ["42"] = function(_, body)
    local skill, rounds = body:match("^(%S+)%s+(%d+)$")
    if skill then
      local r = tonumber(rounds) or 0
      BatUI.GUI.castBar:setValue(math.min(r * 20, 100), 100, string.format("Skill: %s (%dr)", skill, r))
    end
  end,

  -- 50 / 51: Full & partial player vitals
  ["50"] = function(_, body)
    local hp, hpmax, sp, spmax, ep, epmax = body:match("^(%-?%d+)%s+(%d+)%s+(%-?%d+)%s+(%d+)%s+(%-?%d+)%s+(%d+)$")
    if not hp then return end
    local v = BatUI.State.vitals
    v.hp, v.hpmax = tonumber(hp), tonumber(hpmax)
    v.sp, v.spmax = tonumber(sp), tonumber(spmax)
    v.ep, v.epmax = tonumber(ep), tonumber(epmax)
    BatUI.GUI.hpBar:setValue(math.max(0, v.hp), math.max(1, v.hpmax), string.format("HP: %d/%d", v.hp, v.hpmax))
    BatUI.GUI.spBar:setValue(math.max(0, v.sp), math.max(1, v.spmax), string.format("SP: %d/%d", v.sp, v.spmax))
    BatUI.GUI.epBar:setValue(math.max(0, v.ep), math.max(1, v.epmax), string.format("EP: %d/%d", v.ep, v.epmax))
  end,
  ["51"] = function(_, body)
    local hp, sp, ep = body:match("^(%-?%d+)%s+(%-?%d+)%s+(%-?%d+)$")
    if not hp then return end
    local v = BatUI.State.vitals
    v.hp, v.sp, v.ep = tonumber(hp), tonumber(sp), tonumber(ep)
    BatUI.GUI.hpBar:setValue(math.max(0, v.hp), math.max(1, v.hpmax), string.format("HP: %d/%d", v.hp, v.hpmax))
    BatUI.GUI.spBar:setValue(math.max(0, v.sp), math.max(1, v.spmax), string.format("SP: %d/%d", v.sp, v.spmax))
    BatUI.GUI.epBar:setValue(math.max(0, v.ep), math.max(1, v.epmax), string.format("EP: %d/%d", v.ep, v.epmax))
  end,

  -- 52: Character summary & unspent exp pool (<name> <dead> <race> <level> <gender> <exp>)
  ["52"] = function(_, body)
    local name, _, race, level, _, expPool = body:match("^(%S+)%s+(%d+)%s+(%S+)%s+(%d+)%s+(%d+)%s+(%d+)")
    if name then
      BatUI.State.char.name = name
      BatUI.State.char.race = race
      BatUI.State.char.level = tonumber(level) or 0
      BatUI.State.char.expPool = tonumber(expPool) or 0
      BatUI.refreshLocationBar()
    end
  end,

  -- 53: Live unspent/free experience pool (<exp>)
  ["53"] = function(_, body)
    local expPool = tonumber(body:match("^%s*(%d+)%s*$"))
    if expPool then
      BatUI.State.char.expPool = expPool
      BatUI.refreshLocationBar()
    end
  end,

  -- 54: Player status flags (unconscious stunned dead)
  ["54"] = function(_, body)
    local uncon, stun, dead = body:match("^(%d+)%s+(%d+)%s+(%d+)$")
    if dead == "1" then
      BatUI.GUI.statusBanner:setStyleSheet("background-color: #7f1d1d; color: white; font-weight: bold; padding-left: 6px;")
      BatUI.GUI.statusBanner:echo("STATUS: DEAD")
    elseif uncon == "1" then
      BatUI.GUI.statusBanner:setStyleSheet("background-color: #9a3412; color: white; font-weight: bold; padding-left: 6px;")
      BatUI.GUI.statusBanner:echo("STATUS: UNCONSCIOUS")
    elseif stun == "1" then
      BatUI.GUI.statusBanner:setStyleSheet("background-color: #854d0e; color: #fef08a; font-weight: bold; padding-left: 6px;")
      BatUI.GUI.statusBanner:echo("STATUS: STUNNED!")
    else
      BatUI.GUI.statusBanner:setStyleSheet("background-color: #1e1e1e; color: #88ff88; font-weight: bold; padding-left: 6px;")
      BatUI.GUI.statusBanner:echo("Status: OK")
    end
  end,

  -- 60: Overworld position & coordinates (<name> <race> <active> <continent> <X> <Y> <Z>)
  ["60"] = function(_, body)
    local _, _, _, continent, x, y, z = body:match("^(%S+)%s+(%S+)%s+(%d+)%s+(%S+)%s+(-?%d+)%s+(-?%d+)%s+(-?%d+)")
    if continent then
      local loc = BatUI.State.location
      loc.indoors = false
      loc.continent = continent
      loc.x = tonumber(x)
      loc.y = tonumber(y)
      loc.z = tonumber(z)
      loc.exits = {}
      if BatUI.recordTravelCoord then
        BatUI.recordTravelCoord(continent, loc.x, loc.y)
      end
      if BatUI.WorldMap then
        BatUI.WorldMap.dirty[continent:lower()] = true
      end
      if BatUI.WorldMap and BatUI.WorldMap.pendingSpecMap and BatUI.harvestSpecMap then
        local pending = BatUI.WorldMap.pendingSpecMap
        BatUI.WorldMap.pendingSpecMap = nil
        BatUI.harvestSpecMap(pending)
      end
      BatUI.refreshLocationBar()
      if BatUI.WorldMap and BatUI.WorldMap.visible and BatUI.scheduleWorldMapRefresh then
        BatUI.scheduleWorldMapRefresh()
      end
    end
  end,

  -- 61 / 62 / 63: Party formation & member updates
  ["61"] = function(_, body)
    local player, x, y = body:match("^(%S+)%s+(%d+)%s+(%d+)$")
    x, y = tonumber(x), tonumber(y)
    if player == "0" and x and y then
      refreshPartySlot(x, y, nil)
    end
  end,

  ["62"] = function(_, body)
    -- Tokenize whitespace-delimited fields from code 62
    local f = {}
    for tok in body:gmatch("%S+") do table.insert(f, tok) end
    if #f < 26 then return end

    local member = {
      name = f[1], race = f[2], gender = tonumber(f[3]), level = tonumber(f[4]),
      hp = tonumber(f[5]), maxhp = tonumber(f[6]),
      sp = tonumber(f[7]), maxsp = tonumber(f[8]),
      ep = tonumber(f[9]), maxep = tonumber(f[10]),
      partyName = f[11],
      x = tonumber(f[12]), y = tonumber(f[13]),
      creator = tonumber(f[14]), formation = tonumber(f[15]), member = tonumber(f[16]),
      entry = tonumber(f[17]), following = tonumber(f[18]), leader = tonumber(f[19]),
      linkdead = tonumber(f[20]), resting = tonumber(f[21]), idle = tonumber(f[22]),
      invisible = tonumber(f[23]), dead = tonumber(f[24]), stunned = tonumber(f[25]),
      unconscious = tonumber(f[26]),
    }

    -- Clear member's previous slot if they moved formation positions
    local prev = BatUI.State.party[member.name]
    if prev and (prev.x ~= member.x or prev.y ~= member.y) and prev.x <= 3 and prev.y <= 3 then
      refreshPartySlot(prev.x, prev.y, nil)
    end

    BatUI.State.party[member.name] = member
    if member.x >= 1 and member.x <= 3 and member.y >= 1 and member.y <= 3 then
      refreshPartySlot(member.x, member.y, member)
    end

    -- Populate party summary footer underneath the 3x3 grid (fields 27-29)
    local partyExp = tonumber(f[27]) or 0
    local totalExp = tonumber(f[28]) or 0
    local secs = tonumber(f[29]) or 0
    local expPerHour = (secs > 0) and math.floor((partyExp / secs) * 3600) or 0
    local hrs = math.floor(secs / 3600)
    local mins = math.floor((secs % 3600) / 60)
    local remSecs = secs % 60
    local cleanPartyName = (member.partyName or ""):gsub("_", " ")

    if BatUI.GUI.partyFooter then
      BatUI.GUI.partyFooter:echo(string.format(
        "<b>Party:</b> %s | <b>Time:</b> %02d:%02d:%02d<br><b>Exp:</b> %d (%d/h) | <b>Total:</b> %d",
        cleanPartyName, hrs, mins, remSecs, partyExp, expPerHour, totalExp
      ))
    end
  end,

  ["63"] = function(_, body)
    local name = body:match("^(%S+)")
    local prev = name and BatUI.State.party[name]
    if prev and prev.x <= 3 and prev.y <= 3 then
      refreshPartySlot(prev.x, prev.y, nil)
    end
    if name then BatUI.State.party[name] = nil end

    -- Reset footer when the party becomes empty
    if not next(BatUI.State.party) and BatUI.GUI.partyFooter then
      BatUI.GUI.partyFooter:echo("No active party")
    end
  end,


  -- 64: Active prot / buff timers (e.g., "greater_darkness 1800", "0" = ended, "-1" = non-timed)
  ["64"] = function(_, body)
    local effect, secs = body:match("^(%S+)%s+(%-?%d+)$")
    if not effect then return end
    secs = tonumber(secs)

    if secs == 0 then
      BatUI.State.prots[effect] = nil
      cecho(string.format("\n<red>[PROT DOWN] <white>%s\n", effect:gsub("_", " ")))
    else
      BatUI.State.prots[effect] = secs
    end
    if BatUI.refreshProts then
      BatUI.refreshProts()
    end
  end,

  -- 70: Combat target health gauge & automatic @target / @lasttarget tracking
  ["70"] = function(_, body)
    local targetName, pct = body:match("^(%S+)%s+(%d+)$")
    pct = tonumber(pct) or 0
    if not targetName or (targetName == "0" and pct == 0) then
      BatUI.target = nil
      target = nil
      BatUI.GUI.targetBar:setValue(0, 100, "No Target")
    else
      local cleanTarget = targetName:gsub("_", " ")
      BatUI.target = cleanTarget
      BatUI.lastTarget = cleanTarget
      target = cleanTarget
      lasttarget = cleanTarget
      BatUI.GUI.targetBar:setValue(pct, 100, string.format("Target: %s (%d%%)", cleanTarget, pct))
    end
  end,

  -- 99: Custom relays (BAT_MAPPER room updates + generic key/value relays like guild reputation)
  ["99"] = function(_, body)
    if not body:match("^BAT_MAPPER;;") then
      local _, key, val = body:match("^(%d+)%s+(%S+)%s+(.+)$")
      if key and val then
        BatUI.State.customRelays = BatUI.State.customRelays or {}
        BatUI.State.customRelays[key:lower()] = val
        BatUI.refreshLocationBar()
      end
      return
    end
    local parts = {}
    local start = 1
    while true do
      local sep = body:find(";;", start, true)
      if not sep then
        table.insert(parts, body:sub(start))
        break
      end
      table.insert(parts, body:sub(start, sep - 1))
      start = sep + 2
    end

    local areaName = parts[2]
    local loc = BatUI.State.location
    if not areaName or areaName == "REALM_MAP" then
      loc.indoors = false
      loc.area = nil
      loc.roomTitle = nil
      loc.lastRoomId = nil
      loc.exits = {}
      BatUI.refreshLocationBar()
      return
    end

    -- Auto-record entrance POI at our exact last overworld (X, Y) tile when stepping inside
    local poiX = loc.lastOverworldX or loc.x
    local poiY = loc.lastOverworldY or loc.y
    if not loc.indoors and loc.continent and poiX and poiY and areaName ~= "ROOM_UNKNOWN" then
      if BatUI.addWorldPoi then
        BatUI.addWorldPoi(loc.continent, poiX, poiY, areaName, false)
      end
    end

    local roomHash = parts[3]
    local moveDir = parts[4]
    local roomTitle = parts[6] or ""
    local exitsCsv = parts[8] or ""

    loc.indoors = true
    loc.area = areaName
    loc.roomTitle = roomTitle
    BatUI.refreshLocationBar()

    if roomHash and roomHash ~= "" then
      updateIndoorMapper(areaName, roomHash, moveDir, roomTitle, exitsCsv)
    end
    loc.exits = {}
  end,
}

-- Helper: Redraws all active effects from code 64 with live MM:SS countdowns
function BatUI.refreshProts()
  if not BatUI.GUI.protWin then return end

  local items = {}
  for effect, secs in pairs(BatUI.State.prots) do
    local label = effect:gsub("_", " ")
    if secs == -1 then
      -- Variable/charge-based effect (no fixed timer)
      table.insert(items, string.format("<span style='background:#2e3440; color:#88c0d0; padding:1px 4px;'><b>%s</b> [∞]</span>", label))
    else
      local mins = math.floor(secs / 60)
      local rem = secs % 60
      local color = (secs <= 30) and "#bf616a" or "#a3be8c"
      table.insert(items, string.format("<span style='background:#2e3440; color:%s; padding:1px 4px;'><b>%s</b> %02d:%02d</span>", color, label, mins, rem))
    end
  end

  if #items == 0 then
    BatUI.GUI.protWin:echo("<span style='color:#616e88'>Active Effects: None</span>")
  else
    BatUI.GUI.protWin:echo(table.concat(items, " &nbsp; "))
  end
end

-- 1-second local countdown timer so buff timers tick smoothly between server updates
if BatUI.protTickerId then
  killTimer(BatUI.protTickerId)
end
BatUI.protTickerId = tempTimer(1, function()
  local changed = false
  for effect, secs in pairs(BatUI.State.prots) do
    if secs > 0 then
      BatUI.State.prots[effect] = secs - 1
      changed = true
    end
  end
  if changed then
    BatUI.refreshProts()
  end
end, true)
