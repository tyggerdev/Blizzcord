-- Blizzcord / Settings
-- The gear button's panel: tabs, with toggles, selectors, segmented buttons and
-- sliders, coloured from the active theme. Every change applies live.

local _, ns = ...
local cfg = ns.cfg
local H = ns.Hex2RGB
local floor, max, min = math.floor, math.max, math.min

local BLANK = "Interface\\Buttons\\WHITE8X8"
local MEDIA = "Interface\\AddOns\\Blizzcord\\media\\"
local PANEL_W, PANEL_H = 300, 440      -- one size for every tab (tall enough for the longest list of chips)
local INNER_W = PANEL_W - 24
local TOP = 54                -- title bar + tab bar

local TABS = {
  { "look", "Look" }, { "chat", "Chat" }, { "window", "Window" }, { "idle", "Idle" }, { "channels", "Channels" }, { "feeds", "Feeds" },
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

-- ---------------------------------------------------------------------------
-- The "erase saved chat" warning. A big box over a dimmed screen that has to be answered by
-- typing DELETE, so that setting can't be switched on by accident. Anything else closes it
-- and leaves the setting off.
-- ---------------------------------------------------------------------------
local WARN_W = 360
local WARN_RED = { 1, 0.3, 0.3 }
local WARN_WORD = "DELETE"

local WARN_TEXT = table.concat({
  "Switching this on |cffff5050PERMANENTLY ERASES|r this character's saved chat |cffff5050every time you log out|r. That means:",
  "",
  "  -  your whole chat history, in every channel and whisper",
  "  -  the Archive, and everything search can find",
  "",
  "|cffff5050There is no undo and no way to get it back.|r",
  "",
  "/reload never erases it. Only logging out does. If you only want less clutter, leave this off: older chat already moves into the Archive by itself, and nothing is deleted.",
}, "\n")

local function WarnPaint(w)
  local th = ns.Theme()
  local armed = (w.input:GetText() or ""):gsub("%s", ""):upper() == WARN_WORD
  w.armed = armed
  w.go.bg:SetColorTexture(unpack(armed and { 0.78, 0.14, 0.14, 1 } or th.inbg))
  w.go.fs:SetTextColor(H(armed and "FFFFFF" or th.faint))
end

local function CloseWarn(w)
  w:Hide()
  w.catcher:Hide()                            -- (Esc closes the box alone; its OnHide clears the screen too)
end

local function BuildWarn()
  if S.warn then return S.warn end
  local catcher = CreateFrame("Button", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN_DIALOG")
  catcher.dim = catcher:CreateTexture(nil, "BACKGROUND")
  catcher.dim:SetAllPoints()
  catcher.dim:SetColorTexture(0, 0, 0, 0.7)
  catcher:Hide()

  local w = CreateFrame("Frame", "BlizzcordWarning", UIParent)
  S.warn = w
  w.catcher = catcher
  w:SetFrameStrata("FULLSCREEN_DIALOG")
  w:SetFrameLevel(catcher:GetFrameLevel() + 5)
  w:SetWidth(WARN_W)
  w:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  w:EnableMouse(true)                         -- a click on the box itself is not a click outside it
  w:Hide()
  catcher:SetScript("OnClick", function() CloseWarn(w) end)       -- a click outside means no
  w:SetScript("OnHide", function(self)
    self.input:ClearFocus()
    self.catcher:Hide()
  end)
  if _G.UISpecialFrames then table.insert(UISpecialFrames, "BlizzcordWarning") end   -- Esc closes it

  w.bg = w:CreateTexture(nil, "BACKGROUND")
  w.bg:SetAllPoints()
  w.edges = {}
  local function edge(p1, p2, horiz)
    local t = w:CreateTexture(nil, "BORDER")
    t:SetPoint(p1)
    t:SetPoint(p2)
    if horiz then t:SetHeight(2) else t:SetWidth(2) end
    t:SetColorTexture(unpack(WARN_RED))
    w.edges[#w.edges + 1] = t
  end
  edge("TOPLEFT", "TOPRIGHT", true)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
  edge("TOPLEFT", "BOTTOMLEFT", false)
  edge("TOPRIGHT", "BOTTOMRIGHT", false)

  -- a red band along the top, with the warning in it
  w.band = w:CreateTexture(nil, "ARTWORK")
  w.band:SetPoint("TOPLEFT", 2, -2)
  w.band:SetPoint("TOPRIGHT", -2, -2)
  w.band:SetHeight(34)
  w.band:SetColorTexture(0.62, 0.1, 0.1, 1)
  w.title = FS(w, 16, "text", "OUTLINE")
  w.title:SetPoint("TOP", 0, -11)
  w.title:SetText("WARNING: ERASE ALL SAVED CHAT?")

  w.body = FS(w, 11, "text", "")
  w.body:SetPoint("TOPLEFT", 18, -50)
  w.body:SetWidth(WARN_W - 36)
  w.body:SetJustifyH("LEFT")
  w.body:SetText(WARN_TEXT)

  w.ask = FS(w, 11, "text", "")
  w.ask:SetWidth(WARN_W - 36)
  w.ask:SetJustifyH("LEFT")
  w.ask:SetText("To switch it on, type |cffff5050" .. WARN_WORD .. "|r below:")

  local input = CreateFrame("EditBox", nil, w)
  w.input = input
  input:SetSize(WARN_W - 36, 22)
  input:SetAutoFocus(false)
  input:SetMaxLetters(12)
  input:SetFontObject(ChatFontNormal)
  input:SetTextInsets(8, 8, 0, 0)
  input.bg = input:CreateTexture(nil, "BACKGROUND")
  input.bg:SetAllPoints()
  input:SetScript("OnTextChanged", function() WarnPaint(w) end)
  input:SetScript("OnEscapePressed", function() CloseWarn(w) end)
  input:SetScript("OnEnterPressed", function()
    if w.armed then w.confirm() end
  end)

  local function button(label, x)
    local b = CreateFrame("Button", nil, w)
    b:SetSize((WARN_W - 36 - 8) / 2, 26)
    b:SetPoint("BOTTOMLEFT", 18 + x, 16)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.fs = FS(b, 12, "text", "")
    b.fs:SetPoint("CENTER")
    b.fs:SetText(label)
    return b
  end
  w.stay = button("Keep my chat", 0)             -- the safe answer comes first
  w.stay:SetScript("OnClick", function() CloseWarn(w) end)
  w.go = button("Erase at every logout", (WARN_W - 36 - 8) / 2 + 8)
  w.confirm = function()
    CloseWarn(w)
    ns.Set("clearOnLogout", true)
    Refresh()
  end
  w.go:SetScript("OnClick", function()
    if w.armed then w.confirm() end
  end)
  return w
end

local function AskEraseChat()
  local w = BuildWarn()
  local th = ns.Theme()
  w.bg:SetColorTexture(H(th.win))
  w.bg:SetAlpha(1)
  w.input.bg:SetColorTexture(unpack(th.inbg))
  w.input:SetTextColor(1, 1, 1)
  w.stay.bg:SetColorTexture(unpack(th.activebg))
  w.stay.fs:SetTextColor(H(th.text))
  w.title:SetTextColor(1, 1, 1)                -- on the red band, whatever the theme
  w.input:SetText("")
  -- the box is as tall as its text: title band, text, the question, the field, the buttons
  local bodyH = w.body:GetStringHeight() or 120
  w.ask:ClearAllPoints()
  w.ask:SetPoint("TOPLEFT", w.body, "BOTTOMLEFT", 0, -12)
  w.input:ClearAllPoints()
  w.input:SetPoint("TOPLEFT", w.ask, "BOTTOMLEFT", 0, -6)
  w:SetHeight(50 + bodyH + 12 + 14 + 6 + 22 + 16 + 26 + 16)
  WarnPaint(w)
  w.catcher:Show()
  w:Show()
  w.input:SetFocus()
end
ns.AskEraseChat = AskEraseChat

-- ---------------------------------------------------------------------------
-- Dropdowns. One list is shared by all of them: it opens under the button that was
-- clicked, scrolls with the wheel when it is long, and closes on a click anywhere else.
-- Items are { label, value }.
-- ---------------------------------------------------------------------------
local MENU_ROW, MENU_MAX = 18, 10

local function CloseMenu()
  local m = S.menu
  if not (m and m:IsShown()) then return end
  m:Hide()
  m.catcher:Hide()
  local owner = m.owner
  m.owner = nil
  if owner and owner.opts.onLeave then owner.opts.onLeave() end
end

-- Writes a font's name in that font. Some fonts have no letters (symbols, pictures, other
-- alphabets) and would show nothing, so those are written in the normal font instead.
local function ShowInFont(fs, text, path)
  local ok = path and fs:SetFont(path, 11, "")
  fs:SetText(text)
  if not ok or (fs:GetStringWidth() or 0) < 3 then
    fs:SetFont(ns.FontPath(), 11, "")
    fs:SetText(text)
  end
end

local function FontOf(name)
  for _, f in ipairs(ns.FontList()) do
    if f[1] == name then return f[2] end
  end
end

local function MenuFill(m)
  local th = ns.Theme()
  local items, owner = m.items, m.owner
  local cur = owner.getter()
  m.bg:SetColorTexture(H(th.win))
  m.bg:SetAlpha(1)
  for _, t in ipairs(m.edges) do t:SetColorTexture(unpack(th.border)) end
  for i = 1, m.shown do
    local r = m.rows[i]
    local item = items[m.offset + i]
    r.value = item[2]
    -- a list of fonts shows each name in its own font
    ShowInFont(r.fs, item[1], (owner.opts.fonts and FontOf(item[2])) or ns.FontPath())
    r.picked = item[2] == cur
    r.fs:SetTextColor(H(r.picked and th.text or th.dim))
    r.bg:SetColorTexture(unpack(th.activebg))
    r.bg:SetShown(r.picked)
    if owner.opts.dot then
      r.dot:SetVertexColor(H(owner.opts.dot(item[2])))
      r.dot:Show()
      r.fs:SetPoint("LEFT", 17, 0)
    else
      r.dot:Hide()
      r.fs:SetPoint("LEFT", 6, 0)
    end
  end
end

local function BuildMenu()
  if S.menu then return S.menu end
  local catcher = CreateFrame("Button", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN_DIALOG")
  catcher:SetScript("OnClick", CloseMenu)
  catcher:Hide()
  local m = CreateFrame("Frame", "BlizzcordMenu", UIParent)
  S.menu = m
  m.catcher, m.rows = catcher, {}
  m:SetFrameStrata("FULLSCREEN_DIALOG")
  m:SetFrameLevel(catcher:GetFrameLevel() + 5)
  m:SetClampedToScreen(true)
  m:EnableMouse(true)
  m:EnableMouseWheel(true)
  m:Hide()
  -- fully solid, so what is behind it never shows through the choices (coloured each time it
  -- opens, in MenuFill)
  local bg = m:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  m.bg, m.edges = bg, {}
  local function edge(p1, p2, horiz)
    local t = m:CreateTexture(nil, "BORDER")
    t:SetPoint(p1)
    t:SetPoint(p2)
    if horiz then t:SetHeight(1) else t:SetWidth(1) end
    m.edges[#m.edges + 1] = t
  end
  edge("TOPLEFT", "TOPRIGHT", true)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
  edge("TOPLEFT", "BOTTOMLEFT", false)
  edge("TOPRIGHT", "BOTTOMRIGHT", false)
  m:SetScript("OnMouseWheel", function(self, delta)
    if not self.owner then return end
    self.offset = max(0, min(self.offset - delta, #self.items - self.shown))
    MenuFill(self)
  end)
  for i = 1, MENU_MAX do
    local r = CreateFrame("Button", nil, m)
    r:SetHeight(MENU_ROW)
    r:SetPoint("TOPLEFT", 1, -(1 + (i - 1) * MENU_ROW))
    r:SetPoint("TOPRIGHT", -1, -(1 + (i - 1) * MENU_ROW))
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.hover = r:CreateTexture(nil, "HIGHLIGHT")
    r.hover:SetAllPoints()
    r.hover:SetColorTexture(1, 1, 1, 0.08)
    r.dot = r:CreateTexture(nil, "ARTWORK")
    r.dot:SetTexture(MEDIA .. "dot.tga")
    r.dot:SetSize(8, 8)
    r.dot:SetPoint("LEFT", 5, 0)
    r.fs = FS(r, 11, "dim", "")
    r.fs.keepFont = true
    r.fs:SetPoint("LEFT", 6, 0)
    r.fs:SetPoint("RIGHT", -4, 0)
    r.fs:SetHeight(14)
    r.fs:SetWordWrap(false)
    r:SetScript("OnClick", function(self)
      local owner = m.owner
      if not owner then return end
      CloseMenu()
      owner.setter(self.value)
      Refresh()
    end)
    r:SetScript("OnEnter", function(self)
      if m.owner and m.owner.opts.onEnter then m.owner.opts.onEnter(self.value, self) end
    end)
    r:SetScript("OnLeave", function()
      if m.owner and m.owner.opts.onLeave then m.owner.opts.onLeave() end
    end)
    m.rows[i] = r
  end
  m:SetScript("OnHide", function() catcher:Hide() end)
  return m
end

local function OpenMenu(owner)
  local m = BuildMenu()
  if m:IsShown() then CloseMenu() end
  local items = owner.items()
  if #items == 0 then return end
  m.owner, m.items = owner, items
  m.shown = min(#items, MENU_MAX)
  local cur = owner.getter()
  local at = 1
  for i, item in ipairs(items) do if item[2] == cur then at = i end end
  m.offset = max(0, min(at - 1 - floor(m.shown / 2), #items - m.shown))
  for i, r in ipairs(m.rows) do r:SetShown(i <= m.shown) end
  local height = m.shown * MENU_ROW + 2
  m:SetSize(max(owner:GetWidth(), 110), height)
  m:ClearAllPoints()
  local low = owner:GetBottom()
  if low and low - height < 0 then
    m:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 1)
  else
    m:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -1)
  end
  MenuFill(m)
  m.catcher:Show()
  m:Show()
end

-- A button showing the current choice; clicking it opens the list. `list` is a table or a
-- function giving one. opts: dot(value) -> hex colour for a dot in front of each item;
-- onEnter(value, row) / onLeave() as the pointer moves over the list (the theme preview).
local function Dropdown(parent, x, y, width, list, getter, setter, opts)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width, 19)
  b:SetPoint("TOPLEFT", x, -y)
  b.opts, b.getter, b.setter = opts or {}, getter, setter
  b.items = function() return type(list) == "function" and list() or list end
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.hover = b:CreateTexture(nil, "HIGHLIGHT")
  b.hover:SetAllPoints()
  b.hover:SetColorTexture(1, 1, 1, 0.06)
  b.fs = FS(b, 11, "text", "")
  b.fs.keepFont = true
  b.fs:SetPoint("LEFT", 6, 0)
  b.fs:SetPoint("RIGHT", -18, 0)
  b.fs:SetHeight(14)
  b.fs:SetWordWrap(false)
  b.arrow = b:CreateTexture(nil, "ARTWORK")
  b.arrow:SetTexture(MEDIA .. "chevron.tga")
  b.arrow:SetSize(9, 9)
  b.arrow:SetPoint("RIGHT", -5, 0)
  b.arrow:SetRotation(math.pi)                    -- pointing down
  b:SetScript("OnClick", function(self)
    if S.menu and S.menu:IsShown() and S.menu.owner == self then CloseMenu() else OpenMenu(self) end
  end)
  OnRefresh(function()
    local th = ns.Theme()
    b.bg:SetColorTexture(unpack(th.inbg))
    b.arrow:SetVertexColor(H(th.dim))
    local cur, shown = getter(), nil
    for _, item in ipairs(b.items()) do
      if item[2] == cur then shown = item[1] end
    end
    ShowInFont(b.fs, shown or tostring(cur), (b.opts.fonts and FontOf(cur)) or ns.FontPath())
  end)
  return b
end

-- A setting on one line: its name at the left, its dropdown at the right. `arrows` adds
-- < > beside the dropdown to step through the list without opening it (long lists).
-- opts: arrows, tip, dot, onEnter, onLeave
local CHOICE_W = 150

local function Choice(parent, y, text, list, getter, setter, opts)
  opts = opts or {}
  local lab = CreateFrame("Frame", nil, parent)
  lab:SetPoint("TOPLEFT", 12, -y)
  lab:SetSize(INNER_W - CHOICE_W - 6, 19)
  local fs = FS(lab, 12, "text", "")
  fs:SetPoint("LEFT")
  fs:SetText(text)
  if opts.tip then
    lab:EnableMouse(true)
    Tooltip(lab, text, opts.tip)
  end
  local x0 = PANEL_W - 12 - CHOICE_W
  local function items() return type(list) == "function" and list() or list end
  local function step(d)
    local all, at = items(), 1
    for i, item in ipairs(all) do if item[2] == getter() then at = i end end
    if #all == 0 then return end
    setter(all[(at - 1 + d) % #all + 1][2])
    Refresh()
  end
  if opts.arrows then
    local prev = ns.MiniButton(parent, "<", 20, 19, function() step(-1) end)
    prev:SetPoint("TOPLEFT", x0, -y)
    local dd = Dropdown(parent, x0 + 22, y, CHOICE_W - 44, list, getter, setter, opts)
    local nxt = ns.MiniButton(parent, ">", 20, 19, function() step(1) end)
    nxt:SetPoint("TOPLEFT", x0 + CHOICE_W - 20, -y)
    return dd
  end
  return Dropdown(parent, x0, y, CHOICE_W, list, getter, setter, opts)
end
-- fmt(value) -> text shown at the right of the label
local function Slider(parent, y, text, lo, hi, step, getter, setter, fmt, onRelease, onPress)
  local lab = FS(parent, 12, "text", "")
  lab:SetPoint("TOPLEFT", 12, -y)
  lab:SetText(text)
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
  if onPress then
    s:SetScript("OnMouseDown", function() onPress() end)
  end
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
  return s, val, lab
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

-- ---------------------------------------------------------------------------
-- Pages. A setting with a few named choices is a dropdown; a plain on / off keeps its switch.
-- ---------------------------------------------------------------------------
local PAGES = {}
local ROW = 27                       -- one dropdown row

local function NamedList(list)       -- { name, path } -> { name, name }
  return function()
    local out = {}
    for i, item in ipairs(list()) do out[i] = { item[1], item[1] } end
    return out
  end
end

function PAGES.look(p)
  local y = 6
  local preview = NewPreview(p)
  local themes = {}
  for _, key in ipairs(ns.THEME_ORDER) do themes[#themes + 1] = { ns.THEMES[key].label, key } end
  Choice(p, y, "Theme", themes, function() return cfg.theme end, function(v)
    ns.Set("theme", v)
    ns.ApplyTheme()
  end, {
    arrows = true,
    dot = function(key) return ns.THEMES[key].accent end,
    onEnter = function(key, row) ShowPreview(preview, key, row) end,       -- point at one to preview it
    onLeave = function() preview:Hide() end,
  })
  y = y + ROW
  Choice(p, y, "Class icons", { { "Theme", "auto" }, { "Modern", "modern" }, { "Midnight", "midnight" } },
    function() return cfg.iconStyle end,
    function(v) ns.Set("iconStyle", v); ns.ApplyTheme() end)
  y = y + ROW
  Choice(p, y, "Chat font", NamedList(ns.FontList), function() return cfg.font end, function(v)
    ns.Set("font", v)
    ns.ApplyFont()
    Redraw()
  end, { arrows = true, fonts = true })
  y = y + ROW + 10

  Slider(p, y, "Text size", 10, 20, 1,
    function() return cfg.fontSize end,
    function(v)
      ns.Set("fontSize", floor(v + 0.5))
      ns.ApplyFont()
    end,
    function(v) return floor(v + 0.5) .. " px" end,
    function() ns.RenderAll() end)
  y = y + 42

  -- opacity: the theme's own, until you move the slider; "Theme's" puts it back
  local _, val, lab = Slider(p, y, "Background opacity", 0, 100, 5,
    function() return floor((cfg.bgAlpha >= 0 and cfg.bgAlpha or ns.Theme().bga) * 100 + 0.5) end,
    function(v)
      ns.Set("bgAlpha", v / 100)
      ns.ApplyColors()
      Refresh()
    end,
    function(v) return floor(v + 0.5) .. "%" end)
  local reset = ns.MiniButton(p, "Theme's", 46, 16, function()
    ns.Set("bgAlpha", -1)
    ns.ApplyColors()
    Refresh()
  end, "Use the theme's own opacity")
  reset:SetPoint("TOPRIGHT", -50, -(y - 2))
  OnRefresh(function()
    local custom = cfg.bgAlpha >= 0
    reset:SetShown(custom)
    lab:SetText(custom and "Background opacity" or "Background opacity  (theme's own)")
  end)
end

function PAGES.chat(p)
  local y = 6
  Choice(p, y, "Message layout", { { "Grouped", "grouped" }, { "One line", "line" } },
    function() return cfg.layout end,
    function(v) ns.Set("layout", v); ns.RenderAll() end)
  y = y + ROW
  Choice(p, y, "Separate speakers",
    { { "Not at all", "none" }, { "Divider line", "line" }, { "Gap", "gap" }, { "By name", "name" }, { "Side bar", "bar" } },
    function() return cfg.separator end,
    function(v) ns.Set("separator", v); ns.RenderAll() end)
  y = y + ROW
  -- the class icon and the level are two settings; one list covers the four ways to have them
  local NAMES = {
    { "Icon and level", "both" }, { "Icon only", "icon" }, { "Level only", "level" }, { "Name only", "none" },
  }
  Choice(p, y, "Names show", NAMES,
    function()
      if cfg.showIcon and cfg.showLevel then return "both" end
      if cfg.showIcon then return "icon" end
      return cfg.showLevel and "level" or "none"
    end,
    function(v)
      ns.Set("showIcon", v == "both" or v == "icon")
      ns.Set("showLevel", v == "both" or v == "level")
      Redraw()
    end)
  y = y + ROW
  if ns.IS_FOREVER then
    Choice(p, y, "Whispers listed by", { { "First name", "first" }, { "Both names", "full" } },
      function() return cfg.firstNames and "first" or "full" end,
      function(v) ns.Set("firstNames", v == "first"); ns.RefreshRail() end,
      { tip = "How whispers are named in the left pane. The chat always shows both names." })
    y = y + ROW
  end
  y = y + 6

  Toggle(p, y, "Up arrow recalls entries", function() return cfg.recall end,
    function(v) ns.SetRecall(v) end,
    "Up and Down in the input line step through your messages and / commands (use Alt+Up for /cast, /target and other protected commands). While typing, the arrow keys then work on the text instead of moving your character.")
  y = y + 22
  Toggle(p, y, "Message reactions", function() return cfg.reactions end,
    function(v) ns.Set("reactions", v); ns.RenderAll() end,
    "Hover a message to react to it. Only people using Blizzcord see reactions, and nothing is posted in chat. Works in guild, group, whispers and custom channels, not in Say or the public channels.")
  y = y + 22
  Toggle(p, y, "Show emotes as emoticons", function() return cfg.facePics ~= false end,
    function(v) ns.Set("facePics", v and true or false); ns.RenderAll() end,
    "Typed emoticons like :) and <3 appear as little pictures in chat. What is sent is still the text, so people without Blizzcord see it as usual.")
  y = y + 22
  if ns.IS_FOREVER then
    Toggle(p, y, "Move older chat to the Archive", function() return cfg.archiveRotate ~= false end,
      function(v) ns.Set("archiveRotate", v and true or false) end,
      "When you log out, chat older than a day moves into the Archive, a separate addon that Blizzcord only loads when you open it, so Blizzcord stays light. Open it with the calendar button in the title bar or /blizzcord archive. Nothing is ever deleted. Needs the Blizzcord_Archive addon enabled.")
    y = y + 22
  end
  Toggle(p, y, "Clear saved chat on logout", function() return cfg.clearOnLogout end,
    function(v)
      if v then
        ns.AskEraseChat()                      -- switched on only after a big warning is answered
      else
        ns.Set("clearOnLogout", false)
      end
    end,
    "Erases this character's saved chat and its Archive, including what search can find, each time you log out. Off by default. /reload never erases it. Switching it on asks you to confirm first.")
  y = y + 28

  -- sample chat and a pretend instance (the same as /blizzcord test <kind>)
  local function Test(kind) ns.Safe(ns.RunTest, kind) end
  Label(p, "Test  (samples aren't saved; don't reply to them)", y)
  Buttons(p, y + 15, {
    { "Whisper", "whisper" }, { "Party", "party" }, { "Raid", "raid" }, { "All chat", "" },
  }, Test)
  Buttons(p, y + 39, { { "Enter instance", "enter" }, { "Leave instance", "leave" } }, Test)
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

-- A grid of radio buttons: a row for each thing, a column for each choice. A radio button sits
-- only where that choice is possible for that row.
local GRID_LABEL, GRID_ROW, GRID_HEAD = 100, 19, 15
local FEED_COLS = {
  { head = "Own tab" }, { head = "Loot", value = "loot" }, { head = "System", value = "system" },
  { head = "Hide", value = "hidden", tip = "Hide these. They are still saved." },
}

-- returns the height it takes
local function RadioGrid(parent, y, cols, rules, getter, setter)
  local cw = (INNER_W - GRID_LABEL) / #cols
  local x0 = 12 + GRID_LABEL
  local height = GRID_HEAD + #rules * GRID_ROW

  local back = parent:CreateTexture(nil, "BACKGROUND")
  back:SetPoint("TOPLEFT", x0, -y)
  back:SetSize(cw * #cols, height)
  RegTex(back, "inbg")
  for i = 0, #cols do                                -- column lines, including both edges
    local line = parent:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT", x0 + i * cw, -y)
    line:SetSize(1, height)
    RegTex(line, "sep")
  end
  for r = 0, #rules do                                    -- row lines, under the headings too
    local line = parent:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT", x0, -(y + GRID_HEAD + r * GRID_ROW))
    line:SetSize(cw * #cols, 1)
    RegTex(line, "sep")
  end

  for i, col in ipairs(cols) do
    local fs = FS(parent, 9, "faint", "")
    fs:SetText(col.head)
    fs:SetPoint("TOPLEFT", x0 + (i - 1) * cw, -(y + 1))
    fs:SetSize(cw, GRID_HEAD - 1)
    fs:SetJustifyH("CENTER")
    fs:SetWordWrap(false)
  end

  local cells = {}
  for r, rule in ipairs(rules) do
    local ry = y + GRID_HEAD + (r - 1) * GRID_ROW
    local lab = CreateFrame("Frame", nil, parent)
    lab:SetPoint("TOPLEFT", 12, -ry)
    lab:SetSize(GRID_LABEL - 4, GRID_ROW)
    local fs = FS(lab, 11, "text", "")
    fs:SetText(rule.label)
    fs:SetPoint("LEFT")
    fs:SetWidth(GRID_LABEL - 4)
    fs:SetHeight(14)
    fs:SetWordWrap(false)
    if rule.tip then
      lab:EnableMouse(true)
      Tooltip(lab, rule.label, rule.tip)
    end
    for _, o in ipairs(rule.options) do
      local c = 1
      for i, col in ipairs(cols) do if col.value == o[2] then c = i end end
      local b = CreateFrame("Button", nil, parent)
      b:SetSize(cw, GRID_ROW)
      b:SetPoint("TOPLEFT", x0 + (c - 1) * cw, -ry)
      b.dot = b:CreateTexture(nil, "ARTWORK")
      b.dot:SetSize(9, 9)
      b.dot:SetPoint("CENTER")
      b:SetScript("OnClick", function() setter(rule, o[2]) end)
      Tooltip(b, o[1], cols[c].tip or ("Show these in " .. o[1] .. "."))
      cells[#cells + 1] = { b = b, rule = rule, value = o[2] }
    end
  end
  OnRefresh(function()
    local th = ns.Theme()
    for _, c in ipairs(cells) do
      local picked = getter(c.rule) == c.value
      c.b.dot:SetTexture(MEDIA .. (picked and "dot.tga" or "ring.tga"))
      c.b.dot:SetVertexColor(H(picked and th.accent or th.faint))
    end
  end)
  return height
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
  -- The panel stays where it is while the slider is held, so the slider does not move away
  -- under the pointer as the window grows (and set it off again).
  Slider(p, y, "Window scale", 70, 150, 1,
    function() return floor((cfg.scale or 1) * 100 + 0.5) end,
    function(v) ns.Set("scale", floor(v + 0.5) / 100); ns.AnimateScale() end,
    function(v) return floor(v + 0.5) .. "%" end,
    function() S.Release() end,
    function() S.Hold() end)
  y = y + 36
  Toggle(p, y, "Lock position and size", function() return cfg.locked end,
    function(v) ns.Set("locked", v); ns.ApplyLock() end)
  y = y + 24
  -- for a window at the edge of the screen: which way the panels open
  Choice(p, y, "Side panels", {
    { "Automatic", "auto" }, { "Right", "right" }, { "Left", "left" },
  }, function() return cfg.panelSide end, function(v)
    ns.Set("panelSide", v)
    ns.ApplyPanelSide()
  end, { tip = "Which side of the window the search and recent speakers panels open on. Automatic opens them towards the middle of the screen: on the right for a window in the left half, on the left for one in the right half." })
  y = y + ROW
  Choice(p, y, "Activity panel", {
    { "Off", "off" }, { "Above the window", "top" }, { "Below the window", "bottom" }, { "Automatic", "auto" },
  }, function() return cfg.topDrawer and cfg.activityEdge or "off" end, function(v)
    if v == "off" then
      ns.SetTopDrawerEnabled(false)
      return
    end
    ns.Set("activityEdge", v)
    if cfg.topDrawer then ns.PlaceTopDrawer() else ns.SetTopDrawerEnabled(true) end
  end, { tip = "A panel that rolls out above or below the window, to keep an eye on other chat. Open it with the arrow on its edge and drag the far edge to resize it. What it shows while open counts as read. Automatic opens it towards the middle of the screen: above for a window in the lower half, below for one in the upper half." })
  y = y + ROW + 2
  FeedChips(p, p, y, "topFeeds", function() return cfg.topDrawer end,
    function() return (ns.W.inst and ns.W.inst.drawer) and "Show outside instances" or "Show in the activity panel" end)
end
-- What the window does when you stop using it, and what brings it back.
function PAGES.idle(p)
  local y = 4
  Choice(p, y, "When idle", {
    { "Stay as it is", "none" }, { "Fade", "fade" }, { "Fold the list", "fold" }, { "Fade and fold the list", "both" },
    { "Minimize", "min" }, { "Minimize and fade", "minfade" },
  }, function()
    if cfg.idleMinimize then return cfg.fade and "minfade" or "min" end
    if cfg.fade and cfg.idleCollapse then return "both" end
    if cfg.fade then return "fade" end
    return cfg.idleCollapse and "fold" or "none"
  end, function(v)
    ns.Set("fade", v == "fade" or v == "both" or v == "minfade")
    ns.Set("idleCollapse", v == "fold" or v == "both")
    ns.Set("idleMinimize", v == "min" or v == "minfade")
    if not (cfg.fade or cfg.idleCollapse or cfg.idleMinimize) and ns.Wake then ns.Wake() end
    Refresh()
  end, { tip = "What the window does when you have not used it for a while. It comes back when the mouse is over it or you type, and for the messages picked below." })
  y = y + ROW + 2
  Slider(p, y, "Opacity while idle", 0, 100, 5,
    function() return floor((cfg.idleAlpha or 0) * 100 + 0.5) end,
    function(v) ns.SetIdleAlpha(v / 100) end,
    function(v) return v == 0 and "invisible" or (floor(v + 0.5) .. "%") end)
  y = y + 34
  Slider(p, y, "Idle after", 1, 107, 1,
    function()
      local s = cfg.fadeDelay or 5
      return s <= 60 and max(1, s - 1) or min(107, 59 + floor((s - 60) / 5 + 0.5))
    end,
    function(v)
      v = floor(v + 0.5)
      ns.Set("fadeDelay", v <= 59 and v + 1 or 60 + (v - 59) * 5)
    end,
    function(v)
      v = floor(v + 0.5)
      local s = v <= 59 and v + 1 or 60 + (v - 59) * 5
      if s < 60 then return s .. " s" end
      return (s % 60 == 0) and (s / 60 .. " min") or (floor(s / 60) .. " min " .. s % 60 .. " s")
    end)
  y = y + 36
  Divider(p, y)
  y = y + 6
  FeedChips(p, p, y, "wakeFor", function() return cfg.fade or cfg.idleCollapse or cfg.idleMinimize end,
    function() return "Messages that end idle" end)
end
-- What changes while you are inside a dungeon, raid or battleground, or in a group.
local INSTANCE_KINDS = {
  { "party", "Dungeons" }, { "raid", "Raids" }, { "pvp", "PvP" },
  { "group", "In a party" }, { "raidgroup", "In a raid" },
}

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
  y = y + 15 + CHIP_ROW * math.ceil(#INSTANCE_KINDS / CHIP_COLS) + 8

  Toggle(body, y, "Minimize the window", function() return cfg.instMinimize end,
    function(v) Changed("instMinimize", v) end)
  y = y + 22
  Toggle(body, y, "Open the activity panel", function() return cfg.instDrawer end,
    function(v) Changed("instDrawer", v) end,
    "Rolls out the activity panel with the chat picked below, even if you don't use it elsewhere.")
  y = y + 24
  FeedChips(p, body, y, "instFeeds", function() return cfg.instMode and cfg.instDrawer end,
    function() return "Show in the activity panel" end)
end

-- Show / hide and reorder the channel list.
local CH_ROW = 20

function PAGES.channels(p)
  Choice(p, 4, "Add channels to the view", { { "Ctrl-click", "ctrl" }, { "Shift-click", "shift" }, { "Alt-click", "alt" } },
    function() return cfg.multiKey end,
    function(v) ns.Set("multiKey", v) end)
  Toggle(p, 31, "Channel tooltips", function() return cfg.channelTips end,
    function(v) ns.Set("channelTips", v) end)
  -- which part of the list is shown to switch on and off: everything, or one group
  -- (the Feeds one lists the feeds the left pane can have)
  local rows, offset, items = {}, 0, {}
  local filter = "all"
  local Fill
  Choice(p, 53, "Show in this list", {
    { "Everything", "all" }, { "Channels", "Channels" }, { "Social", "Social" }, { "Feeds", "Feeds" },
  }, function() return filter end, function(v)
    filter = v
    offset = 0
    Fill()
  end)
  local hint = Hint(p, "", 82)
  local first = 98  local visible = floor((PANEL_H - TOP - first - 4) / CH_ROW)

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

  function Fill()
    items = {}
    for _, g in ipairs(ns.GROUP_ORDER) do
      if g ~= "Whispers" and (filter == "all" or filter == g) then
        local list = ns.GroupList(g, true)
        if #list > 0 then
          items[#items + 1] = { header = g }
          for _, c in ipairs(list) do items[#items + 1] = { conv = c } end
        end
      end
    end
    offset = max(0, min(offset, #items - visible))
    local what = filter == "Feeds" and "Switch off to take a feed out of the left pane." or "Switch off to hide."
    hint:SetText(#items > visible and (what .. " Arrows reorder. Scroll for more.") or (what .. " Arrows reorder."))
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
  y = y + RadioGrid(p, y, FEED_COLS, ns.FEED_RULES,
    function(rule) return ns.FeedTarget(rule.id) end,
    function(rule, v)
      ns.SetEntry("feeds", rule.id, v)
      ns.SyncFeeds()                         -- the Boss feed comes and goes with its rule
      Refresh()
    end)
  Hint(p, "Applies to new messages. Hidden ones are still saved.", y + 2)
  Divider(p, y + 15)
  Toggle(p, y + 19, "Mentions feed", function() return cfg.mentionFeed end,
    function(v) ns.Set("mentionFeed", v); ns.SyncFeeds() end,
    "Collects a copy of every message with your name. The original stays where it was said.")
  Toggle(p, y + 39, "Watch feed", function() return cfg.watchFeed end,
    function(v) ns.Set("watchFeed", v); ns.SyncFeeds() end,
    "Collects public channel and Say messages with your alert words (Settings > Alerts).")
end

-- Pop-ups and sounds: for each kind of message, one of four ways to be told.
local ALERTS = {
  { "Whispers", "Whisper", "Private messages to you." },
  { "My name", "Name", "Someone says your first name in any channel you haven't hidden." },
  { "Alert words", "Words", "Someone says one of your words below." },
  { "Raid warnings", "Raid", "Raid warnings. Their pop-up shows even when the raid channel is on screen." },
}
local HOW = { { "Nothing", "off" }, { "Pop-up", "pop" }, { "Sound", "sound" }, { "Both", "both" } }
local ALERT_COLS = {
  { head = "Nothing", value = "off", tip = "No pop-up and no sound." },
  { head = "Pop-up", value = "pop", tip = "A pop-up, without a sound." },
  { head = "Sound", value = "sound", tip = "A sound, without a pop-up." },
  { head = "Both", value = "both", tip = "A pop-up and a sound." },
}

function PAGES.alerts(p)
  Label(p, "Tell me about", 6)
  local y = 22
  local rows = {}
  for _, alert in ipairs(ALERTS) do
    rows[#rows + 1] = { label = alert[1], tip = alert[3], options = HOW, pop = "pop" .. alert[2], snd = "snd" .. alert[2] }
  end
  y = y + RadioGrid(p, y, ALERT_COLS, rows, function(row)
    if cfg[row.pop] and cfg[row.snd] then return "both" end
    if cfg[row.pop] then return "pop" end
    return cfg[row.snd] and "sound" or "off"
  end, function(row, v)
    ns.Set(row.pop, v == "pop" or v == "both")
    ns.Set(row.snd, v == "sound" or v == "both")
    if v == "sound" or v == "both" then ns.PlayAlertSound() end          -- hear what you switched on
    Refresh()
  end)
  y = y + 8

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
  y = y + 46

  Choice(p, y, "Sound", NamedList(ns.SoundList), function() return cfg.alertSound end, function(v)
    ns.Set("alertSound", v)
    ns.PlayAlertSound()
  end, { arrows = true })
  y = y + ROW + 2

  Slider(p, y, "Pop-up time", 0, 20, 1,
    function() return cfg.toastSec end,
    function(v) ns.Set("toastSec", floor(v + 0.5)) end,
    function(v) return floor(v + 0.5) == 0 and "until clicked" or (floor(v + 0.5) .. " s") end,
    function() ns.Toast("Pop-up preview", "This is how long a notification stays.", ns.W.active, { 1, 0.82, 0.3 }) end)
  y = y + 40

  -- the two quiet settings are one choice of where to be left in peace
  Choice(p, y, "Keep quiet", {
    { "Never", "never" }, { "In combat", "combat" }, { "In dungeons and raids", "instance" }, { "Both", "both" },
  }, function()
    if cfg.quietCombat and cfg.quietInstance then return "both" end
    if cfg.quietCombat then return "combat" end
    return cfg.quietInstance and "instance" or "never"
  end, function(v)
    ns.Set("quietCombat", v == "combat" or v == "both")
    ns.Set("quietInstance", v == "instance" or v == "both")
  end, { tip = "No pop-ups or sounds while you are fighting, or inside a dungeon or raid." })
end
-- ---------------------------------------------------------------------------
-- Panel
-- ---------------------------------------------------------------------------
local function ShowTab(id)
  if not S.pages[id] then id = "look" end
  CloseMenu()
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
  p:SetScript("OnHide", function() S.held = nil; CloseMenu() end)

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

-- Held: pinned to the screen where it is, instead of following the window.
function S.Hold()
  local l, b = S.panel:GetLeft(), S.panel:GetBottom()
  if not (l and b) then return end
  S.panel:ClearAllPoints()
  S.panel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
  S.held = true
end

function S.Release()
  S.held = nil
  if not ns.W.scaleTo then ns.PlaceSettings() end        -- otherwise once the window has settled
end

-- The member drawer opened or closed: keep the panel clear of it.
function ns.PlaceSettings()
  if S.built and S.panel:IsShown() and not S.held then Place() end
end

function ns.ToggleSettings()
  Build()
  if S.panel:IsShown() then
    S.held = nil
    CloseMenu()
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
