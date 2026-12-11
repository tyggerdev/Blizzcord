-- Blizzcord / Search
-- Looks through the saved history: every line, not just what the window holds.
-- Click the date on a result to read the chat around it. It lives in a drawer that
-- rolls out beside the window (Window.lua places and rolls it).

local _, ns = ...
local cfg = ns.cfg
local format, max = string.format, math.max

local LIMIT = 200         -- the newest matches are listed
local AROUND = 20         -- lines shown before and after a chosen one
local PER_FRAME = 25      -- saved blocks read per frame, so the game never stalls
local HINT = "Type a word or name, then press Enter."

local S = {}

local function Stamp(ts)
  local day = date("%Y", ts) == date("%Y") and date("%b %d", ts) or date("%b %d %Y", ts)
  return day .. " " .. ns.TimeStr(ts)
end

-- A conversation's name and colour, whether or not it is open now.
local function Source(key)
  local _, label, color = ns.SourceInfo(key)
  local saved = ns.Arch().convs[key]
  if not ns.convs[key] and saved and saved.label then label = saved.label end
  return label, ns.RGB2Hex(color[1], color[2], color[3])
end

-- "Name: what they said", with the words you searched for in gold. Returns text, r, g, b.
local function Said(rec, th)
  local text = rec.text
  for _, w in ipairs(S.words) do text = ns.GoldName(text, w, th.gold) end
  if rec.kind == "speech" then
    local who = format("|cff%s%s|r", ns.ClassHex(rec.class) or th.dim, rec.author or "")
    return who .. ": " .. text, ns.H(th.text)
  end
  return text, rec.r, rec.g, rec.b
end

local function Status(text)
  S.status:SetText(text)
end

-- What is listed, kept as plain text for the Copy button.
local function Keep(line)
  line = ns.StripEscapes(line):gsub("|cn.-:", ""):gsub("|K.-|k", "?"):gsub("|n", "\n")
  S.lines[#S.lines + 1] = line
end

-- the title row holds "All chats" over the results, "< Results" while reading around one
local function Reading(around)
  S.back:SetShown(around)
  S.scope:SetShown(not around)
end

local function ShowResults()
  local th = ns.Theme()
  local smf = S.smf
  smf:Clear()
  Reading(false)
  S.lines = {}
  for i, hit in ipairs(S.hits) do
    local label, hex = Source(hit.key)
    local text, r, g, b = Said(hit.rec, th)
    local line = format("|cff%s|Hbzf:%d|h%s|h|r |cff%s[%s]|r %s", th.accent, i, Stamp(hit.rec.ts), hex, label, text)
    smf:AddMessage(line, r, g, b)
    Keep(line)
  end
  smf:ScrollToBottom()
  if #S.hits == 0 then
    Status("Nothing found.")
  elseif S.more then
    Status(format("Newest %d. Add a word to narrow it.", #S.hits))
  else
    Status(format("%d %s. Click a date for more.", #S.hits, #S.hits == 1 and "match" or "matches"))
  end
end

local function ShowAround(i)
  local hit = S.hits[i]
  if not hit then return end
  local th = ns.Theme()
  local smf = S.smf
  local list, at = ns.SearchAround(hit.saved, hit.line, AROUND)
  smf:Clear()
  S.lines = { "[" .. (Source(hit.key)) .. "]" }
  local day, mark
  for j, rec in ipairs(list) do
    local d = date("%Y%m%d", rec.ts)
    if d ~= day then
      day = d
      local heading = format("|cff%s----  %s  ----|r", th.faint, date("%A, %B %d %Y", rec.ts))
      smf:AddMessage(heading, 1, 1, 1)
      Keep(heading)
    end
    local text, r, g, b = Said(rec, th)
    local here = j == at and format("|cff%s>>|r ", th.gold) or ""
    local line = format("|cff%s%s|r %s", th.faint, ns.TimeStr(rec.ts), text)
    smf:AddMessage(here .. line, r, g, b)
    Keep(line)
    if j == at then mark = smf:GetNumMessages() end
  end
  smf:ScrollToBottom()
  if mark then smf:SetScrollOffset(max(0, smf:GetNumMessages() - mark - 5)) end
  Reading(true)
  Status((Source(hit.key)) .. ", " .. Stamp(hit.rec.ts))
end

local function Work()
  if not S.job.Step(PER_FRAME) then return end
  S.frame:SetScript("OnUpdate", nil)
  S.hits, S.more = S.job.Results()
  S.job = nil
  ShowResults()
end

local function Run()
  local only
  if S.thisOnly then
    only = {}
    for key in pairs(ns.W.selected) do only[key] = true end
  end
  S.frame:SetScript("OnUpdate", nil)
  S.smf:Clear()
  Reading(false)
  S.hits, S.lines = {}, {}
  S.job = ns.SearchStart(S.input:GetText(), only, LIMIT)
  if not S.job then return Status(HINT) end
  S.words = S.job.words
  Status("Searching...")
  -- one error stops the search rather than repeating every frame
  S.frame:SetScript("OnUpdate", function(self)
    if not ns.Safe(Work) then self:SetScript("OnUpdate", nil) end
  end)
end

-- Built into the drawer's body. Its width is set by the window, so text doesn't reflow
-- while the drawer rolls.
function ns.BuildSearchPane(f)
  S.frame = f

  local title = ns.FS(f, 9, "faint", "")
  title:SetPoint("TOPLEFT", 8, -8)
  title:SetText("SEARCH")

  S.scope = ns.MiniButton(f, "All chats", 66, 18, function()
    S.thisOnly = not S.thisOnly
    S.scope.fs:SetText(S.thisOnly and "This chat" or "All chats")
    Run()
  end, "Search every chat, or only the one you are reading")
  S.scope:SetPoint("TOPRIGHT", -4, -3)
  S.back = ns.MiniButton(f, "< Results", 66, 18, ShowResults)
  S.back:SetPoint("TOPRIGHT", -4, -3)
  S.back:Hide()

  S.lines = {}
  -- the same icon as the title bar's copy button
  local copy = ns.MiniButton(f, "", 20, 18, function()
    if #S.lines == 0 then return Status("Search first, then copy.") end
    ns.ShowCopyText("Copy search", table.concat(S.lines, "\n"))
  end, "Copy what is listed here")
  S.copy = copy
  copy:SetPoint("TOPRIGHT", -74, -3)
  local icon = copy:CreateTexture(nil, "ARTWORK")
  S.copyIcon = icon
  icon:SetSize(12, 12)
  icon:SetPoint("CENTER")
  icon:SetTexture("Interface\\AddOns\\Blizzcord\\media\\copy.tga")
  icon:SetVertexColor(ns.H(ns.Theme().dim))
  copy:HookScript("OnEnter", function() icon:SetVertexColor(ns.H(ns.Theme().text)) end)
  copy:HookScript("OnLeave", function() icon:SetVertexColor(ns.H(ns.Theme().dim)) end)

  local boxBg = f:CreateTexture(nil, "BACKGROUND", nil, 3)
  boxBg:SetPoint("TOPLEFT", 6, -24)
  boxBg:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -6, -44)
  ns.RegTex(boxBg, "inbg")
  local input = CreateFrame("EditBox", nil, f)
  S.input = input
  input:SetPoint("TOPLEFT", 12, -24)
  input:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -12, -44)
  input:SetAutoFocus(false)
  input:SetFontObject(ChatFontNormal)
  input:SetScript("OnEnterPressed", function() ns.Safe(Run) end)
  input:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    ns.SetSearchShown(false)
  end)
  input:SetScript("OnHide", function(self) self:ClearFocus() end)      -- never keep the keyboard unseen

  S.status = ns.FS(f, 10, "dim", "")
  S.status:SetPoint("TOPLEFT", 8, -49)
  S.status:SetPoint("TOPRIGHT", -8, -49)
  S.status:SetHeight(12)
  S.status:SetWordWrap(false)
  Status(HINT)

  local smf = CreateFrame("ScrollingMessageFrame", "BlizzcordSearchResults", f)
  S.smf = smf
  smf:SetPoint("TOPLEFT", 8, -65)
  smf:SetPoint("BOTTOMRIGHT", -8, 6)
  smf:SetFading(false)
  smf:SetMaxLines(500)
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
    local i = type(link) == "string" and link:match("^bzf:(%d+)$")
    if i then
      ns.Safe(ShowAround, tonumber(i))
    else
      ns.LinkClick(link, text, button)
    end
  end)
  smf:SetScript("OnHyperlinkEnter", function(self, link, text)
    if type(link) == "string" and link:find("^bzf:") then return end
    ns.LinkEnter(self, link, text)
  end)
  smf:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
end

-- The drawer is opening, or the theme changed: follow the chat's font and colours.
function ns.SearchRefresh()
  if not S.smf then return end
  S.smf:SetFont(ns.FontPath(), cfg.fontSize, "")
  S.copyIcon:SetVertexColor(ns.H(ns.Theme().dim))
end

function ns.SearchFor(words)
  S.input:SetText(words)
  Run()
end

function ns.SearchFocus()
  S.input:SetFocus()
  S.input:HighlightText()
end

function ns.SearchBlur()
  if S.input then S.input:ClearFocus() end
end

