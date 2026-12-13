-- Blizzcord Archive / View
-- The Archive window: a month calendar to pick a day, a list of chats to narrow it, and a
-- search over everything. It reads the chat Blizzcord moved here at logout (BlizzcordArchive)
-- together with what Blizzcord still holds itself (the last day), so a day is never half shown.
-- Nothing is ever written or removed from here.

local ns = _G.Blizzcord
if not ns then return end

local cfg = ns.cfg
local format, lower, max, min, floor = string.format, string.lower, math.max, math.min, math.floor
local concat = table.concat

local WIN_W, WIN_H = 780, 520
local LEFT_W = 216
local CELL_W, CELL_H = 28, 22
local ROWS, ROW_H = 12, 20               -- the chat list
local CHUNK = 150                         -- lines drawn per frame, so a long day never stalls the game
local MAX_DAY = 4000                      -- lines drawn for one day
local LIMIT = 300                         -- search results kept (the newest)
local AROUND = 25                         -- lines either side of a search result
local PER_FRAME = 10                      -- saved pieces searched per frame
local HINT = "Search everything saved, or pick a day."

local V = { only = {}, nOnly = 0, listOff = 0, cells = {}, rows = {}, lines = {} }

local function Store() return _G.BlizzcordArchive or { days = {}, convs = {}, batches = {} } end
local function DayOf(ts) return date("%Y-%m-%d", ts) end
local function TimeOf(line) return tonumber(line:match("^(%d+)")) end

-- Channels once saved under their full name belong to the channel.
local function Base(saved)
  if saved:find("^ch:") then return saved:match("^(.-) %- ") or saved end
  return saved
end

-- A chat's name and colour, whether or not it is open now.
local function Source(key)
  local _, label, color = ns.SourceInfo(key)
  local meta = Store().convs[key] or ns.Arch().convs[key]
  if not ns.convs[key] and meta and meta.label then label = meta.label end
  color = color or { 0.7, 0.7, 0.7 }
  return label or key, color
end

-- ---------------------------------------------------------------------------
-- What is saved: the days, and the chats in each
-- ---------------------------------------------------------------------------
-- index[day][chat] = true. The Archive's days, and the lines Blizzcord still holds.
local function BuildIndex()
  local index, keys = {}, {}
  local function note(day, key)
    local d = index[day]
    if not d then d = {}; index[day] = d end
    d[key] = true
    keys[key] = true
  end
  for day, byKey in pairs(Store().days) do
    for saved, text in pairs(byKey) do
      if type(text) == "string" and text ~= "" then note(day, Base(saved)) end
    end
  end
  for saved, c in pairs(ns.Arch().convs) do
    local key = Base(saved)
    ns.ArchiveEachLine(c, function(line)
      local ts = TimeOf(line)
      if ts then note(DayOf(ts), key) end
    end)
  end
  V.index = index
  local list = {}
  for key in pairs(keys) do list[#list + 1] = { key = key, label = Source(key) } end
  table.sort(list, function(a, b)
    local x, y = lower(a.label), lower(b.label)
    if x ~= y then return x < y end
    return a.key < b.key
  end)
  V.chats = list
  V.first, V.last = nil, nil
  for day in pairs(index) do
    if not V.first or day < V.first then V.first = day end
    if not V.last or day > V.last then V.last = day end
  end
end

local function HasChat(day)
  local d = V.index[day]
  if not d then return false end
  if V.nOnly == 0 then return true end
  for key in pairs(V.only) do
    if d[key] then return true end
  end
  return false
end

-- Every saved line of a day, oldest first: { ts, key, line }.
local function DayLines(day)
  local out, n = {}, 0
  local only = V.nOnly > 0 and V.only or nil
  local function take(saved, line)
    local key = Base(saved)
    if only and not only[key] then return end
    local ts = TimeOf(line)
    if ts then
      n = n + 1
      out[#out + 1] = { ts = ts, key = key, line = line, n = n }
    end
  end
  local byKey = Store().days[day]
  if byKey then
    for saved, text in pairs(byKey) do
      if not only or only[Base(saved)] then
        for line in tostring(text):gmatch("[^\n]+") do take(saved, line) end
      end
    end
  end
  for saved, c in pairs(ns.Arch().convs) do
    if not only or only[Base(saved)] then
      ns.ArchiveEachLine(c, function(line)
        local ts = TimeOf(line)
        if ts and DayOf(ts) == day then take(saved, line) end
      end)
    end
  end
  table.sort(out, function(a, b)
    if a.ts ~= b.ts then return a.ts < b.ts end
    return a.n < b.n
  end)
  return out
end

-- ---------------------------------------------------------------------------
-- Showing lines
-- ---------------------------------------------------------------------------
local function Status(text) V.status:SetText(text) end

-- "Name: what they said", with any words searched for in gold. Returns text, r, g, b.
local function Said(rec, th)
  local text = rec.text
  if V.words then
    for _, w in ipairs(V.words) do text = ns.GoldName(text, w, th.gold) end
  end
  if rec.kind == "speech" then
    local who = format("|cff%s%s|r", ns.ClassHex(rec.class) or th.dim, rec.author or "")
    return who .. ": " .. text, ns.H(th.text)
  end
  return text, rec.r, rec.g, rec.b
end

-- What is listed, as plain text for the Copy button.
local function Keep(line)
  line = (ns.StripEscapes(line):gsub("|cn.-:", ""):gsub("|K.-|k", "?"):gsub("|n", "\n"))
  V.lines[#V.lines + 1] = line
end

local function Buttons(mode)
  V.mode = mode
  V.back:SetShown(mode == "around")
  V.whole:SetShown(mode == "around")
end

local function Stop()
  V.frame:SetScript("OnUpdate", nil)
  V.job = nil
end

local function Wipe()
  Stop()
  V.smf:Clear()
  V.lines, V.texts = {}, {}
end

-- A line into the message frame, and into the list that is measured for TopAlign.
local function Add(line, r, g, b)
  V.smf:AddMessage(line, r, g, b)
  V.texts[#V.texts + 1] = line
end

-- The message frame fills from the bottom, so a short list sits at the bottom with an empty
-- page above it, and a long one shows its end. This puts the start at the top: a short list is
-- followed by blank lines that push it up, a long one is scrolled so its first line is the first
-- seen. The heights are measured with a hidden text of the same font and width.
local function TopAlign()
  local smf, rows = V.smf, V.texts
  local n = #rows
  if n == 0 then return end
  local meas = V.meas
  meas:SetFont(ns.FontPath(), cfg.fontSize, "")
  meas:SetWidth(max(50, (smf:GetWidth() or 500) - 28))      -- a little narrower: lines wrap indented
  local avail, gap = smf:GetHeight() or 400, 3
  local used, fit = 0, 0
  for i = 1, n do
    meas:SetText(rows[i])
    used = used + (meas:GetStringHeight() or cfg.fontSize + 2) + gap
    if used > avail then break end
    fit = i
  end
  if fit == n then
    for _ = 1, floor((avail - used) / (cfg.fontSize + 2 + gap)) do smf:AddMessage(" ") end
  else
    smf:SetScrollOffset(max(0, smf:GetNumMessages() - max(1, fit)))
  end
end

-- Chats named in front of a line, unless only one chat is being read.
local function Tag(key, th)
  if V.nOnly == 1 then return "" end
  local label, color = Source(key)
  return format("|cff%s[%s]|r ", ns.RGB2Hex(color[1], color[2], color[3]), label)
end

local Refresh                         -- below

local function DayStep(self)
  local job = V.job
  if not job then self:SetScript("OnUpdate", nil) return end
  local th = ns.Theme()
  local drawn = 0
  while job.at <= #job.list and drawn < CHUNK do
    local item = job.list[job.at]
    job.at = job.at + 1
    local rec = ns.ArchiveParse(item.line)
    -- a copy in a feed would list a message twice, unless that feed is what is read
    if rec and (V.nOnly == 1 or not rec.from) then
      local text, r, g, b = Said(rec, th)
      local line = format("|cff%s%s|r %s%s", th.faint, ns.TimeStr(rec.ts), Tag(item.key, th), text)
      Add(line, r, g, b)
      Keep(line)
      job.shown = job.shown + 1
      drawn = drawn + 1
    end
  end
  if job.at > #job.list then
    Stop()
    TopAlign()
    if job.shown == 0 then
      Status("Nothing saved on this day" .. (V.nOnly > 0 and " in these chats." or "."))
    elseif job.cut then
      Status(format("%d lines shown of %d. Pick one chat to see the rest.", job.shown, job.total))
    else
      Status(format("%d %s.", job.shown, job.shown == 1 and "line" or "lines"))
    end
  end
end

local function ShowDay()
  Wipe()
  Buttons("day")
  V.words = nil
  local th = ns.Theme()
  local day = V.day
  local y, m, d = day:match("^(%d+)-(%d+)-(%d+)$")
  local list = DayLines(day)
  local total = #list
  local heading = date("%A, %B %d %Y", time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 }))
  Add(format("|cff%s----  %s  ----|r", th.faint, heading), 1, 1, 1)
  Keep(heading)
  if total > MAX_DAY then
    for i = total, MAX_DAY + 1, -1 do list[i] = nil end
  end
  V.job = { list = list, at = 1, shown = 0, total = total, cut = total > MAX_DAY }
  Status("Reading...")
  V.frame:SetScript("OnUpdate", function(self)
    if not ns.Safe(DayStep, self) then Stop() end
  end)
end

-- ---------------------------------------------------------------------------
-- Search
-- ---------------------------------------------------------------------------
local function Pieces()
  local list = {}
  -- the newest first: what Blizzcord still holds, then the Archive's days, newest day first
  for saved, c in pairs(ns.Arch().convs) do
    local key = Base(saved)
    if V.nOnly == 0 or V.only[key] then
      for _, block in ipairs(type(c.blocks) == "table" and c.blocks or {}) do
        list[#list + 1] = { text = tostring(block), key = key }
      end
      if type(c.log) == "table" and #c.log > 0 then list[#list + 1] = { text = concat(c.log, "\n"), key = key } end
    end
  end
  local days = {}
  for day in pairs(Store().days) do days[#days + 1] = day end
  table.sort(days, function(a, b) return a > b end)
  for _, day in ipairs(days) do
    for saved, text in pairs(Store().days[day]) do
      local key = Base(saved)
      if type(text) == "string" and (V.nOnly == 0 or V.only[key]) then list[#list + 1] = { text = text, key = key } end
    end
  end
  return list
end

local function Matches(rec, words)
  local text = rec.kind == "speech" and ((rec.author or "") .. ": " .. rec.text) or rec.text
  text = lower(ns.StripEscapes(text))
  for _, w in ipairs(words) do
    if not text:find(w, 1, true) then return false end
  end
  return true
end

local function ShowResults()
  Stop()
  local th = ns.Theme()
  V.smf:Clear()
  V.lines, V.texts = {}, {}
  Buttons("results")
  for i, hit in ipairs(V.hits) do
    local label, color = Source(hit.key)
    local text, r, g, b = Said(hit.rec, th)
    local day = date("%b %d %Y", hit.rec.ts)
    local line = format("|cff%s|Hbza:%d|h%s %s|h|r |cff%s[%s]|r %s", th.accent, i, day, ns.TimeStr(hit.rec.ts),
      ns.RGB2Hex(color[1], color[2], color[3]), label, text)
    Add(line, r, g, b)
    Keep(line)
  end
  TopAlign()
  if #V.hits == 0 then
    Status("Nothing found.")
  elseif V.more then
    Status(format("Newest %d. Add a word to narrow it.", #V.hits))
  else
    Status(format("%d %s. Click a date to read around it.", #V.hits, #V.hits == 1 and "match" or "matches"))
  end
end

local function SearchStep(self)
  local job = V.job
  if not job then self:SetScript("OnUpdate", nil) return end
  local budget = PER_FRAME
  while budget > 0 and job.at <= #job.pieces and #job.hits < LIMIT do
    budget = budget - 1
    local p = job.pieces[job.at]
    job.at = job.at + 1
    if lower(p.text):find(job.first, 1, true) then
      local lines = {}
      for line in p.text:gmatch("[^\n]+") do lines[#lines + 1] = line end
      for i = #lines, 1, -1 do
        if lower(lines[i]):find(job.first, 1, true) then
          local rec = ns.ArchiveParse(lines[i])
          if rec and (V.nOnly > 0 or not rec.from) and Matches(rec, job.words) then
            if #job.hits >= LIMIT then job.more = true break end
            job.hits[#job.hits + 1] = { rec = rec, key = p.key, line = lines[i], piece = lines }
          end
        end
      end
    end
  end
  if job.at > #job.pieces or #job.hits >= LIMIT then
    Stop()
    table.sort(job.hits, function(a, b) return a.rec.ts < b.rec.ts end)
    V.hits, V.more = job.hits, job.more or #job.hits >= LIMIT
    V.job = nil
    ShowResults()
  end
end

local function Search()
  local words = {}
  for w in lower(V.input:GetText() or ""):gmatch("%S+") do words[#words + 1] = w end
  if #words == 0 then
    V.words = nil
    return ShowDay()
  end
  local first = words[1]
  for _, w in ipairs(words) do if #w > #first then first = w end end
  Wipe()
  Buttons("results")
  V.words = words
  V.hits = {}
  V.job = { pieces = Pieces(), at = 1, hits = {}, words = words, first = first }
  Status("Searching...")
  V.frame:SetScript("OnUpdate", function(self)
    if not ns.Safe(SearchStep, self) then Stop() end
  end)
end

-- The lines either side of a result, in the same chat.
local function ShowAround(i)
  local hit = V.hits and V.hits[i]
  if not hit then return end
  local th = ns.Theme()
  V.smf:Clear()
  V.lines = { "[" .. (Source(hit.key)) .. "]" }
  Buttons("around")
  V.around = hit
  local at
  for j, line in ipairs(hit.piece) do
    if line == hit.line then at = j break end
  end
  if not at then return Status("That line is not there any more.") end
  local day, mark
  for j = max(1, at - AROUND), min(#hit.piece, at + AROUND) do
    local rec = ns.ArchiveParse(hit.piece[j])
    if rec then
      local d = DayOf(rec.ts)
      if d ~= day then
        day = d
        local heading = format("|cff%s----  %s  ----|r", th.faint, date("%A, %B %d %Y", rec.ts))
        V.smf:AddMessage(heading, 1, 1, 1)
        Keep(heading)
      end
      local text, r, g, b = Said(rec, th)
      local here = j == at and format("|cff%s>>|r ", th.gold) or ""
      local line = format("|cff%s%s|r %s", th.faint, ns.TimeStr(rec.ts), text)
      V.smf:AddMessage(here .. line, r, g, b)
      Keep(line)
      if j == at then mark = V.smf:GetNumMessages() end
    end
  end
  V.smf:ScrollToBottom()
  if mark then V.smf:SetScrollOffset(max(0, V.smf:GetNumMessages() - mark - 5)) end
  Status((Source(hit.key)) .. ", " .. date("%b %d %Y", hit.rec.ts) .. " " .. ns.TimeStr(hit.rec.ts))
end

-- ---------------------------------------------------------------------------
-- Calendar and chat list
-- ---------------------------------------------------------------------------
local function MonthTime(y, m, d) return time({ year = y, month = m, day = d, hour = 12 }) end

local function StyleCell(b)
  local th = ns.Theme()
  if not b.day then b:Hide() return end
  b:Show()
  b.fs:SetText(b.num)
  b.dot:SetShown((b.has and b.day ~= V.day) and true or false)
  b.dot:SetColorTexture(ns.H(th.accent))
  if b.day == V.day then
    b.bg:SetColorTexture(ns.H(th.accent))
    b.bg:Show()
    b.fs:SetTextColor(ns.H(th.onAccent))
  else
    b.bg:Hide()
    b.fs:SetTextColor(ns.H(b.day == V.today and th.gold or (b.has and th.text or th.faint)))
  end
end

local function RefreshCalendar()
  local y, m = V.year, V.month
  V.monthLabel:SetText(date("%B %Y", MonthTime(y, m, 1)))
  local firstWday = date("*t", MonthTime(y, m, 1)).wday          -- 1 = Sunday
  local count = date("*t", MonthTime(y, m + 1, 0)).day
  for i = 1, 42 do
    local b = V.cells[i]
    local n = i - firstWday + 1
    if n >= 1 and n <= count then
      b.num = n
      b.day = format("%04d-%02d-%02d", y, m, n)
      b.has = HasChat(b.day)
    else
      b.num, b.day, b.has = nil, nil, nil
    end
    StyleCell(b)
  end
end

local function RefreshList()
  local th = ns.Theme()
  local items = V.chats
  V.listOff = max(0, min(V.listOff, #items + 1 - ROWS))
  for i = 1, ROWS do
    local r = V.rows[i]
    local at = i + V.listOff                       -- 1 is "All chats"
    local item = at > 1 and items[at - 1] or nil
    if at == 1 or item then
      r:Show()
      r.key = item and item.key or nil
      local on = item and V.only[item.key] or (not item and V.nOnly == 0)
      if item then
        local _, color = Source(item.key)
        r.sw:SetColorTexture(color[1], color[2], color[3], 1)
        r.sw:Show()
        r.fs:SetText(item.label)
      else
        r.sw:Hide()
        r.fs:SetText("All chats")
      end
      r.fs:SetTextColor(ns.H(on and th.text or th.dim))
      r.sel:SetShown(on and true or false)
      r.sel:SetColorTexture(unpack(th.activebg))
    else
      r:Hide()
    end
  end
end

local function Info()
  if V.first then
    V.info:SetText(format("%s to %s", date("%b %d %Y", MonthTime(tonumber(V.first:sub(1, 4)), tonumber(V.first:sub(6, 7)), tonumber(V.first:sub(9, 10)))),
      date("%b %d %Y", MonthTime(tonumber(V.last:sub(1, 4)), tonumber(V.last:sub(6, 7)), tonumber(V.last:sub(9, 10))))))
  else
    V.info:SetText("nothing saved yet")
  end
end

function Refresh()
  if not V.frame then return end
  local th = ns.Theme()
  RefreshCalendar()
  RefreshList()
  V.smf:SetFont(ns.FontPath(), cfg.fontSize, "")
  V.frame.divider:SetColorTexture(unpack(th.sep))
  V.glass:SetVertexColor(ns.H(th.dim))
end

local function GoDay(day)
  V.day = day
  V.year, V.month = tonumber(day:sub(1, 4)), tonumber(day:sub(6, 7))
  V.input:SetText("")
  V.words = nil
  RefreshCalendar()
  ShowDay()
end

local function Shift(by)
  local m = V.month + by
  V.year = V.year + floor((m - 1) / 12)
  V.month = (m - 1) % 12 + 1
  RefreshCalendar()
end

local function Latest()
  -- the newest day with chat in the chats chosen
  local best
  for day in pairs(V.index) do
    if HasChat(day) and (not best or day > best) then best = day end
  end
  return best
end

local function Chosen()
  Refresh()
  if V.mode == "results" and V.words then Search() else ShowDay() end
end

local function Toggle(key)
  if not key then
    V.only, V.nOnly = {}, 0
  elseif V.only[key] then
    V.only[key] = nil
    V.nOnly = V.nOnly - 1
  else
    V.only[key] = true
    V.nOnly = V.nOnly + 1
  end
  Chosen()
end

-- ---------------------------------------------------------------------------
-- The window
-- ---------------------------------------------------------------------------
local function Build()
  if V.frame then return end
  local f = CreateFrame("Frame", "BlizzcordArchiveWindow", UIParent)
  V.frame = f
  f:SetSize(WIN_W, WIN_H)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:Hide()

  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  ns.RegTex(bg, "panel")
  ns.AddWash(f, 1, 0.85)
  for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
                       { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local t = f:CreateTexture(nil, "BORDER")
    t:SetPoint(e[1])
    t:SetPoint(e[2])
    if e[3] then t:SetHeight(1) else t:SetWidth(1) end
    ns.RegTex(t, "border")
  end

  -- title bar
  local head = CreateFrame("Frame", nil, f)
  head:SetPoint("TOPLEFT")
  head:SetPoint("TOPRIGHT")
  head:SetHeight(28)
  head:EnableMouse(true)
  head:RegisterForDrag("LeftButton")
  head:SetScript("OnDragStart", function() f:StartMoving() end)
  head:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
  local hsep = head:CreateTexture(nil, "BORDER")
  hsep:SetPoint("BOTTOMLEFT")
  hsep:SetPoint("BOTTOMRIGHT")
  hsep:SetHeight(1)
  ns.RegTex(hsep, "sep")
  local title = ns.FS(head, 13, "text", "")
  title:SetPoint("LEFT", 12, 0)
  title:SetText("Archive")
  V.info = ns.FS(head, 11, "dim", "")
  V.info:SetPoint("LEFT", title, "RIGHT", 10, 0)
  local close = ns.MiniButton(head, "x", 20, 18, function() f:Hide() end)
  close:SetPoint("RIGHT", -6, 0)
  local copy = ns.MiniButton(head, "Copy", 44, 18, function()
    if #V.lines == 0 then return Status("Nothing to copy yet.") end
    ns.ShowCopyText("Copy archive", concat(V.lines, "\n"))
  end)
  copy:SetPoint("RIGHT", close, "LEFT", -4, 0)

  -- the line between the two halves
  local div = f:CreateTexture(nil, "BORDER")
  f.divider = div
  div:SetPoint("TOPLEFT", LEFT_W, -29)
  div:SetPoint("BOTTOMLEFT", LEFT_W, 0)
  div:SetWidth(1)

  -- calendar
  local cal = CreateFrame("Frame", nil, f)
  cal:SetPoint("TOPLEFT", 0, -29)
  cal:SetSize(LEFT_W, 204)
  local prev = ns.MiniButton(cal, "<", 24, 18, function() Shift(-1) end)
  prev:SetPoint("TOPLEFT", 8, -6)
  local nxt = ns.MiniButton(cal, ">", 24, 18, function() Shift(1) end)
  nxt:SetPoint("TOPRIGHT", -8, -6)
  V.monthLabel = ns.FS(cal, 12, "text", "")
  V.monthLabel:SetPoint("LEFT", prev, "RIGHT", 4, 0)
  V.monthLabel:SetPoint("RIGHT", nxt, "LEFT", -4, 0)
  V.monthLabel:SetJustifyH("CENTER")
  for i, name in ipairs({ "Su", "Mo", "Tu", "We", "Th", "Fr", "Sa" }) do
    local fs = ns.FS(cal, 10, "faint", "")
    fs:SetPoint("TOPLEFT", 10 + (i - 1) * CELL_W, -32)
    fs:SetWidth(CELL_W)
    fs:SetJustifyH("CENTER")
    fs:SetText(name)
  end
  for i = 1, 42 do
    local b = CreateFrame("Button", nil, cal)
    b:SetSize(CELL_W, CELL_H)
    b:SetPoint("TOPLEFT", 10 + ((i - 1) % 7) * CELL_W, -46 - floor((i - 1) / 7) * CELL_H)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetPoint("TOPLEFT", 1, -1)
    b.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    b.bg:Hide()
    b.dot = b:CreateTexture(nil, "ARTWORK")
    b.dot:SetSize(4, 2)
    b.dot:SetPoint("BOTTOM", 0, 1)
    b.dot:Hide()
    b.hov = b:CreateTexture(nil, "BORDER")
    b.hov:SetPoint("TOPLEFT", 1, -1)
    b.hov:SetPoint("BOTTOMRIGHT", -1, 1)
    b.hov:Hide()
    b.fs = ns.FS(b, 12, "text", "")
    b.fs:SetPoint("CENTER", 0, 1)
    b.fs:SetJustifyH("CENTER")
    b:SetScript("OnEnter", function(self)
      self.hov:SetColorTexture(unpack(ns.Theme().hover))
      self.hov:Show()
    end)
    b:SetScript("OnLeave", function(self) self.hov:Hide() end)
    b:SetScript("OnClick", function(self)
      if self.day then ns.Safe(GoDay, self.day) end
    end)
    V.cells[i] = b
  end
  local latest = ns.MiniButton(cal, "Latest day", 80, 18, function()
    local day = Latest()
    if day then ns.Safe(GoDay, day) end
  end)
  latest:SetPoint("BOTTOM", 0, 6)

  -- chats
  local chatsTitle = ns.FS(f, 9, "faint", "")
  chatsTitle:SetPoint("TOPLEFT", 12, -242)
  chatsTitle:SetText("CHATS  (click to choose which to read)")
  local list = CreateFrame("Frame", nil, f)
  list:SetPoint("TOPLEFT", 0, -258)
  list:SetSize(LEFT_W, ROWS * ROW_H)
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta)
    V.listOff = V.listOff - delta * 3
    RefreshList()
  end)
  for i = 1, ROWS do
    local r = CreateFrame("Button", nil, list)
    r:SetSize(LEFT_W - 12, ROW_H)
    r:SetPoint("TOPLEFT", 6, -(i - 1) * ROW_H)
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetAllPoints()
    r.sel:Hide()
    r.hov = r:CreateTexture(nil, "BORDER")
    r.hov:SetAllPoints()
    r.hov:Hide()
    r.sw = r:CreateTexture(nil, "ARTWORK")
    r.sw:SetSize(6, 6)
    r.sw:SetPoint("LEFT", 6, 0)
    r.fs = ns.FS(r, 11, "dim", "")
    r.fs:SetPoint("LEFT", 18, 0)
    r.fs:SetPoint("RIGHT", -4, 0)
    r.fs:SetWordWrap(false)
    r:SetScript("OnEnter", function(self)
      self.hov:SetColorTexture(unpack(ns.Theme().hover))
      self.hov:Show()
    end)
    r:SetScript("OnLeave", function(self) self.hov:Hide() end)
    r:SetScript("OnClick", function(self) ns.Safe(Toggle, self.key) end)
    V.rows[i] = r
  end

  -- search and the lines
  local RX = LEFT_W + 8
  local boxBg = f:CreateTexture(nil, "BACKGROUND", nil, 3)
  boxBg:SetPoint("TOPLEFT", RX, -36)
  boxBg:SetPoint("TOPRIGHT", -10, -36)
  boxBg:SetHeight(22)
  ns.RegTex(boxBg, "inbg")
  local input = CreateFrame("EditBox", nil, f)
  V.input = input
  input:SetPoint("TOPLEFT", RX + 26, -36)
  input:SetPoint("TOPRIGHT", -16, -36)
  input:SetHeight(22)
  input:SetAutoFocus(false)
  input:SetFontObject(ChatFontNormal)
  input:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    ns.Safe(Search)
  end)
  input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  -- what the box is for: a magnifier, and a hint that stays until something is typed
  V.glass = f:CreateTexture(nil, "ARTWORK")
  V.glass:SetTexture("Interface\\AddOns\\Blizzcord\\media\\search.tga")
  V.glass:SetSize(13, 13)
  V.glass:SetPoint("TOPLEFT", RX + 8, -41)
  V.hint = ns.FS(f, 11, "faint", "")
  V.hint:SetPoint("LEFT", input, "LEFT", 2, 0)
  V.hint:SetText("Search all saved chat: a word or a name, then press Enter")
  input:HookScript("OnTextChanged", function(self) V.hint:SetShown((self:GetText() or "") == "") end)
  input:SetScript("OnHide", function(self) self:ClearFocus() end)

  V.status = ns.FS(f, 10, "dim", "")
  V.status:SetPoint("TOPLEFT", RX, -64)
  V.status:SetPoint("TOPRIGHT", -150, -64)
  V.status:SetHeight(12)
  V.status:SetWordWrap(false)

  V.back = ns.MiniButton(f, "< Results", 66, 18, function() ns.Safe(ShowResults) end)
  V.back:SetPoint("TOPRIGHT", -10, -61)
  V.back:Hide()
  V.whole = ns.MiniButton(f, "Whole day", 66, 18, function()
    local hit = V.around
    if not hit then return end
    V.only, V.nOnly = { [hit.key] = true }, 1
    GoDay(DayOf(hit.rec.ts))
    Refresh()
  end)
  V.whole:SetPoint("RIGHT", V.back, "LEFT", -4, 0)
  V.whole:Hide()

  local smf = CreateFrame("ScrollingMessageFrame", "BlizzcordArchiveText", f)
  V.smf = smf
  smf:SetPoint("TOPLEFT", RX, -84)
  smf:SetPoint("BOTTOMRIGHT", -10, 10)
  smf:SetFading(false)
  smf:SetMaxLines(MAX_DAY + 100)
  smf:SetFont(ns.FontPath(), cfg.fontSize, "")
  smf:SetShadowOffset(1, -1)
  smf:SetShadowColor(0, 0, 0, 0.9)
  smf:SetJustifyH("LEFT")
  smf:SetIndentedWordWrap(true)
  smf:SetSpacing(2)
  smf:SetHyperlinksEnabled(true)
  smf:EnableMouseWheel(true)
  smf:SetScript("OnMouseWheel", function(self, delta)
    if IsShiftKeyDown() then
      if delta > 0 then self:ScrollToTop() else self:ScrollToBottom() end
    else
      for _ = 1, 3 do
        if delta > 0 then self:ScrollUp() else self:ScrollDown() end
      end
    end
  end)
  smf:SetScript("OnHyperlinkClick", function(_, link, text, button)
    local i = type(link) == "string" and link:match("^bza:(%d+)$")
    if i then
      ns.Safe(ShowAround, tonumber(i))
    else
      ns.LinkClick(link, text, button)
    end
  end)
  smf:SetScript("OnHyperlinkEnter", function(self, link, text)
    if type(link) == "string" and link:find("^bza:") then return end
    ns.LinkEnter(self, link, text)
  end)
  smf:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)

  -- a hidden text, used to measure how tall lines are (see TopAlign)
  V.meas = f:CreateFontString(nil, "OVERLAY")
  V.meas:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  V.meas:SetJustifyH("LEFT")
  V.meas:SetWordWrap(true)
  V.meas:SetAlpha(0)

  f:SetScript("OnHide", function()
    Stop()
    V.smf:Clear()
    V.lines, V.hits, V.index, V.chats = {}, nil, nil, nil
  end)
  if _G.UISpecialFrames then tinsert(UISpecialFrames, "BlizzcordArchiveWindow") end
  ns.ApplyColors()
end

local function Open()
  Build()
  BuildIndex()
  V.today = DayOf(time())
  local day = V.day and V.index[V.day] and V.day or Latest() or V.today
  V.input:SetText("")
  V.frame:Show()
  Info()
  V.year, V.month = tonumber(day:sub(1, 4)), tonumber(day:sub(6, 7))
  V.day = day
  Refresh()
  if V.first then
    ShowDay()
  else
    Buttons("day")
    V.smf:Clear()
    V.smf:AddMessage("Nothing is saved here yet. Chat older than a day moves into the Archive when you log out.", 0.7, 0.7, 0.7)
    Status("The Archive is empty.")
  end
end

ns.ArchiveView = {
  Toggle = function()
    if V.frame and V.frame:IsShown() then
      V.frame:Hide()
    else
      Open()
    end
  end,
  Show = Open,
  IsShown = function() return V.frame ~= nil and V.frame:IsShown() end,
  Refresh = function() if V.frame and V.frame:IsShown() then Refresh() end end,
}
