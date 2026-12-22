-- Blizzcord / Caret
-- The input line's own typing cursor. The game draws one too, but on some setups it does
-- not show once there is text in the line, and without it you cannot see where a click or an
-- arrow key put you. This draws a thin blinking bar where the text cursor is, in the color of
-- the text. Switch it off in the Developer window if you see two cursors.
--
-- Where the cursor is: the text up to it is measured in a hidden line of the same font. When the
-- line has wrapped onto more lines, a second hidden line (the same width, wrapping) says which
-- line the cursor is on and where that line starts.

local _, ns = ...
local cfg = ns.cfg
local floor, min, max = math.floor, math.min, math.max

local BAR_W = 2
local BLINK = 0.53
local EVERY = 0.05                      -- how often the place is looked at while typing

local one, wrap                         -- the two hidden measuring lines
local active                            -- the input line being typed in
local sig, since = "", 0                -- what it looked like last time; when it last moved
local wait = 0
local bars = {}                         -- one bar per input line

local function Measurers(eb)
  if not one then
    one = eb:CreateFontString(nil, "OVERLAY")
    one:SetWordWrap(false)
    one:Hide()
    wrap = eb:CreateFontString(nil, "OVERLAY")
    wrap:SetWordWrap(true)
    wrap:Hide()
  end
  local font, size, flags = eb:GetFont()
  if font then
    one:SetFont(font, size, flags or "")
    wrap:SetFont(font, size, flags or "")
  end
  return one, wrap
end

-- How wide text is, trailing spaces included (a line of text normally leaves them out).
local function Width(fs, s)
  fs:SetText(s .. ".")
  local w = fs:GetStringWidth() or 0
  fs:SetText(".")
  return max(0, w - (fs:GetStringWidth() or 0))
end

local function Bar(eb)
  local b = bars[eb]
  if not b then
    b = eb:CreateTexture(nil, "OVERLAY")
    b:SetTexture("Interface\\Buttons\\WHITE8x8")
    b:Hide()
    bars[eb] = b
  end
  return b
end

-- The line (0 is the first) the cursor is on and how far along that line it is.
local function Where(eb, text, pos, l, r)
  local flat, lines = Measurers(eb)
  local prefix = text:sub(1, pos)
  if not (eb.IsMultiLine and eb:IsMultiLine()) or (ns.W and ns.W.compExtra or 0) == 0 then
    return 0, Width(flat, prefix), flat
  end
  lines:SetWidth(max(40, (eb:GetWidth() or 0) - l - r))
  lines:SetText("Ay")
  local lineH = max(1, lines:GetStringHeight() or 1)
  local function Count(n)
    if n == 0 then return 1 end
    lines:SetText(text:sub(1, n))
    return max(1, floor((lines:GetStringHeight() or lineH) / lineH + 0.5))
  end
  -- A word that does not fit moves down whole, so lines are counted in whole words. (Counting
  -- letters one by one is not steady: half a word may fit where all of it does not.)
  local e = pos
  while e < #text and not text:sub(e + 1, e + 1):find("%s") do e = e + 1 end
  local n = Count(e)
  if n <= 1 then return 0, Width(flat, prefix), flat end
  local starts = {}
  for s in text:gmatch("()%S+") do
    if s <= e then starts[#starts + 1] = s end
  end
  local function WordEnd(s) return select(2, text:find("^%S+", s)) end
  local lo, hi = 1, #starts                    -- the first word that ends on this line
  while lo < hi do
    local mid = floor((lo + hi) / 2)
    if Count(WordEnd(starts[mid])) >= n then hi = mid else lo = mid + 1 end
  end
  local first = starts[lo] or 1
  return n - 1, Width(flat, text:sub(first, pos)), flat
end

local function Place(eb, bar)
  local text = eb:GetText()
  if type(text) ~= "string" or ns.issecret(text) then return false end
  local pos = min(eb.GetCursorPosition and eb:GetCursorPosition() or #text, #text)
  local l, r, t = eb:GetTextInsets()
  local line, x, flat = Where(eb, text, pos, l or 0, r or 0)
  flat:SetText("Ay")
  local h = max(8, floor((flat:GetStringHeight() or 14) + 0.5))
  bar:ClearAllPoints()
  bar:SetPoint("TOPLEFT", eb, "TOPLEFT", (l or 0) + floor(x + 0.5), -((t or 0) + line * h))
  bar:SetSize(BAR_W, h)
  local cr, cg, cb = 1, 1, 1
  if eb.GetTextColor then cr, cg, cb = eb:GetTextColor() end
  bar:SetVertexColor(cr or 1, cg or 1, cb or 1, 1)
  return true
end

-- What else decides where the bar goes and how it looks. A new header ("Tell Name:" after
-- "Guild:") moves the start of the text and changes its color while the text stays the same.
local function Look(eb)
  local l, r, t = eb:GetTextInsets()
  local cr, cg, cb
  if eb.GetTextColor then cr, cg, cb = eb:GetTextColor() end
  local _, size = eb:GetFont()
  return table.concat({ tostring(l), tostring(r), tostring(t), tostring(cr), tostring(cg), tostring(cb), tostring(size) }, ",")
end

local function Update(eb)
  local bar = Bar(eb)
  if cfg.ownCaret == false or not eb:HasFocus() then bar:Hide(); return end
  local text = eb:GetText()
  if type(text) ~= "string" or ns.issecret(text) then bar:Hide(); return end
  local now = (eb.GetCursorPosition and eb:GetCursorPosition() or #text) .. "\0" .. (eb:GetWidth() or 0) .. "\0" .. Look(eb) .. "\0" .. text
  if now ~= sig then
    sig, since = now, GetTime()                 -- it moved: show it solid again
    if not Place(eb, bar) then bar:Hide(); return end
  end
  bar:SetShown(((GetTime() - since) % (BLINK * 2)) < BLINK)
end

function ns.CaretBar(eb) return bars[eb] end

local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function(_, dt)
  if not active then return end
  wait = wait + (dt or 0)
  if wait < EVERY then return end
  wait = 0
  ns.Safe(Update, active)
end)

local function Hook(eb)
  if eb.bzCaret or not eb.HookScript then return end
  eb.bzCaret = true
  eb:HookScript("OnEditFocusGained", function(self) active, sig = self, "" end)
  eb:HookScript("OnEditFocusLost", function(self)
    if active == self then active = nil end
    local bar = bars[self]
    if bar then bar:Hide() end
  end)
  if eb:HasFocus() then active = eb end
end

local function HookAll()
  for i = 1, (_G.NUM_CHAT_WINDOWS or 10) do
    local eb = _G["ChatFrame" .. i .. "EditBox"]
    if eb then ns.Safe(Hook, eb) end
  end
end

local ear = CreateFrame("Frame")
ear:RegisterEvent("PLAYER_ENTERING_WORLD")
ear:SetScript("OnEvent", function()
  HookAll()
  C_Timer.After(2, HookAll)                      -- a window opened since
end)
