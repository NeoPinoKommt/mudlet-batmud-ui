BatUI = BatUI or {}
BatUI.State = BatUI.State or {
  vitals = { hp = 0, hpmax = 1, sp = 0, spmax = 1, ep = 0, epmax = 1 },
  party = {},
  partyGrid = { {}, {}, {} },
  prots = {},
}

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

-- Dispatch table indexed by 2-digit BatMUD control code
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
    elseif arg == "spec_prompt" then
      return
    elseif arg == "spec_battle" or arg == "spec_skill" or arg == "spec_spell" then
      BatUI.GUI.battleWin:hecho(body)
    elseif arg:match("^chan_") then
      BatUI.GUI.chatWin:hecho(body)
    else
      hecho(body)
    end
  end,


  -- 11: Clear active window
  ["11"] = function(arg)
    if arg == "map" or arg == "spec_map" then
      BatUI.GUI.mapWin:clear()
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
