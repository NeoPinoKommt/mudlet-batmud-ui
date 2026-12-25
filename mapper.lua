BatUI = BatUI or {}

local DIR_TO_NUM = {
  north = 1, n = 1, northeast = 2, ne = 2, northwest = 3, nw = 3,
  east = 4, e = 4, west = 5, w = 5, southeast = 6, se = 6,
  southwest = 7, sw = 7, south = 8, s = 8, up = 9, u = 9,
  down = 10, d = 10, ["in"] = 11, out = 12,
}

local function getOrCreateAreaByName(areaName)
  local areas = getAreaTable() or {}
  if areas[areaName] then return areas[areaName] end
  local newId = addAreaName(areaName)
  if newId and newId > 0 then return newId end
  return (getAreaTable() or {})[areaName]
end

local function makeRoomKey(roomId, areaName)
  local batHash = getRoomUserData and getRoomUserData(roomId, "bat_hash") or ""
  if batHash and batHash ~= "" then return "hash:" .. batHash, batHash end
  local x, y, z = getRoomCoordinates(roomId)
  return string.format("coord:%s:%d,%d,%d:%s", areaName, x or 0, y or 0, z or 0, getRoomName(roomId) or ""), nil
end

function BatUI.exportMapper(customPath)
  if not getAreaTable or not getAreaRooms then
    cecho("\n<red>[BatUI] Mudlet 2D Mapper API is unavailable.\n")
    return
  end
  local dataDir = getMudletHomeDir() .. "/BatMUD_UI_data"
  if not io.exists(dataDir) and lfs and lfs.mkdir then lfs.mkdir(dataDir) end
  local outPath = (customPath and customPath ~= "") and customPath or (dataDir .. "/mapper_export.lua")
  if not outPath:match("^/") and not outPath:match("^[A-Za-z]:[/\\]") then
    outPath = dataDir .. "/" .. outPath
  end

  local areas = getAreaTable() or {}
  local idToKey, areaList, totalRooms = {}, {}, 0
  for areaName, areaId in pairs(areas) do
    for _, roomId in pairs(getAreaRooms(areaId) or {}) do
      if roomExists(roomId) then idToKey[roomId] = makeRoomKey(roomId, areaName) end
    end
  end

  for areaName, areaId in pairs(areas) do
    local exportedRooms = {}
    for _, roomId in pairs(getAreaRooms(areaId) or {}) do
      if roomExists(roomId) then
        local key, batHash = makeRoomKey(roomId, areaName)
        local x, y, z = getRoomCoordinates(roomId)
        local exitsOut = {}
        for dirName, destId in pairs(getRoomExits(roomId) or {}) do
          if idToKey[tonumber(destId) or destId] then exitsOut[dirName] = idToKey[tonumber(destId) or destId] end
        end
        local specExitsOut = {}
        if getSpecialExitsSwap then
          for cmd, destId in pairs(getSpecialExitsSwap(roomId) or {}) do
            local dId = tonumber(destId) or destId
            if idToKey[dId] and type(cmd) == "string" and cmd ~= "" then
              table.insert(specExitsOut, { cmd = cmd, destKey = idToKey[dId], locked = false })
            end
          end
        end
        table.insert(exportedRooms, {
          key = key, batHash = batHash, name = getRoomName(roomId) or "",
          x = x or 0, y = y or 0, z = z or 0,
          env = getRoomEnv and getRoomEnv(roomId) or 1,
          symbol = getRoomChar and getRoomChar(roomId) or "",
          weight = getRoomWeight and getRoomWeight(roomId) or 1,
          userData = getAllRoomUserData and getAllRoomUserData(roomId) or (batHash and { bat_hash = batHash } or {}),
          exits = exitsOut, specialExits = specExitsOut,
        })
        totalRooms = totalRooms + 1
      end
    end
    if #exportedRooms > 0 then table.insert(areaList, { name = areaName, rooms = exportedRooms }) end
  end

  table.save(outPath, { version = 1, exportedAt = os.date("!%Y-%m-%dT%H:%M:%SZ"), areas = areaList })
  cecho(string.format("\n<green>[BatUI] Exported %d 2D mapper rooms across %d areas -> %s\n", totalRooms, #areaList, outPath))
end

function BatUI.mergeMapper(customPath)
  if not createRoomID or not addRoom or not getAreaTable then
    cecho("\n<red>[BatUI] Mudlet 2D Mapper API is unavailable.\n")
    return
  end
  local dataDir = getMudletHomeDir() .. "/BatMUD_UI_data"
  local srcPath = (customPath and customPath ~= "") and customPath or (dataDir .. "/mapper_export.lua")
  if not srcPath:match("^/") and not srcPath:match("^[A-Za-z]:[/\\]") then srcPath = dataDir .. "/" .. srcPath end
  srcPath = srcPath:gsub("[/\\]+$", "")
  if lfs and lfs.attributes and lfs.attributes(srcPath, "mode") == "directory" then srcPath = srcPath .. "/mapper_export.lua" end
  if not io.exists(srcPath) then
    cecho("\n<red>[BatUI] Mapper export file not found: " .. srcPath .. "\n")
    return
  end

  local imported = {}
  table.load(srcPath, imported)
  if type(imported.areas) ~= "table" then
    cecho("\n<red>[BatUI] Invalid mapper export format in: " .. srcPath .. "\n")
    return
  end

  local keyToLocalId = {}
  for areaName, areaId in pairs(getAreaTable() or {}) do
    for _, roomId in pairs(getAreaRooms(areaId) or {}) do
      if roomExists(roomId) then
        local key, batHash = makeRoomKey(roomId, areaName)
        keyToLocalId[key] = roomId
        if batHash and BatUI.State and BatUI.State.location then BatUI.State.location.roomIds[batHash] = roomId end
      end
    end
  end

  local addedRooms, skippedRooms, addedExits = 0, 0, 0
  for _, areaEntry in ipairs(imported.areas) do
    local areaId = getOrCreateAreaByName(areaEntry.name)
    if areaId then
      for _, r in ipairs(areaEntry.rooms or {}) do
        local localId = keyToLocalId[r.key]
        if localId and roomExists(localId) then
          skippedRooms = skippedRooms + 1
          if setRoomUserData and type(r.userData) == "table" then
            for k, v in pairs(r.userData) do
              if tostring(k) ~= "special_label_id" then setRoomUserData(localId, tostring(k), tostring(v)) end
            end
          end
          if r.batHash and BatUI.State and BatUI.State.location then BatUI.State.location.roomIds[r.batHash] = localId end
        else
          local newId = createRoomID()
          addRoom(newId)
          setRoomArea(newId, areaId)
          if r.name and r.name ~= "" then setRoomName(newId, r.name) end
          setRoomCoordinates(newId, r.x or 0, r.y or 0, r.z or 0)
          if setRoomEnv and r.env then setRoomEnv(newId, r.env) end
          if setRoomChar and r.symbol and r.symbol ~= "" then setRoomChar(newId, r.symbol) end
          if setRoomWeight and r.weight then setRoomWeight(newId, r.weight) end
          if setRoomUserData and type(r.userData) == "table" then
            for k, v in pairs(r.userData) do
              if tostring(k) ~= "special_label_id" then setRoomUserData(newId, tostring(k), tostring(v)) end
            end
          end
          if setRoomUserData and r.batHash and r.batHash ~= "" then setRoomUserData(newId, "bat_hash", r.batHash) end
          keyToLocalId[r.key] = newId
          if r.batHash and BatUI.State and BatUI.State.location then BatUI.State.location.roomIds[r.batHash] = newId end
          addedRooms = addedRooms + 1
        end
      end
    end
  end

  for _, areaEntry in ipairs(imported.areas) do
    for _, r in ipairs(areaEntry.rooms or {}) do
      local srcId = keyToLocalId[r.key]
      if srcId and roomExists(srcId) then
        local curExits = getRoomExits(srcId) or {}
        for dirName, destKey in pairs(r.exits or {}) do
          local destId, dirNum = keyToLocalId[destKey], DIR_TO_NUM[dirName:lower()]
          if destId and roomExists(destId) and dirNum and not curExits[dirName] then
            setExit(srcId, destId, dirNum)
            addedExits = addedExits + 1
          end
        end
        local curSpec = getSpecialExitsSwap and getSpecialExitsSwap(srcId) or {}
        for _, sp in ipairs(r.specialExits or {}) do
          local destId = keyToLocalId[sp.destKey]
          if destId and roomExists(destId) and sp.cmd and sp.cmd ~= "" then
            if curSpec[sp.cmd] ~= destId and addSpecialExit then
              addSpecialExit(srcId, destId, sp.cmd)
              addedExits = addedExits + 1
            end
            if addCustomLine then
              local tx, ty, tz = getRoomCoordinates(destId)
              if tx and ty and tz then
                if removeCustomLine then removeCustomLine(srcId, sp.cmd) end
                addCustomLine(srcId, { { tx, ty, tz } }, sp.cmd, "dot line", { 136, 192, 208 }, false)
              end
            end
          end
        end
        if BatUI.refreshAreaLines then
          BatUI.refreshAreaLines(getRoomArea(srcId))
        end
      end
    end
  end

  if saveMap then saveMap() end
  if updateMap then updateMap() end
  cecho(string.format("\n<green>[BatUI] 2D Mapper merge complete: +%d new rooms, +%d exits linked (%d existing rooms kept intact) from %s\n", addedRooms, addedExits, skippedRooms, srcPath))
end
