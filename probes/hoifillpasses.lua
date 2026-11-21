-- hoifillpasses.lua, after probes/hoi.lua: chosen provinces' supplies and fuel at the head of every pass of a new
-- game's filling - the call of CSupply::DailySupplyPass inside RunSupplyAndConvoyIterations (rva 0x278F36). One line a
-- pass: 'pass N : id supplies fuel | id supplies fuel ...', N from nought. Lines are kept in memory and written by
-- hoiFillPassesWrite(path), so that the 251 hits cost no file write each.
-- hoiFillPassesArm({4896, 5281, ...}) after Play is pressed; hoiFillPassesWrite(path) once the game stands.
local b = hoiB
local PASS_HEAD = b + 0x278F36

function hoiFillPassesDisarm()
  if hoiFillPassesArmed then debug_removeBreakpoint(PASS_HEAD); hoiFillPassesArmed = false end
end

function hoiFillPassesArm(provinces)
  hoiFillPassesDisarm()
  hoiFillPassesLines, hoiFillPassesN = {}, 0
  hoiFillPassesArmed = true
  debug_setBreakpoint(PASS_HEAD, 1, bptExecute, bpmDebugRegister, function()
    pcall(function()
      local first = readInteger(hoiState() + 0xB8C)
      local t = {}
      for _, id in ipairs(provinces) do
        local p = readInteger(first + id * 4)
        t[#t + 1] = string.format('%d %d %d', id, readInteger(p + 0x15C + 8), readInteger(p + 0x15C + 12))
      end
      hoiFillPassesLines[#hoiFillPassesLines + 1] = 'pass ' .. hoiFillPassesN .. ' : ' .. table.concat(t, ' | ')
      hoiFillPassesN = hoiFillPassesN + 1
    end)
    debug_continueFromBreakpoint(co_run)
    return 1
  end)
  return 'armed'
end

function hoiFillPassesWrite(path)
  hoiFillPassesDisarm()
  local f = io.open(path, 'w')
  for _, line in ipairs(hoiFillPassesLines or {}) do f:write(line .. '\n') end
  f:close()
  return #(hoiFillPassesLines or {})
end
