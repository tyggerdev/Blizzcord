-- Blizzcord / Settings
-- The gear tab's drawer: tabs, with toggles, selectors, segmented buttons and
-- sliders, colored from the active theme. Every change applies live.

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
    b.bg = ns.Back(b)
    b.fs = FS(b, 11, "text", "")
    b.fs:SetPoint("CENTER")
    b.fs:SetJustifyH("CENTER")
    b.fs:SetText(opt[1])
    b:SetScript("OnClick", function() onClick(opt[2]) end)
    b:SetScript("OnEnter", function(self) self.bg:SetColor(unpack(ns.Theme().activebg)) end)
    b:SetScript("OnLeave", function(self) self.bg:SetColor(unpack(ns.Theme().inbg)) end)
    OnRefresh(function() b.bg:SetColor(unpack(ns.Theme().inbg)) end)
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
  w.go.bg:SetColor(unpack(armed and { 0.78, 0.14, 0.14, 1 } or th.inbg))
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

  w.box = ns.RoundBox(w, "win", nil, { WARN_RED[1], WARN_RED[2], WARN_RED[3], 1 }, 2)

  -- a red band along the top, with the warning in it
  w.band = ns.Rounded(w, "ARTWORK", 0, nil, "win", "top")
  w.band:SetColor(0.62, 0.1, 0.1, 1)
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
  input.bg = ns.Back(input)
  input:SetScript("OnTextChanged", function() WarnPaint(w) end)
  input:SetScript("OnEscapePressed", function() CloseWarn(w) end)
  input:SetScript("OnEnterPressed", function()
    if w.armed then w.confirm() end
  end)

  local function button(label, x)
    local b = CreateFrame("Button", nil, w)
    b:SetSize((WARN_W - 36 - 8) / 2, 26)
    b:SetPoint("BOTTOMLEFT", 18 + x, 16)
    b.bg = ns.Back(b)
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
  w.box.fill:SetColor(H(th.win))
  w.input.bg:SetColor(unpack(th.inbg))
  w.input:SetTextColor(1, 1, 1)
  w.stay.bg:SetColor(unpack(th.activebg))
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
  w.box:Place()
  ns.PlaceRounded(w.band, w, 2, 2, WARN_W - 4, 34)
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
local MENU_ROW, MENU_MAX = 18, 10    -- opts.all lists run to the screen's edge instead of stopping at 10
local MENU_LEAST = 4                 -- with room for fewer rows than this below, a list opens upwards
local BAR_W = 8                      -- the scroll bar of a list that does not fit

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

local RowIcons                       -- defined below

local function MenuFill(m)
  local th = ns.Theme()
  local items, owner = m.items, m.owner
  local cur = owner.getter()
  m.box.fill:SetColor(H(th.win))
  m.box.edge:SetColor(unpack(th.border))
  -- the scroll bar: its thumb's length says how much of the list is in view
  local over = #items - m.count
  m.bar:SetShown(over > 0)
  if over > 0 then
    local track = m.count * MENU_ROW - 2
    local h = max(16, floor(track * m.count / #items))
    m.travel = track - h
    m.thumb:SetHeight(h)
    m.thumb:ClearAllPoints()
    m.thumb:SetPoint("TOPRIGHT", 0, -floor(m.travel * m.offset / over + 0.5))
    m.bar.track:SetColorTexture(1, 1, 1, 0.12)
    m.thumb.tex:SetColorTexture(H(th.accent))
  end
  local right = over > 0 and -(BAR_W + 4) or -1
  for i = 1, m.count do
    local r = m.rows[i]
    r:SetPoint("TOPRIGHT", right, -(1 + (i - 1) * MENU_ROW))
    local item = items[m.offset + i]
    r.value = item[2]
    -- an item of the user's own has a pencil and a bin; the bin asks once before it deletes
    local own = owner.opts.canEdit and owner.opts.canEdit(item[2]) or false
    local asking = own and m.sure == item[2]
    if own and not r.edit then RowIcons(m, r) end
    if r.edit then
      r.edit:SetShown(own)
      r.del:SetShown(own)
      r.edit.tex:SetVertexColor(H(th.dim))
      r.del.tex:SetVertexColor(H(asking and "FFFFFF" or th.dim))
      r.del.bg:SetColor(0.78, 0.14, 0.14, asking and 1 or 0)
    end
    r.fs:SetPoint("RIGHT", own and -40 or -4, 0)
    -- a list of fonts shows each name in its own font
    ShowInFont(r.fs, asking and ("Delete " .. item[1] .. "?") or item[1],
      (owner.opts.fonts and FontOf(item[2])) or ns.FontPath())
    r.picked = item[2] == cur
    r.fs:SetTextColor(H(asking and "FF6B6B" or r.picked and th.text or th.dim))
    if r.picked then r.bg:SetColor(unpack(th.activebg)) else r.bg:SetColor(0, 0, 0, 0) end
    r.bg.place()
    r.hover.place()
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

local OpenMenu, ScrollMenu           -- defined below

local function IconTip(b, title, text)
  GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
  GameTooltip:SetText(title)
  if text then GameTooltip:AddLine(text, 0.7, 0.7, 0.7, true) end
  GameTooltip:Show()
end

function RowIcons(m, r)
  local function icon(file, x, tip, onClick)
    local b = CreateFrame("Button", nil, r)
    b:SetSize(17, 16)
    b:SetPoint("RIGHT", x, 0)
    b.bg = ns.Back(b)
    b.bg:SetColor(0, 0, 0, 0)
    ns.Back(b, "HIGHLIGHT"):SetColor(1, 1, 1, 0.14)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetTexture(MEDIA .. file)
    b.tex:SetSize(12, 12)
    b.tex:SetPoint("CENTER")
    b:SetScript("OnClick", function()
      GameTooltip:Hide()
      if m.owner then onClick(m.owner, r.value) end
    end)
    b:SetScript("OnEnter", function(self) tip(self, r.value) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
  end
  r.edit = icon("pencil.tga", -20, function(b) IconTip(b, "Edit") end, function(owner, value)
    CloseMenu()
    owner.opts.onEdit(value)
    Refresh()
  end)
  r.del = icon("trash.tga", -2, function(b, value)
    if m.sure == value then IconTip(b, "Click again to delete") else IconTip(b, "Delete") end
  end, function(owner, value)
    if m.sure ~= value then
      m.sure = value
      MenuFill(m)
      return IconTip(r.del, "Click again to delete")
    end
    -- the list stays open where it was, one shorter
    local offset = m.offset
    CloseMenu()
    owner.opts.onDelete(value)
    Refresh()
    OpenMenu(owner)
    ScrollMenu(m, offset)
  end)
end

-- One row of the list. Rows are made the first time a list is long enough to need them.
local function MenuRow(m, i)
  local r = CreateFrame("Button", nil, m)
  r:SetHeight(MENU_ROW)
  r:SetPoint("TOPLEFT", 1, -(1 + (i - 1) * MENU_ROW))
  r:SetPoint("TOPRIGHT", -1, -(1 + (i - 1) * MENU_ROW))
  r.bg = ns.Back(r)
  r.hover = ns.Back(r, "HIGHLIGHT")
  r.hover:SetColor(1, 1, 1, 0.08)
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
    if m.sure == self.value then m.sure = nil; return MenuFill(m) end   -- clicking "Delete x?" keeps it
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

function ScrollMenu(m, offset)
  if not m.owner then return end
  offset = max(0, min(offset, #m.items - m.count))
  if offset == m.offset then return end
  m.offset = offset
  MenuFill(m)
end

local function CursorY(frame)
  return select(2, GetCursorPosition()) / frame:GetEffectiveScale()
end

-- Drag the thumb, or click the track above or below it for a page. (The wheel works too.)
local function MenuBar(m)
  local bar = CreateFrame("Button", nil, m)
  bar:SetWidth(BAR_W)
  bar:SetPoint("TOPRIGHT", -2, -2)
  bar:SetPoint("BOTTOMRIGHT", -2, 2)
  bar.track = bar:CreateTexture(nil, "BACKGROUND")
  bar.track:SetAllPoints()
  local thumb = CreateFrame("Button", nil, bar)
  thumb:SetWidth(BAR_W)
  thumb.tex = thumb:CreateTexture(nil, "ARTWORK")
  thumb.tex:SetAllPoints()
  m.bar, m.thumb = bar, thumb
  bar:SetScript("OnClick", function()
    local top = m.thumb:GetTop()
    if not top then return end
    ScrollMenu(m, m.offset + (CursorY(m) > top and -m.count or m.count))
  end)
  thumb:SetScript("OnMouseDown", function() m.drag = { y = CursorY(m), offset = m.offset } end)
  thumb:SetScript("OnMouseUp", function() m.drag = nil end)
  m:SetScript("OnUpdate", function(self)
    local d = self.drag
    if not d then return end
    if not IsMouseButtonDown("LeftButton") then self.drag = nil; return end
    if self.travel > 0 then
      local rows = (d.y - CursorY(self)) / self.travel * (#self.items - self.count)
      ScrollMenu(self, d.offset + floor(rows + 0.5))
    end
  end)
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
  -- fully solid, so what is behind it never shows through the choices (colored each time it
  -- opens, in MenuFill)
  m.box = ns.RoundBox(m, "row", nil, { 0, 0, 0, 1 })
  MenuBar(m)
  m:SetScript("OnMouseWheel", function(self, delta) ScrollMenu(self, (self.offset or 0) - delta) end)
  m:SetScript("OnHide", function(self) self.drag = nil; catcher:Hide() end)
  return m
end

function OpenMenu(owner)
  local m = BuildMenu()
  if m:IsShown() then CloseMenu() end
  m.sure = nil
  local items = owner.items()
  if #items == 0 then return end
  m.owner, m.items = owner, items
  -- A list opens below its button, as far as the screen's edge, and scrolls from there. Only a
  -- button so low that not even a few rows fit under it opens upwards.
  local rows = owner.opts.all and #items or min(#items, MENU_MAX)
  local es = owner:GetEffectiveScale() / UIParent:GetEffectiveScale()
  local low, high = owner:GetBottom(), owner:GetTop()
  local fit = floor(((low and low * es or UIParent:GetHeight() / 2) - 5) / MENU_ROW)
  local up = high ~= nil and fit < min(rows, MENU_LEAST)
  if up then fit = floor((UIParent:GetHeight() - high * es - 5) / MENU_ROW) end
  m.count = min(rows, max(1, fit))
  for i = #m.rows + 1, m.count do MenuRow(m, i) end
  local cur = owner.getter()
  local at = 1
  for i, item in ipairs(items) do if item[2] == cur then at = i end end
  m.offset = max(0, min(at - 1 - floor(m.count / 2), #items - m.count))
  for i, r in ipairs(m.rows) do r:SetShown(i <= m.count) end
  local height = m.count * MENU_ROW + 2
  m:SetSize(max(owner:GetWidth(), 110), height)
  m.box:Place()
  m:ClearAllPoints()
  if up then
    m:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 1)
  else
    m:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -1)
  end
  MenuFill(m)
  m.catcher:Show()
  m:Show()
end

-- A button showing the current choice; clicking it opens the list. `list` is a table or a
-- function giving one. opts: dot(value) -> hex color for a dot in front of each item;
-- onEnter(value, row) / onLeave() as the pointer moves over the list (the theme preview).
local function Dropdown(parent, x, y, width, list, getter, setter, opts)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width, 19)
  b:SetPoint("TOPLEFT", x, -y)
  b.opts, b.getter, b.setter = opts or {}, getter, setter
  b.items = function() return type(list) == "function" and list() or list end
  b.bg = ns.Back(b)
  b.hover = ns.Back(b, "HIGHLIGHT")
  b.hover:SetColor(1, 1, 1, 0.06)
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
    b.bg:SetColor(unpack(th.inbg))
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
-- opts: arrows, tip, dot, onEnter, onLeave, width (for long names)
local CHOICE_W = 150

local function Choice(parent, y, text, list, getter, setter, opts)
  opts = opts or {}
  local CHOICE_W = opts.width or CHOICE_W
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
  local dd = Dropdown(parent, x0, y, CHOICE_W, list, getter, setter, opts)
  -- A long name takes room from its dropdown, never runs under it. (Fitted again on every
  -- refresh: the chat font, which these use, may have changed.)
  local function fit()
    local room = INNER_W - CHOICE_W - 6
    fs:SetWidth(0)                                       -- measure it unclipped
    local need = math.ceil(fs:GetStringWidth() or 0) + 2
    local width = CHOICE_W
    if need > room then width = max(100, CHOICE_W - (need - room)) end
    lab:SetWidth(INNER_W - width - 6)
    fs:SetWidth(INNER_W - width - 6)                     -- cut short if even that isn't enough
    fs:SetWordWrap(false)
    dd:SetWidth(width)
    dd:ClearAllPoints()
    dd:SetPoint("TOPLEFT", PANEL_W - 12 - width, -y)
    dd.bg.place()
    dd.hover.place()
  end
  OnRefresh(fit)
  fit()
  return dd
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

-- for the "Custom theme" box (CustomTheme.lua), which is laid out like a settings page
ns.SettingsKit = {
  W = PANEL_W, H = PANEL_H, Choice = Choice, Slider = Slider, OnRefresh = OnRefresh, Tooltip = Tooltip,
  Panel = function() return S.panel end, CloseMenu = function() CloseMenu() end,
}

local function Redraw()
  ns.RenderAll()
  if ns.W.membersShown then ns.RefreshMembers() end
end

-- ---------------------------------------------------------------------------
-- Theme preview: a small picture of the chat window in a theme's colors, shown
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
    local guild, whisper = th.guild or Chat("GUILD", "40ff40"), Chat("WHISPER", "ff80ff")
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
    Write("line2", th.guild or th.text, "   Raid at 8, bring flasks")
    Write("line3", th.text, Who("ROGUE", "8:05", "Vexa"))
    Write("line4", th.text, "   |cff" .. th.gold .. "Aria|r, you coming?")
    Write("line5", th.text, Who("DRUID", "8:06", "Aria"))
    Write("line6", th.mine or whisper, "   wouldn't miss it")
    Write("jumpText", th.onAccent, "Jump to present")
    Write("placeholder", th.faint, "")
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
  local preview = NewPreview(UIParent)             -- beside the drawer, which would clip it
  S.preview = preview
  local function themes()                    -- the match and custom themes come and go
    local out = {}
    for _, key in ipairs(ns.THEME_ORDER) do out[#out + 1] = { ns.THEMES[key].label, key } end
    return out
  end
  -- a saved theme that is gone (its addon switched off) is drawn as Dark, so say Dark
  Choice(p, y, "Theme", themes, function() return ns.THEMES[cfg.theme] and cfg.theme or "dark" end, function(v)
    ns.Set("theme", v)
    ns.ApplyTheme()
  end, {
    arrows = true,
    width = 200,
    all = true,                              -- every theme at once: a scrolled one is easily missed
    dot = function(key) return ns.THEMES[key].accent end,
    onEnter = function(key, row) ShowPreview(preview, key, row) end,       -- point at one to preview it
    onLeave = function() preview:Hide() end,
    canEdit = function(key) return ns.IsSavedTheme(key) end,             -- pencil and bin on saved ones
    onEdit = function(key) ns.OpenThemeBuilder(key) end,
    onDelete = function(key) ns.DeleteTheme(key) end,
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

  y = y + 46

  -- colors given to single chats; picking one is done on the chat itself
  Label(p, "Chat colors", y)
  Hint(p, "Right-click a chat in the list to give it a color of its own.", y + 18)
  local sure = false
  local all
  all = ns.MiniButton(p, "Reset all", 64, 16, function()
    if not sure then                          -- two clicks: there is no getting them back
      sure = true
      return all.fs:SetText("Sure?")
    end
    sure = false
    ns.ResetChatColors()
    Refresh()
  end, "Every chat back to its usual color")
  all:SetPoint("TOPRIGHT", -10, -(y - 2))
  OnRefresh(function()
    sure = false
    all.fs:SetText("Reset all")
    all:SetShown(next(cfg.chatColors) ~= nil)
  end)

  -- the way into the "Custom theme" box, at the foot of the page
  local build = CreateFrame("Button", nil, p)
  build:SetSize(INNER_W, 24)
  build:SetPoint("BOTTOMLEFT", 12, 12)
  build.bg = ns.Back(build)
  build.hover = ns.Back(build, "HIGHLIGHT")
  build.hover:SetColor(1, 1, 1, 0.12)
  build.fs = FS(build, 12, "onAccent", "")
  build.fs:SetPoint("CENTER")
  build.fs:SetText("Build your own theme...")
  build:SetScript("OnClick", function() preview:Hide(); ns.OpenThemeBuilder() end)
  Tooltip(build, "Custom theme", "Pick your own colors. Starts from the theme you have on now, or from your saved custom theme.")
  S.buildTheme = build
  OnRefresh(function() build.bg:SetColor(H(ns.Theme().accent)) end)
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
  Toggle(p, y, "Smooth chat movement", function() return cfg.smooth ~= false end,
    function(v) ns.Set("smooth", v and true or false) end,
    "New messages glide into place instead of jumping, including the ones you send. Turn it off for the plain way.")
  y = y + 24
  Slider(p, y, "Glide time", 40, 600, 10,
    function() return cfg.smoothMs or 200 end,
    function(v) ns.Set("smoothMs", floor(v / 10 + 0.5) * 10) end,
    function(v) return floor(v / 10 + 0.5) * 10 .. " ms" end,
    function() ns.GlidePreview() end)
  y = y + 36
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
  b.bg = ns.Back(b)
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
  b.bg:SetColor(unpack(picked and th.activebg or th.inbg))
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

  local back = ns.Rounded(parent, "BACKGROUND", 0, "inbg", "tab")
  local outline = {}                                 -- the edges: only while corners are square
  local function place()
    ns.PlaceRounded(back, parent, x0, y, cw * #cols, height)
    local square = ns.RadiusOf(back) < 1
    for _, line in ipairs(outline) do line:SetShown(square) end
  end
  for i = 0, #cols do                                -- column lines, including both edges
    local line = parent:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT", x0 + i * cw, -y)
    line:SetSize(1, height)
    RegTex(line, "sep")
    if i == 0 or i == #cols then outline[#outline + 1] = line end
  end
  for r = 0, #rules do                                    -- row lines, under the headings too
    local line = parent:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT", x0, -(y + GRID_HEAD + r * GRID_ROW))
    line:SetSize(cw * #cols, 1)
    RegTex(line, "sep")
    if r == #rules then outline[#outline + 1] = line end
  end
  place()
  ns.OnCorners(place)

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

  -- for a window at the edge of the screen: which way the panels open
  Choice(p, y, "Side panels", {
    { "Automatic", "auto" }, { "Right", "right" }, { "Left", "left" },
  }, function() return cfg.panelSide end, function(v)
    ns.Set("panelSide", v)
    ns.ApplyPanelSide()
  end, { tip = "Which side of the window the search and recent speakers panels open on. Automatic opens them towards the middle of the screen: on the right for a window in the left half, on the left for one in the right half." })
  y = y + ROW
  Toggle(p, y, "Second window", function() return cfg.second end, function(v) ns.SetSecondWindow(v) end,
    "An extra window you can put anywhere. Click its title to choose which chats and feeds show in it. You only read there: typing stays in the main window.")
  y = y + 24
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

-- ---------------------------------------------------------------------------
-- The Feeds tab: your own feeds, the ready-made ones and, behind "Sorting", where each
-- kind of message goes.
-- ---------------------------------------------------------------------------
local OWN_ROWS, OWN_ROW = 5, 32          -- your feeds on screen at once; the wheel reaches the rest

local READY = {
  { "loot", "Loot & rewards", "Loot, money, XP and reputation." },
  { "system", "System", "System messages." },
  { "mentions", "Mentions", "Copies of messages with your name. The original stays where it was said." },
  { "watch", "Watch", "Copies of public messages with your alert words (Settings > Alerts)." },
  { "boss", "Boss & warnings", "Boss messages and raid warnings." },
  { "quests", "Quests", "Quests you accept, make progress on and finish." },
  { "rolls", "Loot rolls", "Need, greed and pass rolls, and who won." },
  { "auction", "Auction house", "Auction notices." },
}

local function Push(parent, width, text, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width, 22)
  b.bg = ns.Back(b)
  b.fs = FS(b, 11, "text", "")
  b.fs:SetPoint("CENTER")
  b.fs:SetJustifyH("CENTER")
  b.fs:SetText(text)
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", function(self) self.bg:SetColor(unpack(ns.Theme().activebg)) end)
  b:SetScript("OnLeave", function(self) self.bg:SetColor(unpack(ns.Theme().inbg)) end)
  OnRefresh(function() b.bg:SetColor(unpack(ns.Theme().inbg)) end)
  return b
end

local function RowButton(parent, file, x, title, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(20, 20)
  b:SetPoint("RIGHT", x, 0)
  ns.Back(b, "HIGHLIGHT"):SetColor(1, 1, 1, 0.14)
  b.tex = b:CreateTexture(nil, "ARTWORK")
  b.tex:SetTexture(MEDIA .. file)
  b.tex:SetSize(12, 12)
  b.tex:SetPoint("CENTER")
  b:SetScript("OnClick", function(self)
    GameTooltip:Hide()
    onClick(self:GetParent())
  end)
  b:SetScript("OnEnter", function(self) IconTip(self, title(self:GetParent())) end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

-- "Where should each kind of message go?"
local function SortingView(p, back)
  Push(p, 70, "< Back", back):SetPoint("TOPLEFT", 12, -2)
  Hint(p, "Where should each kind of message go?", 32)
  local y = 48
  y = y + RadioGrid(p, y, FEED_COLS, ns.FEED_RULES,
    function(rule) return ns.FeedTarget(rule.id) end,
    function(rule, v)
      ns.SetEntry("feeds", rule.id, v)
      ns.SyncFeeds()                         -- the Boss feed comes and goes with its rule
      Refresh()
    end)
  Hint(p, "Applies to new messages. Hidden ones are still saved.", y + 4)
end

function PAGES.feeds(page)
  local home, sorting = CreateFrame("Frame", nil, page), CreateFrame("Frame", nil, page)
  home:SetAllPoints()
  sorting:SetAllPoints()
  sorting:Hide()
  function S.FeedsHome()
    sorting:Hide()
    home:Show()
  end
  SortingView(sorting, function() S.FeedsHome(); Refresh() end)

  Label(home, "YOUR FEEDS", 4)
  local rows, offset = {}, 0
  local none = Hint(home, "None yet. A feed shows any mix of chats and ready-made feeds in one place.", 24)
  local Fill

  local function Row(i)
    local r = CreateFrame("Button", nil, home)
    r:SetSize(INNER_W, OWN_ROW - 2)
    r:SetPoint("TOPLEFT", 12, -(20 + (i - 1) * OWN_ROW))
    r.bg = ns.Back(r)
    r.sw = Switch(r)
    r.sw:SetPoint("LEFT", 6, 0)
    r.name = FS(r, 12, "text", "")
    r.name:SetPoint("TOPLEFT", 42, -2)
    r.name:SetSize(INNER_W - 94, 14)
    r.name:SetWordWrap(false)
    r.what = FS(r, 10, "faint", "")
    r.what:SetPoint("TOPLEFT", 42, -16)
    r.what:SetSize(INNER_W - 94, 12)
    r.what:SetWordWrap(false)
    r.del = RowButton(r, "trash.tga", -4,
      function(row) return S.sure == row.id and "Click again to delete" or "Delete" end,
      function(row)
        if S.sure ~= row.id then
          S.sure = row.id
          IconTip(row.del, "Click again to delete")
        else
          S.sure = nil
          ns.DeleteFeed(row.id)
        end
        Refresh()
      end)
    r.edit = RowButton(r, "pencil.tga", -28, function() return "Edit" end, function(row) ns.EditFeed(row.id) end)
    r:SetScript("OnClick", function(self)
      ns.SetHidden(self.key, not cfg.hidden[self.key])
      Refresh()
    end)
    Tooltip(r, "Show in the list", "Switch off to tuck a feed away without deleting it.")
    rows[i] = r
    return r
  end

  function Fill()
    local own = {}
    for _, def in ipairs(cfg.customFeeds) do
      if ns.CustomFeed("f:" .. tostring(def.id)) then own[#own + 1] = def end
    end
    offset = max(0, min(offset, #own - OWN_ROWS))
    none:SetShown(#own == 0)
    local th = ns.Theme()
    for i = 1, OWN_ROWS do
      local def, r = own[offset + i], rows[i]
      if def then
        r = r or Row(i)
        r.id, r.key = def.id, "f:" .. def.id
        local on = not cfg.hidden[r.key]
        r.bg:SetColor(unpack(th.inbg))
        r.sw:Set(on)
        r.name:SetText(def.name)
        r.name:SetTextColor(H(on and th.text or th.faint))
        r.what:SetText(ns.FeedSummary(def))
        r.what:SetTextColor(H(th.faint))
        r.edit.tex:SetVertexColor(H(th.dim))
        r.del.tex:SetVertexColor(H(S.sure == def.id and th.red or th.dim))
        r:Show()
      elseif r then
        r:Hide()
      end
    end
  end

  local new = Push(home, INNER_W, "+  New feed", function() ns.EditFeed(nil) end)
  new:SetPoint("TOPLEFT", 12, -184)
  Divider(home, 214)

  Label(home, "READY-MADE", 222)
  local half = INNER_W / 2
  local ready = {}
  for i, it in ipairs(READY) do
    local key = it[1]
    local b = CreateFrame("Button", nil, home)
    b:SetSize(half - 4, 20)
    b:SetPoint("TOPLEFT", 12 + ((i - 1) % 2) * half, -(240 + floor((i - 1) / 2) * 23))
    b.sw = Switch(b)
    b.sw:SetPoint("LEFT")
    b.fs = FS(b, 11, "text", "")
    b.fs:SetPoint("LEFT", 34, 0)
    b.fs:SetSize(half - 40, 14)
    b.fs:SetWordWrap(false)
    b.fs:SetText(it[2])
    b:SetScript("OnClick", function()
      ns.SetReadyListed(key, not ns.ReadyListed(key))
      Refresh()
    end)
    Tooltip(b, it[2], it[3])
    ready[i] = b
  end
  Divider(home, 336)
  local sort = Push(home, INNER_W, "Sorting: where each kind of message goes  >", function()
    home:Hide()
    sorting:Show()
    Refresh()
  end)
  sort:SetPoint("TOPLEFT", 12, -344)
  Hint(home, "Order your list on the Channels tab.", 370)

  home:EnableMouseWheel(true)
  home:SetScript("OnMouseWheel", function(_, delta)
    offset = offset - delta
    Fill()
  end)
  OnRefresh(function()
    Fill()
    local th = ns.Theme()
    for i, b in ipairs(ready) do
      local on = ns.ReadyListed(READY[i][1]) and true or false
      b.sw:Set(on)
      b.fs:SetTextColor(H(on and th.text or th.dim))
    end
  end)
end

-- ---------------------------------------------------------------------------
-- Making or changing one feed (covers the panel)
-- ---------------------------------------------------------------------------
local function PaintEditor()
  local ed = S.editor
  if not (ed and ed:IsShown()) then return end
  local th, draft = ns.Theme(), S.draft
  local used, y = 0, 64

  local channels = {}
  for _, choice in ipairs(ns.TopDrawerChoices(draft.keys)) do
    if choice.key:find("^ch:") then channels[#channels + 1] = { choice.key, choice.label } end
  end

  -- (no head: carries on under the one above, a little closer)
  local function section(head, list, cols)
    if head then
      head:ClearAllPoints()
      head:SetPoint("TOPLEFT", 12, -y)
      head:SetShown(#list > 0)
    end
    if #list == 0 then return end
    y = y + (head and 15 or -4)
    local width = (INNER_W - CHIP_GAP * (cols - 1)) / cols
    for i, part in ipairs(list) do
      used = used + 1
      local b = ed.chips[used]
      if not b then
        b = Chip(ed, 1, 0)
        b:SetScript("OnClick", function(self)
          if self.elsewhere then return end
          S.draft.keys[self.key] = not S.draft.keys[self.key] and true or nil
          S.warn = nil
          PaintEditor()
        end)
        b:SetScript("OnEnter", function(self)
          if not self.elsewhere then return end
          IconTip(self, self.name, "Sorting sends these to " .. self.elsewhere .. ". Change that with the Sorting button.")
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        ed.chips[used] = b
      end
      b.key, b.name = part[1], part[2]
      local to = ns.ReadyElsewhere(b.key)
      b.elsewhere = to and (to == "hidden" and "Hide" or (to == "loot" and "Loot") or "System") or nil
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", 12 + ((i - 1) % cols) * (width + CHIP_GAP), -(y + floor((i - 1) / cols) * CHIP_ROW))
      b:SetWidth(width)
      b.fs:SetWidth(width - 18)
      b.bg.place()                                 -- chips are reused at other widths
      PaintChip(b, part[2], draft.keys[b.key] and not to and true or false)
      if to then b.fs:SetTextColor(H(th.faint)) end
      b:Show()
    end
    y = y + math.ceil(#list / cols) * CHIP_ROW + 7
  end

  section(ed.heads[1], ns.FEED_CHATS, 3)
  section(nil, ns.FEED_WHISPERS, 1)
  section(ed.heads[2], channels, #channels > 10 and 3 or 2)
  section(ed.heads[3], ns.FEED_READY, 3)
  for i = used + 1, #ed.chips do ed.chips[i]:Hide() end

  ed.note:ClearAllPoints()
  ed.note:SetPoint("TOPLEFT", 12, -y)
  ed.note:SetText(S.warn or "Whispers always stay in their own chats too.")
  ed.note:SetTextColor(H(S.warn and th.red or th.faint))
  y = y + 18
  ed.save:ClearAllPoints()
  ed.save:SetPoint("TOPLEFT", 12, -y)
  ed.cancel:ClearAllPoints()
  ed.cancel:SetPoint("TOPRIGHT", -12, -y)
  ed.title:SetText(draft.id and "Edit feed" or "New feed")
  ed.name:SetFont(ns.FontPath(), 12, "")
  ed.name:SetTextColor(H(th.text))
  ed.back:SetColor(unpack(th.inbg))
end

local function SaveDraft()
  local ed, draft = S.editor, S.draft
  local keys, any = {}, false
  for key, on in pairs(draft.keys) do
    if on then keys[key], any = true, true end
  end
  if not any then
    S.warn = "Pick at least one thing to show."
    return PaintEditor()
  end
  local new = not draft.id
  local key = ns.SaveFeed(draft.id, ed.name:GetText(), keys)
  ed:Hide()
  if new then ns.SetActive(key) end            -- so you see what you made
  Refresh()
end

local function BuildEditor()
  if S.editor then return S.editor end
  local ed = CreateFrame("Frame", "BlizzcordFeedEditor", S.panel)
  S.editor = ed
  ed:SetAllPoints(S.panel)
  ed:SetFrameLevel(S.panel:GetFrameLevel() + 30)
  ed:EnableMouse(true)
  ed:Hide()
  ns.RoundBox(ed, "win", "solid", "accentfill")
  ed.title = FS(ed, 13, "text", "")
  ed.title:SetPoint("TOPLEFT", 12, -9)
  ns.MiniButton(ed, "x", 20, 18, function() ed:Hide() end, "Close"):SetPoint("TOPRIGHT", -4, -5)

  local label = FS(ed, 12, "text", "")
  label:SetPoint("TOPLEFT", 12, -38)
  label:SetText("Name")
  local name = CreateFrame("EditBox", nil, ed)
  ed.name = name
  name:SetPoint("TOPLEFT", 58, -33)
  name:SetSize(INNER_W - 46, 22)
  name:SetAutoFocus(false)
  name:SetMaxLetters(24)
  name:SetFont(ns.FontPath(), 12, "")
  name:SetTextInsets(7, 7, 0, 0)
  ed.back = ns.Back(name)
  name:SetScript("OnEnterPressed", SaveDraft)
  name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

  ed.heads = {}
  for i, text in ipairs({ "CHATS", "CHANNELS", "FEEDS" }) do
    ed.heads[i] = FS(ed, 10, "faint", "")
    ed.heads[i]:SetText(text)
  end
  ed.chips = {}
  ed.note = FS(ed, 10, "faint", "")
  ed.note:SetWidth(INNER_W)
  ed.save = Push(ed, (INNER_W - 8) / 2, "Save", SaveDraft)
  ed.cancel = Push(ed, (INNER_W - 8) / 2, "Cancel", function() ed:Hide() end)

  -- it goes away with the settings, and stays away
  ed:SetScript("OnHide", function(self)
    self.name:ClearFocus()
    if self:IsShown() then self:Hide() end
  end)
  OnRefresh(PaintEditor)
  ns.ApplyColors()          -- made after the theme was applied: color its text now
  return ed
end

function S.OpenEditor(id)
  local def = id and ns.CustomFeed("f:" .. id)
  local keys = {}
  for key, on in pairs(def and def.keys or {}) do keys[key] = on or nil end
  S.draft, S.warn, S.sure = { id = def and def.id, keys = keys }, nil, nil
  local ed = BuildEditor()
  CloseMenu()
  ed.name:SetText(def and def.name or "")
  ed:Show()
  Refresh()
  if not def then ed.name:SetFocus() end
end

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

-- ---------------------------------------------------------------------------
-- "External bar settings", at the foot of Alerts: the entry on a bar addon (Broker.lua),
-- and the little window that picks what it counts.
-- ---------------------------------------------------------------------------
local BAR_HELP = {
  "Left-click the bar entry: opens your newest unread whisper. With none waiting, it just brings Blizzcord up.",
  "Left-click a row in its list: opens that chat.",
  "Right-click a row: Blizzcord's menu for it.",
}

local function PickBarColor(key, done)
  local picker = _G.ColorPickerFrame
  if not picker then return end
  picker:Hide()
  local before = cfg[key]
  local r, g, b = H(before)
  local function set(hex)
    if hex:lower() == cfg[key]:lower() then return end     -- opening it is not a choice
    ns.Set(key, hex)
    ns.BarChanged()
    done()
  end
  local function live() set(ns.RGB2Hex(picker:GetColorRGB())) end
  local function cancel() set(before) end
  picker:SetFrameStrata("FULLSCREEN_DIALOG")
  if picker.SetupColorPickerAndShow then
    picker:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false, swatchFunc = live, cancelFunc = cancel })
  else
    picker.func, picker.cancelFunc, picker.hasOpacity = live, cancel, false
    picker:SetColorRGB(r, g, b)
    picker:Show()
  end
end

-- { heading, color setting, { { pick, name }, ... } }
local function BarChoices()
  local channels = {}
  for _, c in ipairs(ns.GroupList("Channels", true)) do
    channels[#channels + 1] = { c.key, c.key == "chx" and "Other channels" or c.label }
  end
  return {
    { "Adds to the whisper number", "barWhisper", { { "whisper", "Whispers" }, { "bnet", "Battle.net" } } },
    { "Adds to the guild number", "barGuild", { { "guild", "Guild" }, { "officer", "Officers" } } },
    { "Adds to the channel number", "barChannel", channels },
    { "Other chats, also in the channel number", nil,
      { { "party", "Party" }, { "raid", "Raid" }, { "instance", "Instance" }, { "say", "Say" } } },
  }
end

local function PaintPicks()
  local w = S.picks
  if not (w and w:IsShown()) then return end
  local th = ns.Theme()
  local y, used, heads = 38, 0, 0
  local width = (INNER_W - CHIP_GAP) / 2
  for _, part in ipairs(BarChoices()) do
    local choices = part[3]
    if #choices > 0 then
      heads = heads + 1
      local head = w.heads[heads]
      if not head then
        head = FS(w, 11, "dim", "")
        w.heads[heads] = head
      end
      head:ClearAllPoints()
      head:SetPoint("TOPLEFT", 12, -y)
      head:SetText(part[1])
      head:SetTextColor(H(part[2] and cfg[part[2]] or th.dim))
      head:Show()
      y = y + 16
      for i, choice in ipairs(choices) do
        used = used + 1
        local b = w.chips[used]
        if not b then
          b = Chip(w, 1, 0)
          b:SetScript("OnClick", function(self)
            ns.SetEntry("barPicks", self.pick, not ns.BarPicked(self.pick))
            ns.BarChanged()
            PaintPicks()
          end)
          w.chips[used] = b
        end
        b.pick = choice[1]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 12 + ((i - 1) % 2) * (width + CHIP_GAP), -(y + floor((i - 1) / 2) * CHIP_ROW))
        b:SetWidth(width)
        b.fs:SetWidth(width - 18)
        b.bg.place()                                 -- chips are reused at other widths
        PaintChip(b, choice[2], ns.BarPicked(choice[1]))
        b:Show()
      end
      y = y + math.ceil(#choices / 2) * CHIP_ROW + 8
    end
  end
  for i = heads + 1, #w.heads do w.heads[i]:Hide() end
  for i = used + 1, #w.chips do w.chips[i]:Hide() end
  w.note:ClearAllPoints()
  w.note:SetPoint("TOPLEFT", 12, -y)
  w.done:ClearAllPoints()
  w.done:SetPoint("TOPLEFT", 12 + (INNER_W - 136) / 2, -(y + 46))
  w:SetHeight(y + 46 + 22 + 12)
  w.box:Place()
end

local function BuildPicks()
  if S.picks then return S.picks end
  local w = CreateFrame("Frame", "BlizzcordBarPicks", UIParent)
  S.picks = w
  w:SetFrameStrata("DIALOG")
  w:SetFrameLevel(S.panel:GetFrameLevel() + 20)
  w:SetSize(PANEL_W, 300)
  w:SetClampedToScreen(true)
  w:SetMovable(true)
  w:EnableMouse(true)
  w:Hide()
  if _G.UISpecialFrames then tinsert(UISpecialFrames, "BlizzcordBarPicks") end    -- Esc closes it

  w.box = ns.RoundBox(w, "win", "panel", "border")
  w.box:Wash(0.85)
  local title = FS(w, 13, "text", "")
  title:SetPoint("TOPLEFT", 12, -9)
  title:SetText("What counts on the bar")
  local drag = CreateFrame("Frame", nil, w)
  drag:SetPoint("TOPLEFT")
  drag:SetPoint("TOPRIGHT", -28, 0)
  drag:SetHeight(28)
  drag:EnableMouse(true)
  drag:RegisterForDrag("LeftButton")
  drag:SetScript("OnDragStart", function() w:StartMoving() end)
  drag:SetScript("OnDragStop", function() w:StopMovingOrSizing() end)
  ns.MiniButton(w, "x", 20, 18, function() w:Hide() end, "Close"):SetPoint("TOPRIGHT", -4, -5)
  local sep = w:CreateTexture(nil, "BORDER")
  sep:SetPoint("TOPLEFT", 0, -30)
  sep:SetPoint("TOPRIGHT", 0, -30)
  sep:SetHeight(1)
  RegTex(sep, "sep")

  w.heads, w.chips = {}, {}
  w.note = Hint(w, "Hidden chats never count. A muted chat counts only when someone says your name. Channels you join later start ticked.", 0)
  w.done = Push(w, 136, "Done", function() w:Hide() end)
  OnRefresh(PaintPicks)
  ns.ApplyColors()          -- made after the theme was applied: color its text now
  return w
end

local function TogglePicks()
  local w = BuildPicks()
  if w:IsShown() then return w:Hide() end
  -- beside the settings, on the side away from the chat
  local mine, win = S.panel:GetCenter(), ns.W.win and ns.W.win:GetCenter()
  w:ClearAllPoints()
  if mine and win and mine < win then
    w:SetPoint("TOPRIGHT", S.panel, "TOPLEFT", -8, 0)
  else
    w:SetPoint("TOPLEFT", S.panel, "TOPRIGHT", 8, 0)
  end
  w:Show()
  PaintPicks()
end

local function BarSettings(p, y)
  -- a file added by an update loads only after the game is restarted, not on /reload
  if not ns.BarPresent then return end
  local line = p:CreateTexture(nil, "BORDER")
  line:SetPoint("TOPLEFT", 12, -y)
  line:SetSize(INNER_W, 1)
  RegTex(line, "sep")

  local box = CreateFrame("Frame", nil, p)
  box:SetPoint("TOPLEFT", 0, -(y + 5))
  box:SetSize(PANEL_W, 60)
  Label(box, "External bar settings", 0)

  local controls, swatches = {}, {}
  local function PaintSwatches()
    for _, s in ipairs(swatches) do
      local r, g, b = H(cfg[s.key])
      s.color:SetColorTexture(r, g, b, 1)
    end
  end
  local step = INNER_W / #ns.BAR_COLORS
  for i, group in ipairs(ns.BAR_COLORS) do
    local b = CreateFrame("Button", nil, box)
    b:SetSize(step, 16)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * step, -16)
    local fs = FS(b, 11, "text", "")
    fs:SetPoint("LEFT")
    fs:SetText(group[1])
    local edge = b:CreateTexture(nil, "BORDER")
    edge:SetSize(28, 14)
    edge:SetPoint("LEFT", fs, "RIGHT", 6, 0)
    edge:SetColorTexture(0, 0, 0, 1)
    b.color = b:CreateTexture(nil, "ARTWORK")
    b.color:SetPoint("TOPLEFT", edge, "TOPLEFT", 1, -1)
    b.color:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT", -1, 1)
    b.key = group[2]
    b:SetScript("OnClick", function()
      PickBarColor(b.key, function() PaintSwatches(); PaintPicks() end)
    end)
    swatches[#swatches + 1] = b
    controls[#controls + 1] = b
  end

  local width = (INNER_W - 8) / 3
  local function button(i, text, onClick)
    local b = Push(box, width, text, onClick)
    b:SetHeight(20)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * (width + 4), -36)
    controls[#controls + 1] = b
    return b
  end
  button(1, "What counts", TogglePicks)
  local help = button(2, "How it works", function() end)
  help:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("How it works")
    for _, text in ipairs(BAR_HELP) do GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
  end)
  help:HookScript("OnLeave", function() GameTooltip:Hide() end)
  button(3, "Reset colors", function()
    for _, group in ipairs(ns.BAR_COLORS) do ns.Set(group[2], ns.DEFAULTS[group[2]]) end
    ns.BarChanged()
    PaintSwatches()
    PaintPicks()
  end)

  local note = Hint(p, "Needs a bar addon, such as Titan Panel.", y + 62)
  OnRefresh(function()
    local present = ns.BarPresent()
    box:SetAlpha(present and 1 or 0.35)          -- greyed out with nothing to show it on
    for _, c in ipairs(controls) do c:EnableMouse(present) end
    note:SetShown(not present)
    if not present and S.picks then S.picks:Hide() end
    PaintSwatches()
  end)
end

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
  ns.Back(box, "BACKGROUND", 0, "inbg")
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
  y = y + ROW + 8

  Label(p, "Where pop-ups appear", y)
  Buttons(p, y + 15, { { "Move pop-ups", "move" }, { "Back on the chat", "back" } }, function(v)
    if v == "move" then ns.MovePopups() else ns.ResetPopups() end
  end)

  BarSettings(p, y + 40)
end
-- ---------------------------------------------------------------------------
-- Panel
-- ---------------------------------------------------------------------------
local function ShowTab(id)
  if not S.pages[id] then id = "look" end
  CloseMenu()
  if S.editor then S.editor:Hide() end
  if S.picks and id ~= "alerts" then S.picks:Hide() end
  if S.FeedsHome then S.FeedsHome() end
  S.sure = nil
  ns.Set("settingsTab", id)
  for key, page in pairs(S.pages) do page:SetShown(key == id) end
  Refresh()
end

-- The tabs are separate boxes, each as wide as its name needs. A wide chat font gets a
-- smaller size here so all of them still fit.
local TAB_GAP, TAB_EDGE, TAB_PAD = 3, 6, 6

-- Each tab follows the theme's roundness, toned down; the mark under the open one stops
-- where the curve starts.
local function ShapeTabs()
  for _, b in pairs(S.tabs) do
    local w = b:GetWidth() or 0
    if w > 0 then
      ns.PlaceRounded(b.bg, b, 0, 0, w, 22)
      ns.PlaceRounded(b.hover, b, 0, 0, w, 22)
      local r = ns.RadiusOf(b.bg)
      b.line:ClearAllPoints()
      b.line:SetPoint("BOTTOMLEFT", r, 0)
      b.line:SetPoint("BOTTOMRIGHT", -r, 0)
    end
  end
end

local function LayoutTabs()  local avail = PANEL_W - TAB_EDGE * 2 - TAB_GAP * (#TABS - 1)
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
  ShapeTabs()
end

-- ---------------------------------------------------------------------------
-- The developer window (the "Dev" button in the settings title bar): experiments and the
-- sample-chat tools, kept apart from the everyday settings. It is its own window, so it can
-- stay open while you try things, and it moves by its title.
-- ---------------------------------------------------------------------------
local DEV_H = 308

-- A small indented checkbox: a choice that belongs to the switch above it.
local function SubCheck(parent, y, text, getter, setter, tip)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(INNER_W - 12, 18)
  b:SetPoint("TOPLEFT", 24, -y)
  local edge = b:CreateTexture(nil, "BORDER")
  edge:SetSize(13, 13)
  edge:SetPoint("LEFT")
  local inner = b:CreateTexture(nil, "ARTWORK")
  inner:SetSize(11, 11)
  inner:SetPoint("CENTER", edge)
  local mark = b:CreateTexture(nil, "OVERLAY")
  mark:SetSize(17, 17)
  mark:SetPoint("CENTER", edge)
  mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  b.fs = FS(b, 12, "text", "")
  b.fs:SetPoint("LEFT", edge, "RIGHT", 7, 0)
  b.fs:SetText(text)
  b:SetScript("OnClick", function()
    setter(not getter())
    Refresh()
  end)
  if tip then Tooltip(b, text, tip) end
  OnRefresh(function()
    local th = ns.Theme()
    local r, g, bl = H(th.faint)
    edge:SetColorTexture(r, g, bl, 1)
    r, g, bl = H(th.win)
    inner:SetColorTexture(r, g, bl, 1)
    mark:SetShown(getter() and true or false)
  end)
  return b
end

local function BuildDev()
  if S.dev then return S.dev end
  local w = CreateFrame("Frame", "BlizzcordDeveloper", UIParent)
  S.dev = w
  w:SetFrameStrata("DIALOG")
  w:SetFrameLevel(S.panel:GetFrameLevel() + 20)
  w:SetSize(PANEL_W, DEV_H)
  w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  w:SetClampedToScreen(true)
  w:SetMovable(true)
  w:EnableMouse(true)
  w:Hide()
  if _G.UISpecialFrames then tinsert(UISpecialFrames, "BlizzcordDeveloper") end    -- Esc closes it

  ns.RoundBox(w, "win", "panel", "border"):Wash(0.85)
  local title = FS(w, 13, "text", "")
  title:SetPoint("TOPLEFT", 12, -9)
  title:SetText("Developer")
  local drag = CreateFrame("Frame", nil, w)
  drag:SetPoint("TOPLEFT")
  drag:SetPoint("TOPRIGHT", -28, 0)
  drag:SetHeight(28)
  drag:EnableMouse(true)
  drag:RegisterForDrag("LeftButton")
  drag:SetScript("OnDragStart", function() w:StartMoving() end)
  drag:SetScript("OnDragStop", function() w:StopMovingOrSizing() end)
  local close = ns.MiniButton(w, "x", 20, 18, function() w:Hide() end, "Close")
  close:SetPoint("TOPRIGHT", -4, -5)

  local sep = w:CreateTexture(nil, "BORDER")
  sep:SetPoint("TOPLEFT", 0, -30)
  sep:SetPoint("TOPRIGHT", 0, -30)
  sep:SetHeight(1)
  RegTex(sep, "sep")

  local y = 38
  Hint(w, "Advanced settings, things still being tried, and the sample-chat tools.", y)
  y = y + 38
  Toggle(w, y, "Middle-click closes a chat", function() return cfg.middleClose end,
    function(v)
      ns.Set("middleClose", v and true or false)
      ns.ApplyMiddleClose()
    end,
    "Click a whisper, party, raid or instance chat in the channel list with the middle mouse button to close it, like a tab. It only listens while the mouse is over the list, so your key bindings work as usual everywhere else. Closing never deletes saved chat. A small x also shows on those rows when you hover them, whether this is on or not.")
  y = y + 22
  Toggle(w, y, "Show a typing cursor", function() return cfg.ownCaret ~= false end,
    function(v) ns.Set("ownCaret", v and true or false) end,
    "Draws a blinking bar in the input line where the text cursor is, so you can see where to fix a word. Turn it off if you see two cursors.")
  y = y + 22
  Toggle(w, y, "Input line on top", function() return cfg.inputTop end, function(v)
    ns.Set("inputTop", v and true or false)
    ns.ApplyInputPos()
  end, "Puts the input line where the title bar is, and the title bar at the bottom, with the channel list running between them. Try it and switch back if it feels odd.")
  y = y + 22
  Toggle(w, y, "Reverse chat flow", function() return cfg.flowDown end, function(v)
    ns.Set("flowDown", v and true or false)
    ns.ApplyFlow()
  end, "New messages come in at the top and push older ones down, in the chat, the activity panel and the second window. Try it and switch back if it feels odd.")
  y = y + 21
  for _, side in ipairs({ { "flowSkipActivity", "Not in the activity panel", "The activity panel" },
                          { "flowSkipSecond", "Not in the 2nd window", "The second window" } }) do
    local key = side[1]
    SubCheck(w, y, side[2], function() return cfg[key] end, function(v)
      ns.Set(key, v and true or false)
      if cfg.flowDown then ns.ApplyFlow() end
    end, side[3] .. " keeps new messages coming in at the bottom. Does nothing while Reverse chat flow is off.")
    y = y + 18
  end
  y = y + 3
  Toggle(w, y, "Show the game's chat", function() return not cfg.hideStock end,
    function(v)
      ns.Set("hideStock", not v)
      ns.HideStock(not v)
    end,
    "Shows the game's own chat windows alongside Blizzcord. The game doesn't let addons read the combat log, so this is the only way to see it. Move the window with Edit Mode (Esc > Edit Mode). You still type in Blizzcord's input line.")
  y = y + 24
  y = y + 6

  -- sample chat and a pretend instance (the same as /blizzcord test <kind>)
  local function Test(kind) ns.Safe(ns.RunTest, kind) end
  Label(w, "Test  (samples aren't saved; don't reply to them)", y)
  Buttons(w, y + 15, {
    { "Whisper", "whisper" }, { "Party", "party" }, { "Raid", "raid" }, { "All chat", "" },
  }, Test)
  Buttons(w, y + 39, { { "Enter instance", "enter" }, { "Leave instance", "leave" } }, Test)
  ns.ApplyColors()
  return w
end


local function Build()
  if S.built then return end
  -- the drawer: it widens out from the window's side and shows that much of the panel
  local pane = CreateFrame("Frame", "BlizzcordSettingsDrawer", UIParent)
  S.pane = pane
  pane:SetFrameStrata("DIALOG")
  pane:SetClipsChildren(true)
  pane:SetClampedToScreen(true)
  pane:SetSize(1, PANEL_H)
  pane:Hide()

  local p = CreateFrame("Frame", "BlizzcordSettings", pane)
  S.panel = p
  p:SetFrameStrata("DIALOG")
  p:SetSize(PANEL_W, PANEL_H)
  p:EnableMouse(true)
  p:Hide()
  p:SetScript("OnHide", function(self)
    if self:IsShown() then return end              -- only its surroundings are hidden just now
    S.held = nil
    CloseMenu()
    if S.preview then S.preview:Hide() end
    if S.picks then S.picks:Hide() end
    ns.SettingsGone()                              -- Esc
  end)

  ns.RoundBox(p, "win", "panel", "border"):Wash(0.85)
  local title = FS(p, 13, "text", "")
  title:SetPoint("TOPLEFT", 12, -9)
  title:SetText("Chat settings")
  local close = ns.MiniButton(p, "x", 20, 18, function() ns.SetSettingsShown(false) end, "Close")
  close:SetPoint("TOPRIGHT", -4, -5)
  local dev = CreateFrame("Button", nil, p)
  dev:SetSize(24, 18)
  dev:SetPoint("RIGHT", close, "LEFT", -4, 0)
  dev.bg = ns.Back(dev)
  dev.icon = dev:CreateTexture(nil, "ARTWORK")
  dev.icon:SetTexture(MEDIA .. "wrench.tga")
  dev.icon:SetSize(13, 13)
  dev.icon:SetPoint("CENTER")
  dev:SetScript("OnClick", function() ns.ToggleDeveloper() end)
  dev:SetScript("OnEnter", function(self)
    self.bg:SetColor(unpack(ns.Theme().activebg))
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Developer options")
    GameTooltip:AddLine("Advanced settings and experimental features (which may change or be removed), the switch for the game's own chat, and sample chat for trying things out.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  dev:SetScript("OnLeave", function(self)
    self.bg:SetColor(unpack(ns.Theme().inbg))
    GameTooltip:Hide()
  end)
  OnRefresh(function()
    dev.bg:SetColor(unpack(ns.Theme().inbg))
    dev.icon:SetVertexColor(H(ns.Theme().text))
  end)

  for _, t in ipairs(TABS) do
    local b = CreateFrame("Button", nil, p)
    b:SetHeight(22)
    b.bg = ns.Rounded(b, "BACKGROUND", 0, nil, "tab")
    b.fs = FS(b, 11, "dim", "")
    b.fs:SetPoint("CENTER")
    b.fs:SetJustifyH("CENTER")
    b.fs:SetText(t[2])
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetHeight(2)
    b.hover = ns.Rounded(b, "HIGHLIGHT", 0, nil, "tab")
    b.hover:SetColor(1, 1, 1, 0.06)
    b:SetScript("OnClick", function() ShowTab(t[1]) end)
    S.tabs[t[1]] = b

    local page = CreateFrame("Frame", nil, p)
    page:SetPoint("TOPLEFT", 0, -TOP)
    page:SetPoint("BOTTOMRIGHT")
    page:Hide()
    S.pages[t[1]] = page
    PAGES[t[1]](page)
  end
  ns.OnCorners(ShapeTabs)
  OnRefresh(function()
    local th = ns.Theme()
    LayoutTabs()
    for id, b in pairs(S.tabs) do
      local on = S.pages[id]:IsShown()
      b.bg:SetColor(unpack(on and th.activebg or th.inbg))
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

function ns.SettingsWidth() return PANEL_W end

-- Lay out the drawer. cur: how far it is out, in the window's own units; side: "LEFT" or
-- "RIGHT". It is as tall as the window, or as its pages need if that is more, and lines up
-- with the window's foot and reaches up. With the activity panel under the window, or no
-- room above, it lines up with the window's top and reaches down instead.
function ns.PlaceSettingsPane(cur, side)
  if not S.built then return end
  local pane, p, win = S.pane, S.panel, ns.W.win
  if cur <= 0 then
    pane:Hide()
    if not ns.W.settingsShown and p:IsShown() then p:Hide() end
    return
  end
  local ratio = (win:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
  if not S.held then
    local tall = max(PANEL_H, (win:GetHeight() or 0) * ratio)
    local below = ns.TopDrawerReach and ns.TopDrawerReach("DOWN") > 0
    local from = (below or (win:GetBottom() or 0) * ratio + tall > UIParent:GetHeight()) and "TOP" or "BOTTOM"
    pane:ClearAllPoints()
    if side == "RIGHT" then
      pane:SetPoint(from .. "LEFT", win, from .. "RIGHT", 0, 0)
    else
      pane:SetPoint(from .. "RIGHT", win, from .. "LEFT", 0, 0)
    end
    pane:SetHeight(tall)
    p:SetHeight(tall)
    p:ClearAllPoints()
    p:SetPoint(side == "RIGHT" and "TOPRIGHT" or "TOPLEFT")    -- its far edge leads the way out
  end
  pane:SetWidth(S.held and PANEL_W or max(1, cur * ratio))
  pane:Show()
end

-- Held: pinned to the screen where it is, instead of following the window.
function S.Hold()
  local l, b = S.pane:GetLeft(), S.pane:GetBottom()
  if not (l and b) then return end
  S.pane:ClearAllPoints()
  S.pane:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
  S.held = true
end

function S.Release()
  S.held = nil
  if not ns.W.scaleTo then ns.PlaceDrawer() end           -- otherwise once the window has settled
end

-- The drawer is rolling in: close what hangs off it.
function ns.SettingsLeft()
  S.held = nil
  CloseMenu()
  if S.preview then S.preview:Hide() end
  if S.picks then S.picks:Hide() end
end

function ns.CloseSettings()
  if S.built and S.panel:IsShown() then S.panel:Hide() end
end

-- A channel you left is no longer a pick in the feed being edited.
function ns.DropDraftKey(key)
  if S.draft and S.draft.keys then S.draft.keys[key] = nil end
end

-- Open the editor on one of your feeds (nil: a new one).
function ns.EditFeed(id)
  if not ns.SettingsOpen() then ns.ToggleSettings() end
  ShowTab("feeds")
  S.OpenEditor(id)
end

function ns.ToggleDeveloper()
  Build()
  local w = BuildDev()
  if w:IsShown() then
    w:Hide()
  else
    Refresh()
    w:Show()
  end
end

function ns.ToggleSettings()
  Build()
  if ns.W.settingsShown and S.panel:IsShown() then
    ns.SetSettingsShown(false)
  else
    if S.editor then S.editor:Hide() end      -- never left open from last time
    Refresh()
    S.panel:Show()
    ns.SetSettingsShown(true)
    ns.Wake()
  end
end

function ns.SettingsOpen()
  return S.built and ns.W.settingsShown and S.panel:IsShown()
end
