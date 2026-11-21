-- hoientry.lua, after probes/hoi.lua: what chosen countries' stockpiles hold as a new game is entered and over its
-- first frames. One line a hit, at the head of CInGameIdler::Update (rva 0x2559D0), after its pump of the command
-- queue (0x255AF4) and after its AI pass (0x25627D): the tick, in_game, paused, and each country's pool at its acting
-- capital - supplies, fuel, money, crude oil, metal, energy, rare materials, thousandths.
-- hoiEntryArm('path', {'JAP','USA'}, frames) before Play is pressed; it disarms itself after that many Update heads.
local b = hoiB
local UPDATE, AFTER_PUMP, AFTER_AI = b + 0x2559D0, b + 0x255AF4, b + 0x25627D

local function countryByTag(tag)
  local db = readInteger(b + 0x16855A4)
  local vec = readInteger(db + 0x16C)
  for id = 1, 300 do
    local c = readInteger(vec + id * 4)
    if c and c ~= 0 and readString(c + 0xCA4, 3) == tag then return c end
  end
end

local function pools()
  local st = hoiState()
  local out = {}
  for _, tag in ipairs(hoiEntryTags) do
    local c = hoiEntryCountries[tag]
    if not c then c = countryByTag(tag); hoiEntryCountries[tag] = c end
    if c then
      local prov = readInteger(readInteger(st + 0xB8C) + readInteger(c + 0xE24) * 4)
      local t = {}
      for i = 0, 6 do t[#t + 1] = tostring(readInteger(prov + 0x15C + 8 + i * 4)) end
      out[#out + 1] = tag .. ' ' .. table.concat(t, ' ')
    end
  end
  return table.concat(out, ' | ')
end

local function line(where)
  local ok, text = pcall(function()
    local st = hoiState()
    local idler = readInteger(st + 0xBE8)
    return string.format('%s tick %s in_game %s paused %s : %s', where, tostring(readInteger(st + 0xBDC)),
      tostring(readBytes(st + 0xDA4, 1)), tostring(idler and idler ~= 0 and readBytes(idler + 0x12D8, 1)), pools())
  end)
  hoiEntryFile:write((ok and text or (where .. ' error ' .. tostring(text))) .. '\n')
  hoiEntryFile:flush()
end

function hoiEntryDisarm()
  if hoiEntryArmed then
    debug_removeBreakpoint(UPDATE); debug_removeBreakpoint(AFTER_PUMP); debug_removeBreakpoint(AFTER_AI)
    hoiEntryArmed = false
  end
  if hoiEntryFile then hoiEntryFile:close(); hoiEntryFile = nil end
end

function hoiEntryArm(path, tags, frames)
  hoiEntryDisarm()
  hoiEntryFile = io.open(path, 'w')
  hoiEntryTags, hoiEntryCountries, hoiEntryFrames, hoiEntryLeft = tags, {}, 0, frames or 12
  hoiEntryArmed = true
  debug_setBreakpoint(UPDATE, 1, bptExecute, bpmDebugRegister, function()
    hoiEntryFrames = hoiEntryFrames + 1
    line('frame ' .. hoiEntryFrames .. ' head')
    if hoiEntryFrames >= hoiEntryLeft then hoiEntryDisarm() end
    debug_continueFromBreakpoint(co_run)
    return 1
  end)
  debug_setBreakpoint(AFTER_PUMP, 1, bptExecute, bpmDebugRegister, function()
    line('frame ' .. hoiEntryFrames .. ' after the pump')
    debug_continueFromBreakpoint(co_run)
    return 1
  end)
  debug_setBreakpoint(AFTER_AI, 1, bptExecute, bpmDebugRegister, function()
    line('frame ' .. hoiEntryFrames .. ' after the AI pass')
    debug_continueFromBreakpoint(co_run)
    return 1
  end)
  return 'armed'
end
