-- hoientrydays.lua, after probes/hoi.lua: chosen countries' goods at four points of a new game's entry - before and
-- after its first day (CInGameIdler::Enter's call of RunDailyPass at rva 0x25CB2E) and before and after its second
-- (RunSupplyAndConvoyIterations' call at 0x279157, which stands after the filling of the provinces). Each line: the
-- point, then for each country its capital's pool (seven goods, thousandths) and the supplies and fuel lying in every
-- other province it controls, summed.
-- hoiEntryDaysArm('path', {'JAP','USA'}) before Play is pressed; hoiEntryDaysDisarm() once the game stands.
local b = hoiB
local POINTS = {
  { b + 0x25CB2E, 'before day 1' }, { b + 0x25CB33, 'after day 1' },
  { b + 0x279157, 'before day 2' }, { b + 0x27915C, 'after day 2' },
}

local function countryByTag(tag)
  local db = readInteger(b + 0x16855A4)
  local vec = readInteger(db + 0x16C)
  for id = 1, 300 do
    local c = readInteger(vec + id * 4)
    if c and c ~= 0 and readString(c + 0xCA4, 3) == tag then return c end
  end
end

function hoiEntryDaysLine(where)
  local st = hoiState()
  local first, last = readInteger(st + 0xB8C), readInteger(st + 0xB90)
  local count = math.min((last - first) // 4, 20000)
  local wanted, out = {}, {}
  for _, tag in ipairs(hoiEntryDaysTags) do
    local c = countryByTag(tag)
    if c then wanted[readInteger(c + 0xCA8)] = { tag = tag, capital = readInteger(c + 0xE24), supplies = 0, fuel = 0, n = 0 } end
  end
  for i = 1, count - 1 do
    local p = readInteger(first + i * 4)
    if p and p ~= 0 then
      local w = wanted[readInteger(p + 0x338)]
      if w and i ~= w.capital then
        local s, f = readInteger(p + 0x15C + 8), readInteger(p + 0x15C + 12)
        if s ~= 0 or f ~= 0 then w.supplies = w.supplies + s; w.fuel = w.fuel + f; w.n = w.n + 1 end
      end
    end
  end
  for _, w in pairs(wanted) do
    local p = readInteger(first + w.capital * 4)
    local t = {}
    for i = 0, 6 do t[#t + 1] = tostring(readInteger(p + 0x15C + 8 + i * 4)) end
    out[#out + 1] = string.format('%s pool %s ; provinces %d supplies %d fuel %d', w.tag, table.concat(t, ' '), w.n, w.supplies, w.fuel)
  end
  table.sort(out)
  return where .. ' : ' .. table.concat(out, ' | ')
end

-- Every province a country controls with supplies or fuel lying in it: 'id supplies fuel', a line each, id order.
function hoiEntryDaysDump(path, tag)
  local st = hoiState()
  local first, last = readInteger(st + 0xB8C), readInteger(st + 0xB90)
  local count = math.min((last - first) // 4, 20000)
  local c = countryByTag(tag)
  if not c then return end
  local id = readInteger(c + 0xCA8)
  local f = io.open(path, 'w')
  for i = 1, count - 1 do
    local p = readInteger(first + i * 4)
    if p and p ~= 0 and readInteger(p + 0x338) == id then
      local s, fu = readInteger(p + 0x15C + 8), readInteger(p + 0x15C + 12)
      if s ~= 0 or fu ~= 0 then f:write(string.format('%d %d %d\n', i, s, fu)) end
    end
  end
  f:close()
end

function hoiEntryDaysDisarm()
  if hoiEntryDaysArmed then
    for _, point in ipairs(POINTS) do debug_removeBreakpoint(point[1]) end
    hoiEntryDaysArmed = false
  end
  if hoiEntryDaysFile then hoiEntryDaysFile:close(); hoiEntryDaysFile = nil end
end

function hoiEntryDaysArm(path, tags)
  hoiEntryDaysDisarm()
  hoiEntryDaysFile = io.open(path, 'w')
  hoiEntryDaysTags = tags
  hoiEntryDaysArmed = true
  for _, point in ipairs(POINTS) do
    local where = point[2]
    debug_setBreakpoint(point[1], 1, bptExecute, bpmDebugRegister, function()
      local ok, text = pcall(hoiEntryDaysLine, where)
      -- hoiEntryDaysDumps = { folder = ..., tags = {...} }: each of those countries' provinces at every point.
      if hoiEntryDaysDumps then
        for _, tag in ipairs(hoiEntryDaysDumps.tags) do
          pcall(hoiEntryDaysDump, hoiEntryDaysDumps.folder .. '/' .. tag .. '_' .. where:gsub(' ', '_') .. '.txt', tag)
        end
      end
      if hoiEntryDaysFile then
        hoiEntryDaysFile:write((ok and text or (where .. ' error ' .. tostring(text))) .. '\n')
        hoiEntryDaysFile:flush()
      end
      debug_continueFromBreakpoint(co_run)
      return 1
    end)
  end
  return 'armed'
end
