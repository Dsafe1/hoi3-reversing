-- hoitradeapply.lua, after probes/hoi.lua (FINDINGS-liveread.md, section 155): CTradeAction::Apply (rva 0x6352F0, the action in ECX) for every trade action
-- touching one country - actor (+0xC id), recipient (+0x14 id), type (+0x18: 0 propose, 1 decline, 2 accept), value
-- (+0x24: 0 a cancellation), and the route's two goods blocks (route at +0x28; +0x44 what `from` hands over, +0x34 what
-- `to` does; goods 0 supplies, 2 money). One debug register.
local b = hoiB
local APPLY = b + 0x6352F0

local function tagOf(id)
  local db = readInteger(b + 0x16855A4)
  local c = readInteger(readInteger(db + 0x16C) + id * 4)
  return c and readString(c + 0xCA4, 3) or '?'
end
local function goods(vec)
  local p = readInteger(vec)
  if not p or p == 0 then return '-' end
  local t = {}
  for i = 0, 6 do t[#t + 1] = tostring(readInteger(p + i * 4)) end
  return table.concat(t, ' ')
end

function hoiSaArm(tag)
  hoiSaLines, hoiSaErrs = {}, {}
  debug_setBreakpoint(APPLY, 1, bptExecute, bpmDebugRegister, function()
    debug_getContext()
    local ok, err = pcall(function()
      local t = ECX
      local actor, recipient = tagOf(readInteger(t + 0xC)), tagOf(readInteger(t + 0x14))
      if actor ~= tag and recipient ~= tag then return end
      local r = t + 0x28
      hoiSaLines[#hoiSaLines + 1] = string.format('tick %d %s->%s type %d value %d from[%s] to[%s]', hoiTick(), actor, recipient,
        readInteger(t + 0x18), readBytes(t + 0x24, 1), goods(r + 0x44), goods(r + 0x34))
    end)
    if not ok then hoiSaErrs[#hoiSaErrs + 1] = tostring(err) end
    debug_continueFromBreakpoint(co_run)
    return 1
  end)
  return 'armed'
end

function hoiSaStop()
  debug_removeBreakpoint(APPLY)
  return 'stopped'
end

function hoiSaDump(path)
  local f = io.open(path, 'w')
  f:write('ERR ' .. table.concat(hoiSaErrs, '\n') .. '\nLINES\n' .. table.concat(hoiSaLines, '\n') .. '\n')
  f:close()
  return #hoiSaLines .. ' lines'
end
