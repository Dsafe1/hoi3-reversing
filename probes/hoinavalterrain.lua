-- Does a sea battle ever take a terrain modifier? Two execute breakpoints, logging only.
--   CNavalCombatant::ApplyCombatModifiers, at its one ret: the side, the battle's terrain and the
--     thirty "modifier used this round" bytes of the side (CCombatant +0x08; byte 0x19 is BM_TERRAIN).
--   CCombatant::AddTerrainModifier, the one site that adds BM_TERRAIN: the class of the side it ran for.
-- Set hoiNavalTerrainLog to the file to write before dofile(). hoiNavalTerrainStop() takes them away.
-- Every rva is valid only for this build. See findings/FINDINGS-combatmods.md, section 11.
local b = getAddress('hoi3_tfh.exe')
local EXIT = b + 0x166E44
local TERRAIN = b + 0x165530
local LOG = hoiNavalTerrainLog or error('set hoiNavalTerrainLog first')

hoiNT = { passes = 0, terrainCalls = {}, lines = 0, seen = {} }
local t = hoiNT

local function write(line)
  if t.lines >= 400 then return end
  t.lines = t.lines + 1
  local f = io.open(LOG, 'a')
  f:write(line, '\n')
  f:close()
end

-- CTerrain +0x28 is its name, a string with fifteen characters in place and its capacity at +0x14.
local function terrainName(terrain)
  local capacity = readInteger(terrain + 0x3C)
  if capacity and capacity > 15 then return readString(readInteger(terrain + 0x28), 40) end
  return readString(terrain + 0x28, 16)
end

local function guarded(fn)
  return function()
    pcall(fn)
    debug_continueFromBreakpoint(co_run)
    return 1
  end
end

debug_setBreakpoint(EXIT, 1, bptExecute, bpmDebugRegister, guarded(function()
  -- at the ret the first argument, the other side, is at [esp+4]; this pass ran for the side that is not it
  debug_getContext()
  local other = readInteger(ESP + 4)
  local combat = readInteger(other + 0x3C)
  local side = readInteger(combat + 0x10)
  if side == other then side = readInteger(combat + 0x14) end
  t.passes = t.passes + 1
  local terrain = readInteger(combat + 0x24)
  local name = terrain ~= 0 and terrainName(terrain) or '?'
  local flags = {}
  for i = 0, 29 do flags[#flags + 1] = tostring(readBytes(side + 8 + i, 1)) end
  local key = string.format('%X', combat) .. (readBytes(side + 0x38, 1) == 1 and 'A' or 'D')
  t.seen[key] = (t.seen[key] or 0) + 1
  -- the first six rounds of each side of each battle, then every twelfth
  if t.seen[key] <= 6 or t.seen[key] % 12 == 0 then
    write(string.format('pass tick=%d combat=%X side=%s vt=%X terrain=%s(%d) round=%d used=%s BM_TERRAIN=%s',
      readInteger(readInteger(b + 0x1689790) + 0xBDC), combat, key:sub(-1), readInteger(side) - b, name,
      terrain ~= 0 and readInteger(terrain + 8) or -1, t.seen[key], table.concat(flags), flags[0x19 + 1]))
  end
end))

debug_setBreakpoint(TERRAIN, 1, bptExecute, bpmDebugRegister, guarded(function()
  debug_getContext()
  local vt = readInteger(ECX) - b
  t.terrainCalls[vt] = (t.terrainCalls[vt] or 0) + 1
  if t.terrainCalls[vt] == 1 then write(string.format('AddTerrainModifier first called for a side of class vt=%X', vt)) end
end))

function hoiNavalTerrainReport()
  local out = { 'naval passes=' .. t.passes .. ' lines=' .. t.lines }
  for vt, n in pairs(t.terrainCalls) do out[#out + 1] = string.format('AddTerrainModifier vt=%X x%d', vt, n) end
  return table.concat(out, ' | ')
end

function hoiNavalTerrainStop()
  debug_removeBreakpoint(EXIT)
  debug_removeBreakpoint(TERRAIN)
  return 'removed'
end
return 'armed'
