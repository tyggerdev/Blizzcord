-- Blizzcord / Settings
-- The gear button's panel: tabs, with toggles, selectors, segmented buttons and
-- sliders, coloured from the active theme. Every change applies live.

local _, ns = ...
local cfg = ns.cfg
local H = ns.Hex2RGB
local floor, max, min = math.floor, math.max, math.min

local BLANK = "Interface\\Buttons\\WHITE8X8"
local MEDIA = "Interface\\AddOns\\Blizzcord\\media\\"
local PANEL_W, PANEL_H = 300, 348
local INNER_W = PANEL_W - 24
local TOP = 54                -- title bar + tab bar

local TABS = {
  { "look", "Look" }, { "chat", "Chat" }, { "window", "Window" }, { "channels", "Channels" }, { "feeds", "Feeds" },
  { "alerts", "Alerts" },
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
-- Pages
-- ---------------------------------------------------------------------------
local PAGES = {}

function PAGES.look(p)
  local y = 6
  Label(p, "Theme", y)
  local themeOpts = {}
  for _, k in ipairs(ns.THEME_ORDER) do themeOpts[#themeOpts + 1] = { ns.THEMES[k].label, k } end
  Segment(p, y + 15, themeOpts, function() return cfg.theme end, function(v)
    ns.Set("theme", v)
    ns.ApplyTheme()
  end)
  y = y + 46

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
  y = y + 24
  Toggle(p, y, "Show level", function() return cfg.showLevel end,
    function(v) ns.Set("showLevel", v); Redraw() end)
  y = y + 24
  Toggle(p, y, "Up arrow recalls entries", function() return cfg.recall end,
    function(v) ns.SetRecall(v) end,
    "Up and Down in the input line step through your messages and / commands (use Alt+Up for /cast, /target and other protected commands). While typing, the arrow keys then work on the text instead of moving your character.")
  y = y + 24
  Toggle(p, y, "Message reactions", function() return cfg.reactions end,
    function(v) ns.Set("reactions", v); ns.RenderAll() end,
    "Hover a message to react to it. Only people using Blizzcord see reactions, and nothing is posted in chat. Works in guild, group, whispers and custom channels, not in Say or the public channels.")
  y = y + 26
  Hint(p, "Time follows the game's chat timestamp and clock settings.", y)
  y = y + 36

  -- sample chat (the same as /blizzcord test <kind>)
  Label(p, "Test chat", y)
  Buttons(p, y + 15, {
    { "Whisper", "whisper" }, { "Party", "party" }, { "Raid", "raid" }, { "All", "" },
  }, function(kind) ns.Safe(ns.RunTest, kind) end)
  Hint(p, "Samples aren't saved. Don't send messages from a test row.", y + 40)
end

function PAGES.window(p)
  local y = 6
  Toggle(p, y, "Lock position and size", function() return cfg.locked end,
    function(v) ns.Set("locked", v); ns.ApplyLock() end)
  y = y + 32
  Toggle(p, y, "Fade when idle", function() return cfg.fade end, function(v) ns.Set("fade", v) end)
  y = y + 24
  Toggle(p, y, "Collapse channel list when idle", function() return cfg.idleCollapse end,
    function(v) ns.Set("idleCollapse", v) end)
  y = y + 30
  Slider(p, y, "Opacity while idle", 0, 100, 5,
    function() return floor((cfg.idleAlpha or 0) * 100 + 0.5) end,
    function(v) ns.SetIdleAlpha(v / 100) end,
    function(v) return v == 0 and "text only" or (floor(v + 0.5) .. "%") end)
  y = y + 40
  Slider(p, y, "Idle after", 2, 60, 1,
    function() return cfg.fadeDelay end,
    function(v) ns.Set("fadeDelay", floor(v + 0.5)) end,
    function(v) return floor(v + 0.5) .. " s" end)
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
      function(v) ns.SetEntry("feeds", rule.id, v) end,
      118, PANEL_W - 130)
    y = y + 25
  end
  Hint(p, "Applies to new messages. Hidden ones are still saved.", y + 4)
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

  local w = (PANEL_W - 2) / #TABS
  for i, t in ipairs(TABS) do
    local b = CreateFrame("Button", nil, p)
    b:SetSize(w, 22)
    b:SetPoint("TOPLEFT", 1 + (i - 1) * w, -28)
    b.fs = FS(b, 11, "dim", "")
    b.fs:SetPoint("CENTER")
    b.fs:SetJustifyH("CENTER")
    b.fs:SetText(t[2])
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetPoint("BOTTOMLEFT", 6, 0)
    b.line:SetPoint("BOTTOMRIGHT", -6, 0)
    b.line:SetHeight(2)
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
    for id, b in pairs(S.tabs) do
      local on = S.pages[id]:IsShown()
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
