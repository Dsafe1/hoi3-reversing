-- The garrison fill watched: dofile() after hoi.lua, then hoiGarrisonFill(file). Two int3s:
--   CAIUnit_FillGarrisons (0x4CACB0) entered: `<tick> fill agent <agent> garrisons <count> targets <list size>`;
--   its played-country branch (0x4CAEDB) taking a division with no agent up its chain as a candidate:
--   `<tick> candidate <tag> <unit name> at <province>`.
-- Read for whether the original's delegated AI really reaches the player's own divisions (OpenHOI3's fix
-- delegated_own_units, 2026-12-02; FINDINGS-moving.md, C.2b). Every rva is valid only for this build.
local ENTRY = hoiB + 0x4CACB0
local PUSH = hoiB + 0x4CAEDB

local function cstr(a)
  local cap, len = readInteger(a + 0x14), readInteger(a + 0x10)
  if not len or len <= 0 or len > 200 then return '?' end
  local s = (cap and cap >= 16) and readString(readInteger(a), len) or readString(a, len)
  return (s or '?'):gsub('[\128-\255]', '?')
end

function hoiGarrisonFill(path)
  gfOut = io.open(path, 'a')
  debug_setBreakpoint(ENTRY, 1, bptExecute, bpmInt3, function()
    debug_getContext()
    pcall(function()
      local list = readInteger(ESP + 0xC)
      gfOut:write(string.format('%d fill agent %X garrisons %d targets %s\n', hoiTick(), readInteger(ESP + 4),
        readInteger(ESP + 0x10), tostring(list and readInteger(list + 0xC))))
      gfOut:flush()
    end)
    debug_continueFromBreakpoint(co_run)
    return 1
  end)
  debug_setBreakpoint(PUSH, 1, bptExecute, bpmInt3, function()
    debug_getContext()
    pcall(function()
      local u = EBX
      gfOut:write(string.format('%d candidate %s %s at %d\n', hoiTick(), readString(u + 0x124, 3), cstr(u + 0x16C),
        readInteger(readInteger(u + 0x130) + 0xD0)))
      gfOut:flush()
    end)
    debug_continueFromBreakpoint(co_run)
    return 1
  end)
  return 'armed'
end

function hoiGarrisonFillStop()
  pcall(debug_removeBreakpoint, ENTRY)
  pcall(debug_removeBreakpoint, PUSH)
  pcall(function() gfOut:close() end)
  return 'stopped'
end
