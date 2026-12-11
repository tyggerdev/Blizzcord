-- Blizzcord / Settings
-- The gear button's panel: tabs, with toggles, selectors, segmented buttons and
-- sliders, coloured from the active theme. Every change applies live.

local _, ns = ...
local cfg = ns.cfg
local H = ns.Hex2RGB
local floor, max, min = math.floor, math.max, math.min

local BLANK = "Interface\\Buttons\\WHITE8X8"
local MEDIA = "Interface\\AddOns\\Blizzcord\\media\\"
local PANEL_W, PANEL_H = 300, 378      -- one size for every tab
local INNER_W = PANEL_W - 24
local TOP = 54                -- title bar + tab bar

local TABS = {
  { "look", "Look" }, { "chat", "Chat" }, { "window", "Window" }, { "channels", "Channels" }, { "feeds", "Feeds" },
  { "alerts", "Alerts" }, { "instance", "Instance" },
}

local S = { refreshers = {}, built = false, pages = {}, tabs = {} }

local function RegTex(t, role) return ns.RegTex(t, role) end
local function FS(parent, size, role, flags) return ns.FS(parent, size, role, flags) end

local function Refresh()
  for _, fn in ipairs(S.refreshers) do fn() end
end
ns.RefreshSettings = function() if S.built then Refresh() end end

local function OnRefresh(fn)
  S.refreshers[#S.refreshers + 1] = fn
end

local function Tooltip(frame, title, text)
  frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    if text then GameTooltip:AddLine(text, 0.7, 0.7, 0.7, true) end
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- ---------------------------------------------------------------------------
-- Widgets (each registers a refresher that re-reads the current value)
-- ---------------------------------------------------------------------------
local function Label(parent, text, y)
  local fs = FS(parent, 11, "dim", "")
  fs:SetPoint("TOPLEFT", 12, -y)
  fs:SetText(text)
  return fs
end

local function Hint(parent, text, y)
  local fs = FS(parent, 10, "faint", "")
  fs:SetPoint("TOPLEFT", 12, -y)
  fs:SetWidth(INNER_W)
  fs:SetText(text)
  return fs
end

-- options = { {label, value}, ... }
local function Segment(parent, y, options, getter, setter, x, width)
  x, width = x or 12, width or INNER_W
  local n = #options
  local gap = 2
  local w = (width - gap * (n - 1)) / n
  local buttons = {}
  for i, opt in ipairs(options) do
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 19)
    b:SetPoint("TOPLEFT", x + (i - 1) * (w + gap), -y)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.fs = FS(b, 11, "dim", "")
    b.fs:SetPoint("CENTER")
    b.fs:SetJustifyH("CENTER")
    b.fs:SetText(opt[1])
    b:SetScript("OnClick", function()
      setter(opt[2])
      Refresh()
    end)
    buttons[i] = b
  end
  OnRefresh(function()
    local th = ns.Theme()
    local cur = getter()
    for i, opt in ipairs(options) do
      local b = buttons[i]
      if cur == opt[2] then
        b.bg:SetColorTexture(unpack(th.activebg))
        b.fs:SetTextColor(H(th.text))
      else
        b.bg:SetColorTexture(unpack(th.inbg))
        b.fs:SetTextColor(H(th.dim))
      end
    end
  end)
end

-- A row of push buttons: options = { {label, value}, ... }, onClick(value)
local function Buttons(parent, y, options, onClick)
  local gap = 4
  local w = (INNER_W - gap * (#options - 1)) / #options
  for i, opt in ipairs(options) do
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 20)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * (w + gap), -y)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.fs = FS(b, 11, "text", "")
    b.fs:SetPoint("CENTER")
    b.fs:SetJustifyH("CENTER")
    b.fs:SetText(opt[1])
    b:SetScript("OnClick", function() onClick(opt[2]) end)
    b:SetScript("OnEnter", function(self) self.bg:SetColorTexture(unpack(ns.Theme().activebg)) end)
    b:SetScript("OnLeave", function(self) self.bg:SetColorTexture(unpack(ns.Theme().inbg)) end)
    OnRefresh(function() b.bg:SetColorTexture(unpack(ns.Theme().inbg)) end)
  end
end

-- An on/off switch: a pill with a knob that sits left (off) or right (on).
local function Switch(parent)
  local s = CreateFrame("Frame", nil, parent)
  s:SetSize(28, 14)
  s.track = s:CreateTexture(nil, "ARTWORK")
  s.track:SetAllPoints()
  s.track:SetTexture(MEDIA .. "pill.tga")
  s.knob = s:CreateTexture(nil, "OVERLAY")
  s.knob:SetTexture(MEDIA .. "dot.tga")
  s.knob:SetSize(10, 10)
  function s:Set(on)
    local th = ns.Theme()
    self.track:SetVertexColor(H(on and th.accent or th.faint))
    self.knob:SetVertexColor(H(on and th.onAccent or "FFFFFF"))   -- stays visible on a white accent
    self.knob:ClearAllPoints()
    self.knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
  end
  return s
end

local function Toggle(parent, y, text, getter, setter, tip)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(INNER_W, 20)
  b:SetPoint("TOPLEFT", 12, -y)
  b.fs = FS(b, 12, "text", "")
  b.fs:SetPoint("LEFT")
  b.fs:SetText(text)
  local sw = Switch(b)
  sw:SetPoint("RIGHT")
  b:SetScript("OnClick", function()
    setter(not getter())
    Refresh()
  end)
  if tip then Tooltip(b, text, tip) end
  OnRefresh(function() sw:Set(getter() and true or false) end)
end

-- "<  value  >" for long lists (fonts)
local function Selector(parent, y, text, listFn, getter, setter)
  local lab = FS(parent, 12, "text", "")
  lab:SetPoint("TOPLEFT", 12, -(y + 4))
  lab:SetText(text)
  local value
  local function step(d)
    local list = listFn()
    local at = 1
    for i, item in ipairs(list) do
      if item[1] == getter() then at = i end
    end
    at = (at - 1 + d) % #list + 1
    setter(list[at][1])
    Refresh()
  end
  local next_ = ns.MiniButton(parent, ">", 20, 19, function() step(1) end)
  next_:SetPoint("TOPRIGHT", -12, -y)
  value = FS(parent, 11, "text", "")
  value:SetPoint("RIGHT", next_, "LEFT", -2, 0)
  value:SetWidth(130)
  value:SetHeight(14)
  value:SetWordWrap(false)
  value:SetJustifyH("CENTER")
  local prev = ns.MiniButton(parent, "<", 20, 19, function() step(-1) end)
  prev:SetPoint("RIGHT", value, "LEFT", -2, 0)
  OnRefresh(function() value:SetText(getter()) end)
end

-- fmt(value) -> text shown at the right of the label
local function Slider(parent, y, text, lo, hi, step, getter, setter, fmt, onRelease)
  Label(parent, text, y)
  local val = FS(parent, 11, "text", "")
  val:SetPoint("TOPRIGHT", -12, -y)
  val:SetJustifyH("RIGHT")

  local s = CreateFrame("Slider", nil, parent)
  s:SetPoint("TOPLEFT", 12, -(y + 16))
  s:SetSize(INNER_W, 14)
  s:SetOrientation("HORIZONTAL")
  s:SetMinMaxValues(lo, hi)
  s:SetValueStep(step)
  s:SetObeyStepOnDrag(true)
  s.track = s:CreateTexture(nil, "BACKGROUND")
  s.track:SetPoint("LEFT")
  s.track:SetPoint("RIGHT")
  s.track:SetHeight(4)
  RegTex(s.track, "inbg")
  s:SetThumbTexture(BLANK)
  s.thumb = s:GetThumbTexture()
  s.thumb:SetSize(8, 14)

  local updating = false
  s:SetScript("OnValueChanged", function(self, value)
    val:SetText(fmt(value))
    if updating then return end
    setter(value)
  end)
  if onRelease then
    s:SetScript("OnMouseUp", function() onRelease() end)
  end
  OnRefresh(function()
    local th = ns.Theme()
    s.thumb:SetColorTexture(H(th.accent))
    updating = true
    local v = getter()
    s:SetValue(v)
    val:SetText(fmt(v))
    updating = false
  end)
end

local function Redraw()
  ns.RenderAll()
  if ns.W.membersShown then ns.RefreshMembers() end
end

-- ---------------------------------------------------------------------------
-- Theme preview: a small picture of the chat window in a theme's colours, shown
-- beside the settings while the mouse is on that theme. Drawn from the theme table,
-- so a new theme needs nothing here.
-- ---------------------------------------------------------------------------
local PREV_W, PREV_H = 250, 180
local CAP_H, HEAD_H, COMP_H, RAIL_W = 22, 20, 24, 72

local function NewPreview(parent)
  local f = CreateFrame("Frame", "BlizzcordThemePreview", parent)
  f:SetFrameStrata("TOOLTIP")
  f:SetSize(PREV_W, PREV_H)
  f:SetClampedToScreen(true)
  f:Hide()
  local tex, texts = {}, {}

  local function Box(name, layer, sub, left, top, width, height)
    local t = f:CreateTexture(nil, layer, nil, sub)
    t:SetPoint("TOPLEFT", left, -top)
    t:SetSize(width, height)
    tex[name] = t
  end
  -- `width` keeps a wide chat font inside its part of the picture
  local function Text(name, size, left, top, width)
    local fs = f:CreateFontString(nil, "OVERLAY")
    fs:SetPoint("TOPLEFT", left, -top)
    fs:SetJustifyH("LEFT")
    fs:SetWidth(width)
    fs:SetHeight(size + 2)
    fs:SetWordWrap(false)
    texts[name] = { fs = fs, size = size }
  end

  local winH = PREV_H - CAP_H
  local bodyTop, compTop = CAP_H + HEAD_H, PREV_H - COMP_H
  local bodyH = compTop - bodyTop

  -- caption: its own dark strip, so the name reads the same for every theme
  Box("cap", "BACKGROUND", 0, 0, 0, PREV_W, CAP_H)
  Text("name", 12, 8, 5, 140)
  Text("hint", 10, 150, 6, PREV_W - 158)

  Box("win", "BACKGROUND", 0, 0, CAP_H, PREV_W, winH)
  local washTop, washBottom = ns.MakeWash(f, 1)
  for _, t in ipairs({ washTop, washBottom }) do
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", 0, -CAP_H)
    t:SetSize(PREV_W, winH)
  end
  Box("head", "BACKGROUND", 2, 0, CAP_H, PREV_W, HEAD_H)
  Box("rail", "BACKGROUND", 2, 0, bodyTop, RAIL_W, bodyH)
  Box("comp", "BACKGROUND", 2, 0, compTop, PREV_W, COMP_H)
  Box("input", "BACKGROUND", 3, 6, compTop + 4, PREV_W - 12, COMP_H - 8)
  Box("active", "BACKGROUND", 4, 0, bodyTop + 18, RAIL_W, 16)
  Box("bar", "ARTWORK", 0, 0, bodyTop + 18, 2, 16)
  Box("headSep", "BORDER", 0, 0, bodyTop, PREV_W, 1)
  Box("railSep", "BORDER", 0, RAIL_W, bodyTop, 1, bodyH)
  Box("compSep", "BORDER", 0, 0, compTop, PREV_W, 1)
  Box("edgeTop", "BORDER", 1, 0, CAP_H, PREV_W, 1)
  Box("edgeBottom", "BORDER", 1, 0, PREV_H - 1, PREV_W, 1)
  Box("edgeLeft", "BORDER", 1, 0, CAP_H, 1, winH)
  Box("edgeRight", "BORDER", 1, PREV_W - 1, CAP_H, 1, winH)
  Box("jump", "ARTWORK", 0, PREV_W - 90, compTop - 18, 84, 14)

  local railText, chatText = RAIL_W - 8, PREV_W - RAIL_W - 9
  Text("title", 12, 8, CAP_H + 4, 50)
  Text("topic", 10, 60, CAP_H + 6, 150)
  Text("group1", 8, 7, bodyTop + 7, railText)
  Text("row1", 11, 7, bodyTop + 20, railText)
  Text("row2", 11, 7, bodyTop + 36, railText)
  Text("group2", 8, 7, bodyTop + 57, railText)
  Text("row3", 11, 7, bodyTop + 69, railText)
  for i = 1, 6 do Text("line" .. i, 11, RAIL_W + 7, bodyTop + 5 + (i - 1) * 15, chatText) end
  Text("jumpText", 9, PREV_W - 90, compTop - 16, 84)
  texts.jumpText.fs:SetJustifyH("CENTER")
  Text("placeholder", 11, 14, compTop + 7, PREV_W - 28)

  function f:Paint(key)
    local th = ns.THEMES[key]
    local ba = (cfg.bgAlpha >= 0) and cfg.bgAlpha or th.bga
    local font = ns.FontPath()
    local function Fill(name, hex, a)
      local r, g, b = H(hex)
      tex[name]:SetColorTexture(r, g, b, a)
    end
    local function Raw(name, rgba) tex[name]:SetColorTexture(unpack(rgba)) end
    local function Write(name, hex, text)
      local t = texts[name]
      t.fs:SetFont(font, t.size, "")
      t.fs:SetTextColor(H(hex))
      t.fs:SetText(text)
    end
    local function Chat(ctype, fallback)
      local info = _G.ChatTypeInfo and _G.ChatTypeInfo[ctype]
      return info and ns.RGB2Hex(info.r, info.g, info.b) or fallback
    end

    Fill("cap", "101114", 0.97)
    Write("name", "FFFFFF", th.label)
    Write("hint", "9A9EA6", cfg.theme == key and "In use" or "Click to use")

    Fill("win", th.win, ba)
    ns.TintWash(washTop, washBottom, th, ba)
    Fill("head", th.head, ns.SectionAlpha(ba, th.hk))
    Fill("rail", th.rail, ns.SectionAlpha(ba, th.rk))
    Fill("comp", th.head, ns.SectionAlpha(ba, th.ck))
    Raw("input", th.inbg)
    Raw("active", th.activebg)
    local guild, whisper = Chat("GUILD", "40ff40"), Chat("WHISPER", "ff80ff")
    Fill("bar", guild, 1)
    for _, name in ipairs({ "headSep", "railSep", "compSep" }) do Raw(name, th.sep) end
    for _, name in ipairs({ "edgeTop", "edgeBottom", "edgeLeft", "edgeRight" }) do Raw(name, th.border) end
    Fill("jump", th.accent, 0.9)

    Write("title", th.text, "Guild")
    Write("topic", th.dim, "Guild chat")
    Write("group1", th.faint, "SOCIAL")
    Write("row1", guild, "G  Guild")
    Write("row2", th.dim, "|cff" .. guild .. "O|r  Officers")
    Write("group2", th.faint, "WHISPERS")
    Write("row3", th.dim, "|cff" .. whisper .. "@|r  Vexa")

    local function Who(class, time, name)
      local icon = cfg.showIcon and ns.ClassIcon(class, 12, th) or ""
      if icon ~= "" then icon = icon .. " " end
      return icon .. "|cff" .. th.faint .. time .. "|r |cff" .. (ns.ClassHex(class) or th.text) .. name .. "|r"
    end
    Write("line1", th.text, Who("SHAMAN", "8:04", "Ragnok"))
    Write("line2", th.text, "   Raid at 8, bring flasks")
    Write("line3", th.text, Who("ROGUE", "8:05", "Vexa"))
    Write("line4", th.text, "   |cff" .. th.gold .. "Aria|r, you coming?")
    Write("line5", th.text, Who("DRUID", "8:06", "Aria"))
    Write("line6", whisper, "   wouldn't miss it")
    Write("jumpText", th.onAccent, "Jump to present")
    Write("placeholder", th.faint, "Press Enter to chat")
    self.key = key
  end

  return f
end

-- Beside the settings panel, on the side away from the middle of the screen's near edge.
local function ShowPreview(f, key, near)
  f:Paint(key)
  f:ClearAllPoints()
  local cx = S.panel:GetCenter()
  if cx and cx < UIParent:GetWidth() / 2 then
    f:SetPoint("TOPLEFT", near, "TOPLEFT", S.panel:GetRight() - near:GetLeft() + 6, 0)
  else
    f:SetPoint("TOPRIGHT", near, "TOPLEFT", S.panel:GetLeft() - near:GetLeft() - 6, 0)
  end
  f:Show()
end

-- The themes, four to a row, each with a dot of its accent colour. Returns the height used.
local function ThemePicker(parent, y)
  local cols, gap, rowH = 4, 2, 21
  local w = (INNER_W - gap * (cols - 1)) / cols
  local preview = NewPreview(parent)
  for i, key in ipairs(ns.THEME_ORDER) do
    local theme = ns.THEMES[key]
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 19)
    b:SetPoint("TOPLEFT", 12 + ((i - 1) % cols) * (w + gap), -(y + floor((i - 1) / cols) * rowH))
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.dot = b:CreateTexture(nil, "ARTWORK")
    b.dot:SetTexture(MEDIA .. "dot.tga")
    b.dot:SetSize(8, 8)
    b.dot:SetPoint("LEFT", 5, 0)
    b.dot:SetVertexColor(H(theme.accent))
    b.fs = FS(b, 11, "dim", "")
    b.fs:SetPoint("LEFT", 17, 0)
    b.fs:SetWidth(w - 19)
    b.fs:SetHeight(14)
    b.fs:SetWordWrap(false)
    b.fs:SetText(theme.label)
    b.theme = key
    b:SetScript("OnClick", function()
      ns.Set("theme", key)
      ns.ApplyTheme()
      Refresh()
      if preview:IsShown() then preview:Paint(key) end
    end)
    b:SetScript("OnEnter", function(self) ShowPreview(preview, key, self) end)
    b:SetScript("OnLeave", function() preview:Hide() end)
    OnRefresh(function()
      local th = ns.Theme()
      local on = cfg.theme == key
      b.bg:SetColorTexture(unpack(on and th.activebg or th.inbg))
      b.fs:SetTextColor(H(on and th.text or th.dim))
    end)
  end
  return math.ceil(#ns.THEME_ORDER / cols) * rowH
end

-- ---------------------------------------------------------------------------
-- Pages
-- ---------------------------------------------------------------------------
local PAGES = {}

function PAGES.look(p)
  local y = 6
  Label(p, "Theme  (point at one to preview it)", y)
  y = y + 15 + ThemePicker(p, y + 15) + 8

  Label(p, "Class icon style", y)
  Segment(p, y + 15, { { "Theme", "auto" }, { "Modern", "modern" }, { "Midnight", "midnight" } },
    function() return cfg.iconStyle end,
    function(v) ns.Set("iconStyle", v); ns.ApplyTheme() end)
  y = y + 48

  Selector(p, y, "Chat font", ns.FontList, function() return cfg.font end, function(v)
    ns.Set("font", v)
    ns.ApplyFont()
    Redraw()
  end)
  y = y + 32

  Slider(p, y, "Text size", 10, 20, 1,
    function() return cfg.fontSize end,
    function(v)
      ns.Set("fontSize", floor(v + 0.5))
      ns.ApplyFont()
    end,
    function(v) return floor(v + 0.5) .. " px" end,
    function() ns.RenderAll() end)
  y = y + 42

  Toggle(p, y, "Use the theme's background opacity", function() return cfg.bgAlpha < 0 end, function(v)
    ns.Set("bgAlpha", v and -1 or ns.Theme().bga)
    ns.ApplyColors()
  end)
  y = y + 26
  Slider(p, y, "Background opacity", 0, 100, 5,
    function() return floor((cfg.bgAlpha >= 0 and cfg.bgAlpha or ns.Theme().bga) * 100 + 0.5) end,
    function(v)
      ns.Set("bgAlpha", v / 100)
      ns.ApplyColors()
      Refresh()
    end,
    function(v) return floor(v + 0.5) .. "%" end)
end

function PAGES.chat(p)
  local y = 6
  Label(p, "Message layout", y)
  Segment(p, y + 15, { { "Grouped", "grouped" }, { "One line", "line" } },
    function() return cfg.layout end,
    function(v) ns.Set("layout", v); ns.RenderAll() end)
  y = y + 46

  Label(p, "Separate speakers with", y)
  Segment(p, y + 15, { { "Off", "none" }, { "Divider", "line" }, { "Gap", "gap" }, { "By name", "name" }, { "Side bar", "bar" } },
    function() return cfg.separator end,
    function(v) ns.Set("separator", v); ns.RenderAll() end)
  y = y + 50

  Toggle(p, y, "Show class icon", function() return cfg.showIcon end,
    function(v) ns.Set("showIcon", v); Redraw() end)
  y = y + 22
  Toggle(p, y, "Show level", function() return cfg.showLevel end,
    function(v) ns.Set("showLevel", v); Redraw() end)
  y = y + 22
  if ns.IS_FOREVER then
    Toggle(p, y, "First names only in the left pane", function() return cfg.firstNames end,
      function(v) ns.Set("firstNames", v); ns.RefreshRail() end,
      "Lists whispers by first name. Off shows both names. The chat always shows both.")
    y = y + 22
  end
  Toggle(p, y, "Up arrow recalls entries", function() return cfg.recall end,
    function(v) ns.SetRecall(v) end,
    "Up and Down in the input line step through your messages and / commands (use Alt+Up for /cast, /target and other protected commands). While typing, the arrow keys then work on the text instead of moving your character.")
  y = y + 22
  Toggle(p, y, "Message reactions", function() return cfg.reactions end,
    function(v) ns.Set("reactions", v); ns.RenderAll() end,
    "Hover a message to react to it. Only people using Blizzcord see reactions, and nothing is posted in chat. Works in guild, group, whispers and custom channels, not in Say or the public channels.")
  y = y + 22
  Hint(p, "Time follows the game's chat timestamp and clock settings.", y)
  y = y + 24

  -- sample chat and a pretend instance (the same as /blizzcord test <kind>)
  local function Test(kind) ns.Safe(ns.RunTest, kind) end
  Label(p, "Test", y)
  Buttons(p, y + 15, {
    { "Whisper", "whisper" }, { "Party", "party" }, { "Raid", "raid" }, { "All chat", "" },
  }, Test)
  Buttons(p, y + 39, { { "Enter instance", "enter" }, { "Leave instance", "leave" } }, Test)
  Hint(p, "Samples aren't saved. Don't send messages from a test row.", y + 64)
end

local function Divider(parent, y)
  local line = parent:CreateTexture(nil, "BORDER")
  line:SetPoint("TOPLEFT", 12, -y)
  line:SetPoint("TOPRIGHT", -12, -y)
  line:SetHeight(1)
  RegTex(line, "sep")
end

-- Chips: small on / off boxes with a dot, three to a row.
local CHIP_COLS, CHIP_ROW, CHIP_GAP = 3, 21, 2
local CHIP_W = (INNER_W - CHIP_GAP * (CHIP_COLS - 1)) / CHIP_COLS

local function Chip(parent, i, y)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(CHIP_W, 19)
  b:SetPoint("TOPLEFT", 12 + ((i - 1) % CHIP_COLS) * (CHIP_W + CHIP_GAP), -(y + floor((i - 1) / CHIP_COLS) * CHIP_ROW))
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.dot = b:CreateTexture(nil, "ARTWORK")
  b.dot:SetSize(7, 7)
  b.dot:SetPoint("LEFT", 5, 0)
  b.fs = FS(b, 11, "dim", "")
  b.fs:SetPoint("LEFT", 16, 0)
  b.fs:SetWidth(CHIP_W - 18)
  b.fs:SetHeight(14)
  b.fs:SetWordWrap(false)
  return b
end

local function PaintChip(b, label, picked)
  local th = ns.Theme()
  b.bg:SetColorTexture(unpack(picked and th.activebg or th.inbg))
  b.dot:SetTexture(MEDIA .. (picked and "dot.tga" or "ring.tga"))
  b.dot:SetVertexColor(H(picked and th.accent or th.faint))
  b.fs:SetText(label)
  b.fs:SetTextColor(H(picked and th.text or th.dim))
end

-- What a drawer shows: a chip for each, while `shown()` is true. The panel keeps its
-- size, so a very long list scrolls (the wheel works anywhere on the page).
-- `which` is the setting the picks are kept in; `title()` is the line above them.
local function FeedChips(page, parent, y, which, shown, title)
  local label = Label(parent, "", y)
  local first = y + 16
  local rows = floor((PANEL_H - TOP - first - 4) / CHIP_ROW)
  local chips, offset = {}, 0

  local function Fill()
    local on = shown() and true or false
    local choices = on and ns.TopDrawerChoices(cfg[which]) or {}
    local hidden = max(0, math.ceil(#choices / CHIP_COLS) - rows)
    offset = max(0, min(offset, hidden))
    label:SetShown(on)
    label:SetText(title() .. (hidden > 0 and " (scroll for more)" or ""))
    local count = max(0, min(#choices - offset * CHIP_COLS, rows * CHIP_COLS))
    for i = 1, count do
      local choice = choices[offset * CHIP_COLS + i]
      local b = chips[i]
      if not b then
        b = Chip(parent, i, first)
        b:SetScript("OnClick", function(self)
          if self.key then
            ns.SetTopDrawerChoice(self.key, not cfg[which][self.key], which)
            Refresh()
          end
        end)
        chips[i] = b
      end
      b.key = choice.key
      PaintChip(b, choice.label, cfg[which][choice.key] and true or false)
      b:Show()
    end
    for i = count + 1, #chips do chips[i]:Hide() end
  end

  page:EnableMouseWheel(true)
  page:SetScript("OnMouseWheel", function(_, delta)
    offset = offset - delta
    Fill()
  end)
  OnRefresh(Fill)
end

function PAGES.window(p)
  local y = 4
  Toggle(p, y, "Lock position and size", function() return cfg.locked end,
    function(v) ns.Set("locked", v); ns.ApplyLock() end)
  y = y + 24
  Toggle(p, y, "Fade when idle", function() return cfg.fade end, function(v) ns.Set("fade", v) end)
  y = y + 22
  Toggle(p, y, "Collapse channel list when idle", function() return cfg.idleCollapse end,
    function(v) ns.Set("idleCollapse", v) end)
  y = y + 26
  Slider(p, y, "Opacity while idle", 0, 100, 5,
    function() return floor((cfg.idleAlpha or 0) * 100 + 0.5) end,
    function(v) ns.SetIdleAlpha(v / 100) end,
    function(v) return v == 0 and "text only" or (floor(v + 0.5) .. "%") end)
  y = y + 36
  Slider(p, y, "Idle after", 2, 60, 1,
    function() return cfg.fadeDelay end,
    function(v) ns.Set("fadeDelay", floor(v + 0.5)) end,
    function(v) return floor(v + 0.5) .. " s" end)
  y = y + 36

  Divider(p, y)
  y = y + 4
  Toggle(p, y, "Top drawer", function() return cfg.topDrawer end,
    function(v) ns.SetTopDrawerEnabled(v) end,
    "A drawer that rolls up from the title bar, to keep an eye on other chat. Open it with the arrow on top of the window and drag its top edge to resize it. What it shows while open counts as read.")
  y = y + 24
  FeedChips(p, p, y, "topFeeds", function() return cfg.topDrawer end,
    function() return (ns.W.inst and ns.W.inst.drawer) and "Show outside instances" or "Show in the drawer" end)
end

-- What changes while you are inside a dungeon, raid or battleground.
local INSTANCE_KINDS = { { "party", "Dungeons" }, { "raid", "Raids" }, { "pvp", "PvP" } }

function PAGES.instance(p)
  local function Changed(key, value)
    ns.Set(key, value)
    ns.UpdateInstance(true)
  end

  local y = 4
  Toggle(p, y, "Instance mode", function() return cfg.instMode end,
    function(v) Changed("instMode", v) end)
  y = y + 24
  Hint(p, "Changes the window while you're inside, and puts your usual setup back when you leave.", y)
  y = y + 30

  -- the rest shows only while the mode is on
  local body = CreateFrame("Frame", nil, p)
  body:SetPoint("TOPLEFT")
  body:SetPoint("BOTTOMRIGHT")
  OnRefresh(function() body:SetShown(cfg.instMode) end)

  Divider(body, y)
  y = y + 8
  Label(body, "Use it in", y)
  for i, kind in ipairs(INSTANCE_KINDS) do
    local b = Chip(body, i, y + 15)
    b:SetScript("OnClick", function()
      ns.SetEntry("instKinds", kind[1], (not cfg.instKinds[kind[1]]) or nil)
      ns.UpdateInstance(true)
      Refresh()
    end)
    OnRefresh(function() PaintChip(b, kind[2], cfg.instKinds[kind[1]] and true or false) end)
  end
  y = y + 44

  Toggle(body, y, "Minimize the window", function() return cfg.instMinimize end,
    function(v) Changed("instMinimize", v) end)
  y = y + 22
  Toggle(body, y, "Open the top drawer", function() return cfg.instDrawer end,
    function(v) Changed("instDrawer", v) end,
    "Rolls out the top drawer with the chat picked below, even if you don't use it elsewhere.")
  y = y + 24
  FeedChips(p, body, y, "instFeeds", function() return cfg.instMode and cfg.instDrawer end,
    function() return "Show in the drawer" end)
end

-- Show / hide and reorder the channel list.
local CH_ROW = 20

function PAGES.channels(p)
  Label(p, "Add channels to the view with", 4)
  Segment(p, 19, { { "Ctrl-click", "ctrl" }, { "Shift-click", "shift" }, { "Alt-click", "alt" } },
    function() return cfg.multiKey end,
    function(v) ns.Set("multiKey", v) end)
  Toggle(p, 44, "Channel tooltips", function() return cfg.channelTips end,
    function(v) ns.Set("channelTips", v) end)
  local hint = Hint(p, "", 70)
  local first = 88
  local visible = floor((PANEL_H - TOP - first - 4) / CH_ROW)
  local rows, offset, items = {}, 0, {}

  local function MakeRow(i)
    local r = CreateFrame("Button", nil, p)
    r:SetSize(INNER_W, CH_ROW)
    r:SetPoint("TOPLEFT", 12, -(first + (i - 1) * CH_ROW))
    r.header = FS(r, 9, "faint", "")
    r.header:SetPoint("BOTTOMLEFT", 0, 4)
    r.sw = Switch(r)
    r.sw:SetPoint("LEFT")
    r.name = FS(r, 12, "text", "")
    r.name:SetPoint("LEFT", 36, 0)
    r.name:SetWidth(INNER_W - 90)
    r.name:SetHeight(14)
    r.name:SetWordWrap(false)
    local function Arrow(rotation, delta, x)
      local a = CreateFrame("Button", nil, r)
      a:SetSize(20, CH_ROW)
      a:SetPoint("RIGHT", x, 0)
      a.tex = a:CreateTexture(nil, "ARTWORK")
      a.tex:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
      a.tex:SetSize(12, 12)
      a.tex:SetPoint("CENTER")
      a.tex:SetDesaturated(true)
      a.tex:SetRotation(rotation)
      a:SetScript("OnClick", function()
        if r.key then ns.MoveConv(r.key, delta); Refresh() end
      end)
      return a
    end
    r.up = Arrow(math.pi / 2, -1, -22)
    r.down = Arrow(-math.pi / 2, 1, 0)
    r:SetScript("OnClick", function()
      if r.key then ns.SetHidden(r.key, not cfg.hidden[r.key]); Refresh() end
    end)
    rows[i] = r
    return r
  end

  local function Fill()
    items = {}
    for _, g in ipairs(ns.GROUP_ORDER) do
      if g ~= "Whispers" then
        local list = ns.GroupList(g, true)
        if #list > 0 then
          items[#items + 1] = { header = g }
          for _, c in ipairs(list) do items[#items + 1] = { conv = c } end
        end
      end
    end
    offset = max(0, min(offset, #items - visible))
    hint:SetText(#items > visible and "Switch off to hide. Arrows reorder. Scroll for more."
      or "Switch off to hide. Arrows reorder.")
    for i = 1, visible do
      local r = rows[i] or MakeRow(i)
      local it = items[offset + i]
      if not it then
        r:Hide()
      else
        r:Show()
        local c = it.conv
        r.key = c and c.key or nil
        r.header:SetShown(not c)
        r.sw:SetShown(c ~= nil)
        r.name:SetShown(c ~= nil)
        r.up:SetShown(c ~= nil)
        r.down:SetShown(c ~= nil)
        if c then
          local th = ns.Theme()
          local on = not cfg.hidden[c.key]
          r.sw:Set(on)
          r.name:SetText(c.label)
          r.name:SetTextColor(H(on and th.text or th.faint))
        else
          r.header:SetText(it.header:upper())
        end
      end
    end
  end

  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel", function(_, delta)
    offset = offset - delta
    Fill()
  end)
  OnRefresh(Fill)
end

-- Where the noisier message types go.
function PAGES.feeds(p)
  Hint(p, "Where should each kind of message go?", 4)
  local y = 22
  for _, rule in ipairs(ns.FEED_RULES) do
    local lab = CreateFrame("Frame", nil, p)
    lab:SetPoint("TOPLEFT", 12, -y)
    lab:SetSize(104, 19)
    lab:EnableMouse(true)
    local fs = FS(lab, 11, "text", "")
    fs:SetPoint("LEFT")
    fs:SetText(rule.label)
    Tooltip(lab, rule.label, rule.tip)
    Segment(p, y, rule.options,
      function() return ns.FeedTarget(rule.id) end,
      function(v)
        ns.SetEntry("feeds", rule.id, v)
        ns.SyncFeeds()                       -- the Boss feed comes and goes with its rule
      end,
      118, PANEL_W - 130)
    y = y + 23
  end
  Hint(p, "Applies to new messages. Hidden ones are still saved.", y + 3)
  Divider(p, y + 21)
  Toggle(p, y + 27, "Mentions feed", function() return cfg.mentionFeed end,
    function(v) ns.Set("mentionFeed", v); ns.SyncFeeds() end,
    "Collects a copy of every message with your name. The original stays where it was said.")
  Toggle(p, y + 49, "Watch feed", function() return cfg.watchFeed end,
    function(v) ns.Set("watchFeed", v); ns.SyncFeeds() end,
    "Collects public channel and Say messages with your alert words (Settings > Alerts).")
end

-- Pop-ups and sounds, one switch each.
local ALERTS = {
  { "Whispers", "Whisper", "Private messages to you." },
  { "My name", "Name", "Someone says your first name in any channel you haven't hidden." },
  { "Alert words", "Words", "Someone says one of your words below." },
  { "Raid warnings", "Raid", "Raid warnings. Their pop-up shows even when the raid channel is on screen." },
}
local POP_X, SND_X = 200, 254

function PAGES.alerts(p)
  Label(p, "Alert me about", 6)
  for _, col in ipairs({ { "Pop-up", POP_X }, { "Sound", SND_X } }) do
    local fs = FS(p, 11, "dim", "")
    fs:SetPoint("TOP", p, "TOPLEFT", col[2], -6)
    fs:SetJustifyH("CENTER")
    fs:SetText(col[1])
  end

  local y = 24
  for _, alert in ipairs(ALERTS) do
    local lab = CreateFrame("Frame", nil, p)
    lab:SetPoint("TOPLEFT", 12, -y)
    lab:SetSize(130, 20)
    lab:EnableMouse(true)
    local fs = FS(lab, 12, "text", "")
    fs:SetPoint("LEFT")
    fs:SetText(alert[1])
    Tooltip(lab, alert[1], alert[3])
    for _, col in ipairs({ { "pop", POP_X }, { "snd", SND_X } }) do
      local key = col[1] .. alert[2]
      local b = CreateFrame("Button", nil, p)
      b:SetSize(40, 20)
      b:SetPoint("TOP", p, "TOPLEFT", col[2], -y)
      local sw = Switch(b)
      sw:SetPoint("CENTER")
      b:SetScript("OnClick", function()
        ns.Set(key, not cfg[key])
        if col[1] == "snd" and cfg[key] then ns.PlayAlertSound() end   -- hear what you switched on
        Refresh()
      end)
      OnRefresh(function() sw:Set(cfg[key]) end)
    end
    y = y + 22
  end
  y = y + 6

  Label(p, "Alert words, separated by commas", y)
  local box = CreateFrame("EditBox", nil, p)
  box:SetPoint("TOPLEFT", 12, -(y + 15))
  box:SetSize(INNER_W, 20)
  box:SetAutoFocus(false)
  box:SetMaxLetters(200)
  box:SetFontObject(ChatFontNormal)
  box:SetTextInsets(6, 6, 0, 0)
  local boxBg = box:CreateTexture(nil, "BACKGROUND")
  boxBg:SetAllPoints()
  RegTex(boxBg, "inbg")
  local example = FS(box, 11, "faint", "")
  example:SetPoint("LEFT", 6, 0)
  example:SetText("deadmines, tank, healer")
  box:SetScript("OnTextChanged", function(self, user)
    example:SetShown(self:GetText() == "")
    if user then ns.Set("alertWords", self:GetText()) end
  end)
  local function Done(self)
    self:ClearFocus()
    ns.RenderAll()                      -- highlight (or stop highlighting) in the chat on screen
  end
  box:SetScript("OnEnterPressed", Done)
  box:SetScript("OnEscapePressed", Done)
  OnRefresh(function()
    if not box:HasFocus() then box:SetText(cfg.alertWords) end
    example:SetShown(box:GetText() == "")
  end)
  y = y + 42

  Selector(p, y, "Sound", ns.SoundList, function() return cfg.alertSound end, function(v)
    ns.Set("alertSound", v)
    ns.PlayAlertSound()
  end)
  y = y + 28

  Slider(p, y, "Pop-up time", 0, 20, 1,
    function() return cfg.toastSec end,
    function(v) ns.Set("toastSec", floor(v + 0.5)) end,
    function(v) return floor(v + 0.5) == 0 and "until clicked" or (floor(v + 0.5) .. " s") end,
    function() ns.Toast("Pop-up preview", "This is how long a notification stays.", ns.W.active, { 1, 0.82, 0.3 }) end)
  y = y + 36

  Toggle(p, y, "Quiet during combat", function() return cfg.quietCombat end,
    function(v) ns.Set("quietCombat", v) end, "No pop-ups or sounds while you are fighting.")
  y = y + 22
  Toggle(p, y, "Quiet in dungeons and raids", function() return cfg.quietInstance end,
    function(v) ns.Set("quietInstance", v) end, "No pop-ups or sounds inside a dungeon or raid.")
end

-- ---------------------------------------------------------------------------
-- Panel
-- ---------------------------------------------------------------------------
local function ShowTab(id)
  if not S.pages[id] then id = "look" end
  ns.Set("settingsTab", id)
  for key, page in pairs(S.pages) do page:SetShown(key == id) end
  Refresh()
end

-- The tabs are separate boxes, each as wide as its name needs. A wide chat font gets a
-- smaller size here so all of them still fit.
local TAB_GAP, TAB_EDGE, TAB_PAD = 3, 6, 6

local function LayoutTabs()
  local avail = PANEL_W - TAB_EDGE * 2 - TAB_GAP * (#TABS - 1)
  local widths, sum
  for size = 11, 9, -1 do
    widths, sum = {}, 0
    for i, t in ipairs(TABS) do
      local fs = S.tabs[t[1]].fs
      fs:SetFont(ns.FontPath(), size, "")
      widths[i] = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
      sum = sum + widths[i]
    end
    if sum + TAB_PAD * #TABS <= avail then break end
  end
  local x = TAB_EDGE
  for i, t in ipairs(TABS) do
    local w = avail / #TABS
    if sum > 0 then
      if sum + TAB_PAD * #TABS <= avail then
        w = widths[i] + (avail - sum) / #TABS       -- the same room beside every name
      else
        w = widths[i] * avail / sum
      end
    end
    local b = S.tabs[t[1]]
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", x, -28)
    b:SetWidth(w)
    x = x + w + TAB_GAP
  end
end

local function Build()
  if S.built then return end
  local p = CreateFrame("Frame", "BlizzcordSettings", UIParent)
  S.panel = p
  p:SetFrameStrata("DIALOG")
  p:SetSize(PANEL_W, PANEL_H)
  p:SetClampedToScreen(true)
  p:EnableMouse(true)
  p:Hide()

  local bg = p:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  RegTex(bg, "panel")
  ns.AddWash(p, 1, 0.85)
  local function edge(p1, p2, horiz)
    local t = p:CreateTexture(nil, "BORDER")
    t:SetPoint(p1)
    t:SetPoint(p2)
    if horiz then t:SetHeight(1) else t:SetWidth(1) end
    RegTex(t, "border")
  end
  edge("TOPLEFT", "TOPRIGHT", true)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
  edge("TOPLEFT", "BOTTOMLEFT", false)
  edge("TOPRIGHT", "BOTTOMRIGHT", false)

  local title = FS(p, 13, "text", "")
  title:SetPoint("TOPLEFT", 12, -9)
  title:SetText("Chat settings")
  local close = ns.MiniButton(p, "x", 20, 18, function() p:Hide() end, "Close")
  close:SetPoint("TOPRIGHT", -4, -5)

  for _, t in ipairs(TABS) do
    local b = CreateFrame("Button", nil, p)
    b:SetHeight(22)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.fs = FS(b, 11, "dim", "")
    b.fs:SetPoint("CENTER")
    b.fs:SetJustifyH("CENTER")
    b.fs:SetText(t[2])
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetPoint("BOTTOMLEFT")
    b.line:SetPoint("BOTTOMRIGHT")
    b.line:SetHeight(2)
    b.hover = b:CreateTexture(nil, "HIGHLIGHT")
    b.hover:SetAllPoints()
    b.hover:SetColorTexture(1, 1, 1, 0.06)
    b:SetScript("OnClick", function() ShowTab(t[1]) end)
    S.tabs[t[1]] = b

    local page = CreateFrame("Frame", nil, p)
    page:SetPoint("TOPLEFT", 0, -TOP)
    page:SetPoint("BOTTOMRIGHT")
    page:Hide()
    S.pages[t[1]] = page
    PAGES[t[1]](page)
  end
  OnRefresh(function()
    local th = ns.Theme()
    LayoutTabs()
    for id, b in pairs(S.tabs) do
      local on = S.pages[id]:IsShown()
      b.bg:SetColorTexture(unpack(on and th.activebg or th.inbg))
      b.fs:SetTextColor(H(on and th.text or th.dim))
      b.line:SetColorTexture(H(th.accent))
      b.line:SetShown(on)
    end
  end)

  local sep = p:CreateTexture(nil, "BORDER")
  sep:SetPoint("TOPLEFT", 0, -50)
  sep:SetPoint("TOPRIGHT", 0, -50)
  sep:SetHeight(1)
  RegTex(sep, "sep")

  S.built = true
  if _G.UISpecialFrames then tinsert(UISpecialFrames, "BlizzcordSettings") end
  ns.ApplyColors()
  ShowTab(cfg.settingsTab)
end

local function Place()
  local p, win = S.panel, ns.W.win
  p:ClearAllPoints()
  local cx = win:GetCenter()
  if cx and cx < UIParent:GetWidth() / 2 then
    p:SetPoint("BOTTOMLEFT", win, "BOTTOMRIGHT", 6 + ns.SideInset("RIGHT"), 0)
  else
    p:SetPoint("BOTTOMRIGHT", win, "BOTTOMLEFT", -6 - ns.SideInset("LEFT"), 0)
  end
end

-- The member drawer opened or closed: keep the panel clear of it.
function ns.PlaceSettings()
  if S.built and S.panel:IsShown() then Place() end
end

function ns.ToggleSettings()
  Build()
  if S.panel:IsShown() then
    S.panel:Hide()
  else
    Place()
    Refresh()
    S.panel:Show()
    ns.Wake()
  end
end

function ns.SettingsOpen()
  return S.built and S.panel:IsShown()
end
