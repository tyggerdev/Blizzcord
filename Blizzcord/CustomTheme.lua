-- Blizzcord / CustomTheme
-- Two themes that are not fixed tables:
--   "Match EllesmereUI"  its accent and chat colors, asked of the installed addon while the
--                        game runs (none of its values or files are kept here)
--   "Custom"             built from nine colors in the box opened from Settings > Look
-- and any number of those saved under a name of your own.
-- Also here, for sharing the color picker: a color of its own for any one chat.

local _, ns = ...
local cfg = ns.cfg
local H = ns.Hex2RGB
local floor, max, min = math.floor, math.max, math.min

local SUITE_KEY, CUSTOM_KEY, SAVED = "eui", "custom", "saved:"

-- the colors a custom theme is made of, in the order the box lists them. An optional one may
-- be left unset, which leaves the game's own color.
local PARTS = {
  { "bg", "Background" }, { "bar", "Title bar and activity panel" }, { "accent", "Accent" },
  { "text", "Text" }, { "guild", "Guild text", optional = true }, { "mine", "Your messages", optional = true },
  { "border", "Border" },
  { "glow1", "Top glow" }, { "glow2", "Bottom glow" },
}

local function IsHex(v)
  return type(v) == "string" and v:match("^%x%x%x%x%x%x$") ~= nil
end

local function GameGuild()                   -- the game's guild chat color
  local info = _G.ChatTypeInfo and _G.ChatTypeInfo.GUILD
  return info and info.r and ns.RGB2Hex(info.r, info.g, info.b) or "40FF40"
end

-- the color a part shows as
local function GameMine()                    -- your own messages: the game's whisper pink
  local info = _G.ChatTypeInfo and _G.ChatTypeInfo.WHISPER
  return info and info.r and ns.RGB2Hex(info.r, info.g, info.b) or "FF80FF"
end

local function Part(s, key)
  return s[key] or (key == "guild" and GameGuild()) or (key == "mine" and GameMine()) or nil
end

-- ---------------------------------------------------------------------------
-- Color sums
-- ---------------------------------------------------------------------------
-- `a` moved part (t, 0..1) of the way to `b`
local function Mix(a, b, t)
  local r1, g1, b1 = H(a)
  local r2, g2, b2 = H(b)
  return ns.RGB2Hex(r1 + (r2 - r1) * t, g1 + (g2 - g1) * t, b1 + (b2 - b1) * t)
end

local function Linear(c)
  if c <= 0.03928 then return c / 12.92 end
  return ((c + 0.055) / 1.055) ^ 2.4
end

local function Brightness(hex)
  local r, g, b = H(hex)
  return 0.2126 * Linear(r) + 0.7152 * Linear(g) + 0.0722 * Linear(b)
end

-- 1 (the same) to 21 (black on white)
local function Contrast(a, b)
  local x, y = Brightness(a), Brightness(b)
  if x < y then x, y = y, x end
  return (x + 0.05) / (y + 0.05)
end

-- A whole theme from the few colors someone picks: the other shades are worked out, so text
-- stays readable on whatever was picked.
local function Make(label, s)
  local dark = Brightness(s.bg) < 0.4
  local ar, ag, ab = H(s.accent)
  local er, eg, eb = H(s.border)
  local on = Contrast(s.accent, "111214") >= Contrast(s.accent, "FFFFFF") and "111214" or "FFFFFF"
  return {
    label = label, icons = "modern", bga = s.alpha, wash = s.glow1, wash2 = s.glow2,
    win = s.bg, head = s.bar, rail = s.bar, hk = 1, rk = 1, ck = 1,
    border = { er, eg, eb, 1 }, sep = { er, eg, eb, 0.6 },
    hover = dark and { 1, 1, 1, 0.07 } or { 0, 0, 0, 0.07 },
    activebg = { ar, ag, ab, 0.18 },
    accent = s.accent, onAccent = on, onFrost = on, activebar = true,
    inbg = dark and { 0, 0, 0, 0.35 } or { 1, 1, 1, 0.45 },
    text = s.text, dim = Mix(s.text, s.bg, 0.38), faint = Mix(s.text, s.bg, 0.6),
    guild = s.guild,                         -- nil: the game's guild chat color
    mine = s.mine,                           -- nil: your messages stay whisper pink
    corners = s.corners,                     -- nil: the built in rounding
    listSize = s.listSize,                   -- nil: the channel list's standard text size
    gold = "FFD100", red = "E5484D",
  }
end

-- The other way round: the colors of a theme that already exists, to start building from.
local function FromTheme(key)
  if not ns.THEMES[key] or key == CUSTOM_KEY then key = "dark" end
  local th = ns.THEMES[key]
  local er, eg, eb, ea = th.border[1], th.border[2], th.border[3], th.border[4]
  return {
    base = key,
    bg = th.win,
    bar = Mix(th.win, th.head, min(th.hk, 1)),        -- see-through bars: the shade they show as
    accent = th.accent,
    text = th.text,
    guild = th.guild,
    mine = th.mine,
    border = Mix(th.win, ns.RGB2Hex(er, eg, eb), ea),
    glow1 = th.wash,
    glow2 = th.wash2,
    alpha = th.bga,
    corners = th.corners,
    listSize = th.listSize,
  }
end

local function Valid(s)
  if type(s) ~= "table" or type(s.alpha) ~= "number" then return false end
  for _, part in ipairs(PARTS) do
    local v = s[part[1]]
    if not (IsHex(v) or (v == nil and part.optional)) then return false end
  end
  return true
end

-- Listed in the dropdown (and /blizzcord theme) only while it exists.
local function List(key, on)
  for i, k in ipairs(ns.THEME_ORDER) do
    if k == key then
      if not on then table.remove(ns.THEME_ORDER, i) end
      return
    end
  end
  if on then ns.THEME_ORDER[#ns.THEME_ORDER + 1] = key end
end

local function RefreshCustom()
  local ok = Valid(cfg.custom)
  ns.THEMES[CUSTOM_KEY] = ok and Make("Custom", cfg.custom) or nil
  List(CUSTOM_KEY, ok)
end

-- ---------------------------------------------------------------------------
-- Saved themes (cfg.saved): each is a set of colors with a name
-- ---------------------------------------------------------------------------
local function SavedName(key)                -- the name part of a saved theme's key
  if type(key) == "string" and key:sub(1, #SAVED) == SAVED then return key:sub(#SAVED + 1) end
end

local function FindSaved(name)
  if not name or name == "" then return end
  local low = name:lower()
  for i, s in ipairs(cfg.saved) do
    if type(s.name) == "string" and s.name:lower() == low then return i, s end
  end
end

-- the saved themes as listed, with the unsaved "Custom" last
local function RefreshOwn()
  for i = #ns.THEME_ORDER, 1, -1 do
    local key = ns.THEME_ORDER[i]
    if SavedName(key) then
      table.remove(ns.THEME_ORDER, i)
      ns.THEMES[key] = nil
    end
  end
  List(CUSTOM_KEY, false)
  for _, s in ipairs(cfg.saved) do
    if Valid(s) and type(s.name) == "string" and s.name ~= "" then
      local key = SAVED .. s.name:lower()
      if not ns.THEMES[key] then
        ns.THEMES[key] = Make(s.name, s)
        ns.THEME_ORDER[#ns.THEME_ORDER + 1] = key
      end
    end
  end
  RefreshCustom()
end

-- ---------------------------------------------------------------------------
-- Match EllesmereUI
-- ---------------------------------------------------------------------------
local function SuiteColors()
  local e = _G.EllesmereUI
  if type(e) ~= "table" or type(e.GetAccentColor) ~= "function" then return end
  local ok, ar, ag, ab = pcall(e.GetAccentColor)
  if not ok or type(ar) ~= "number" then return end
  -- its chat panel's background; without the chat module, its options panel's
  local db = _G._ECHAT_DB
  local chat = type(db) == "table" and db.profile and db.profile.chat
  local r, g, b, a
  if chat and type(chat.bgR) == "number" then r, g, b, a = chat.bgR, chat.bgG, chat.bgB, chat.bgAlpha end
  local style = e._STYLE
  if not r and type(style) == "table" and type(style.PANEL_BG_R) == "number" then
    r, g, b = style.PANEL_BG_R, style.PANEL_BG_G, style.PANEL_BG_B
  end
  local bg = r and ns.RGB2Hex(r, g, b) or "0C0D0F"
  return {
    bg = bg, bar = bg, accent = ns.RGB2Hex(ar, ag, ab), text = "FFFFFF", border = "FFFFFF",
    glow1 = bg, glow2 = bg, alpha = type(a) == "number" and max(0, min(a, 1)) or 0.8,
  }
end

local stamp                                  -- what the match theme was last made from

local function RefreshSuite()
  local s = SuiteColors()
  local now = s and (s.bg .. " " .. s.accent .. " " .. s.alpha) or ""
  if now == stamp then return false end
  stamp = now
  if s then
    local th = Make("Match EllesmereUI", s)
    th.border, th.sep = { 1, 1, 1, 0.07 }, { 1, 1, 1, 0.06 }      -- a thin, quiet edge
    ns.THEMES[SUITE_KEY] = th
  else
    ns.THEMES[SUITE_KEY] = nil               -- not installed: a saved choice falls back to Dark
  end
  List(SUITE_KEY, s ~= nil)
  return true
end

-- Called before the window is built.
function ns.RefreshLooks()
  RefreshSuite()
  RefreshOwn()
end

-- Follow its accent and chat background when they are changed in its options.
function ns.WatchSuite()
  if not RefreshSuite() then return end
  RefreshOwn()                             -- keeps the list in the same order
  if cfg.theme == SUITE_KEY then ns.ApplyTheme() end
end

if C_Timer.NewTicker then
  C_Timer.NewTicker(2, function() ns.Safe(ns.WatchSuite) end)
end

-- ---------------------------------------------------------------------------
-- A chat's own color (cfg.chatColors), for its entry in the list, its tags and its messages.
-- Right-click the chat. Nothing is stored until a color is picked.
-- ---------------------------------------------------------------------------
local redrawing = false
local function RedrawSoon()                   -- dragging the picker would redraw every step
  if redrawing then return end
  redrawing = true
  C_Timer.After(0.05, function()
    redrawing = false
    ns.ApplyTheme()
  end)
end

function ns.SetChatColor(key, hex)            -- nil: back to the game's (or the theme's)
  ns.SetEntry("chatColors", key, hex)
  ns.ApplyTheme()
end

function ns.ResetChatColors()
  ns.Set("chatColors", {})
  ns.ApplyTheme()
end

function ns.PickChatColor(key)
  local picker, conv = _G.ColorPickerFrame, ns.convs[key]
  if not (picker and conv) then return end
  picker:Hide()
  local before = cfg.chatColors[key]
  local start = before or ns.RGB2Hex(conv.color[1], conv.color[2], conv.color[3])
  local r, g, b = H(start)
  local function live()
    local hex = ns.RGB2Hex(picker:GetColorRGB())
    -- opening the picker, or leaving it where it was, is not a choice
    if not cfg.chatColors[key] and hex:lower() == start:lower() then return end
    ns.SetEntry("chatColors", key, hex)
    RedrawSoon()
  end
  local function cancel()
    ns.SetEntry("chatColors", key, before)
    RedrawSoon()
  end
  picker:SetFrameStrata("FULLSCREEN_DIALOG")
  if picker.SetupColorPickerAndShow then
    picker:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false, swatchFunc = live, cancelFunc = cancel })
  else
    picker.func, picker.cancelFunc, picker.hasOpacity = live, cancel, false
    picker:SetColorRGB(r, g, b)
    picker:Show()
  end
  -- beside the chat window, on whichever side has the screen's middle, so the result shows
  local win = ns.W.win
  local at = win and win:GetCenter()
  if at then
    picker:ClearAllPoints()
    if at < UIParent:GetWidth() / 2 then
      picker:SetPoint("LEFT", win, "RIGHT", 8, 0)
    else
      picker:SetPoint("RIGHT", win, "LEFT", -8, 0)
    end
  end
end

-- ---------------------------------------------------------------------------
-- The "Custom theme" box. It sits over the settings panel; the chat window itself is the
-- preview. Every pick is kept as it is made (as "Custom"); Save files it under a name.
-- ---------------------------------------------------------------------------
local box

-- Redrawing the window re-writes every line, too much for each step of a dragged color wheel.
local waiting = false
local function ApplySoon()
  RefreshCustom()
  ns.Set("theme", CUSTOM_KEY)                -- changed colors are not yet a saved theme's
  if box then box.note = nil end
  if waiting then return end
  waiting = true
  C_Timer.After(0.05, function()
    waiting = false
    ns.ApplyTheme()
  end)
end

-- Saved settings tables are replaced, never edited in place.
local function Copy(s)
  local t = {}
  for k, v in pairs(s) do t[k] = v end
  return t
end

local function SetPart(key, value)
  if not Valid(cfg.custom) then return end
  if key == "corners" then
    if (cfg.custom.corners or 12) == value then return end
  elseif key == "listSize" then
    if (cfg.custom.listSize or 12) == value then return end
  elseif key ~= "alpha" and Part(cfg.custom, key):lower() == value:lower() then return end
  ns.SetEntry("custom", key, value)
  ApplySoon()
end

local function Changed()
  for k, v in pairs(box.atOpen) do
    local now = cfg.custom[k]
    if type(v) == "string" and type(now) == "string" then v, now = v:lower(), now:lower() end
    if now ~= v then return true end
  end
  for k in pairs(cfg.custom) do
    if box.atOpen[k] == nil then return true end   -- an optional color, picked since
  end
  return cfg.bgAlpha ~= box.before.bgAlpha
end

local function ClosePicker()
  local picker = _G.ColorPickerFrame
  if box.picking and picker and picker:IsShown() then picker:Hide() end
  box.picking = nil
  ns.RefreshSettings()
end

-- The game's own color picker.
local function OpenPicker(key)
  local picker = _G.ColorPickerFrame
  if not picker then return end
  picker:Hide()
  box.picking = key
  local before = cfg.custom[key]
  local r, g, b = H(Part(cfg.custom, key))
  local function live()
    if box.picking == key then SetPart(key, ns.RGB2Hex(picker:GetColorRGB())) end
  end
  local function cancel()
    if before then return SetPart(key, before) end
    if not (Valid(cfg.custom) and cfg.custom[key]) then return end
    local s = Copy(cfg.custom)             -- it was unset: unset it again
    s[key] = nil
    ns.Set("custom", s)
    ApplySoon()
  end
  picker:SetFrameStrata("FULLSCREEN_DIALOG")
  if picker.SetupColorPickerAndShow then
    picker:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false, swatchFunc = live, cancelFunc = cancel })
  else
    picker.func, picker.cancelFunc, picker.hasOpacity = live, cancel, false
    picker:SetColorRGB(r, g, b)
    picker:Show()
  end
  -- beside the box, on the side away from the chat window, so the preview stays in view
  local mine, win = box:GetCenter(), ns.W.win and ns.W.win:GetCenter()
  picker:ClearAllPoints()
  if mine and win and mine < win then
    picker:SetPoint("TOPRIGHT", box, "TOPLEFT", -8, 0)
  else
    picker:SetPoint("TOPLEFT", box, "TOPRIGHT", 8, 0)
  end
  ns.RefreshSettings()
end

local function StartFrom(key)
  ClosePicker()
  local _, mine = FindSaved(SavedName(key))
  local s = mine and Copy(mine) or FromTheme(key)
  s.base = key
  ns.Set("custom", s)
  ns.Set("bgAlpha", -1)                       -- that theme's own opacity, not an earlier slider setting
  box.name:SetText(mine and mine.name or "")  -- a built-in start must not overwrite a saved theme
  ApplySoon()
end

local function Reset()
  ClosePicker()
  ns.Set("custom", Copy(box.atOpen))
  ns.Set("bgAlpha", box.before.bgAlpha)
  box.name:SetText(box.atOpen.name or "")
  ApplySoon()
end

local function Note(text)
  box.note = text
  ns.RefreshSettings()
end

local function CleanName(text)
  local name = tostring(text or ""):gsub("|", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  return name
end

-- the built-in names, which a saved theme may not take
local function Reserved(name)
  local low = name:lower()
  if low == "custom" or low == "match ellesmereui" then return true end
  for key, th in pairs(ns.THEMES) do
    if not SavedName(key) and th.label:lower() == low then return true end
  end
  return false
end

-- Saving under a name already used updates that theme.
local function Save()
  local name = CleanName(box.name:GetText())
  if name == "" then return Note("Type a name for your theme first.") end
  if Reserved(name) then return Note("That name belongs to a built-in theme. Try another.") end
  ClosePicker()
  local entry = Copy(cfg.custom)
  entry.name, entry.alpha = name, ns.BgAlpha()    -- the opacity as it looks now
  local list = Copy(cfg.saved)
  list[FindSaved(name) or (#list + 1)] = entry
  ns.Set("saved", list)
  ns.Set("custom", Copy(entry))
  ns.Set("bgAlpha", -1)
  RefreshOwn()
  local key = SAVED .. name:lower()
  ns.Set("theme", key)
  -- from here, closing the box leaves the saved theme on
  box.atOpen = Copy(entry)
  box.before = { theme = key, bgAlpha = -1, custom = {} }
  box.sure = nil
  box.name:ClearFocus()
  box.name:SetText(name)
  ns.ApplyTheme()
  Note("Saved. \"" .. name .. "\" is in the Theme list now.")
end

-- Two clicks. The colors stay on screen; only the saved copy goes.
local function Delete()
  local at, mine = FindSaved(CleanName(box.name:GetText()))
  if not at then return end
  if box.sure ~= mine.name then
    box.sure = mine.name
    return Note("Click again to delete \"" .. mine.name .. "\".")
  end
  box.sure = nil
  local key = SAVED .. mine.name:lower()
  local list = Copy(cfg.saved)
  table.remove(list, at)
  ns.Set("saved", list)
  local work = Copy(cfg.custom)
  work.name, box.atOpen.name = nil, nil
  ns.Set("custom", work)
  if cfg.theme == key then ns.Set("theme", CUSTOM_KEY) end
  if box.before.theme == key then box.before = { theme = CUSTOM_KEY, bgAlpha = cfg.bgAlpha, custom = work } end
  box.name:SetText("")
  RefreshOwn()
  ns.ApplyTheme()
  Note("Deleted \"" .. mine.name .. "\". Its colors are still on screen.")
end

local function SameColors(a, b)
  for _, part in ipairs(PARTS) do
    if Part(a, part[1]):lower() ~= Part(b, part[1]):lower() then return false end
  end
  return math.abs(a.alpha - b.alpha) < 0.001 and (a.corners or 12) == (b.corners or 12)
    and (a.listSize or 12) == (b.listSize or 12)
end

-- "Custom" that is only a copy of a saved theme is not a second theme: drop it from the list.
local function DropCopy()
  if not Valid(cfg.custom) then return end
  for _, s in ipairs(cfg.saved) do
    if Valid(s) and type(s.name) == "string" and SameColors(cfg.custom, s) then
      if cfg.theme == CUSTOM_KEY then ns.Set("theme", SAVED .. s.name:lower()) end
      ns.Set("custom", {})
      return
    end
  end
end

-- Closed without "Done" and with nothing changed: as if it had never been opened.
local function Closed(self)
  ClosePicker()
  if not self.open then return end
  self.open = false
  self.name:ClearFocus()
  self:Hide()
  if not self.done and not Changed() then
    ns.Set("custom", self.before.custom)
    ns.Set("theme", self.before.theme)
    ns.Set("bgAlpha", self.before.bgAlpha)
  end
  DropCopy()
  RefreshOwn()
  ns.ApplyTheme()
end

local function Build()
  if box then return box end
  local kit = ns.SettingsKit
  local panel = kit.Panel()
  local FS, OnRefresh = ns.FS, kit.OnRefresh

  box = CreateFrame("Frame", "BlizzcordThemeBuilder", panel)
  box:SetAllPoints(panel)                  -- the settings panel's size, so nothing peeks out round it
  box:SetFrameLevel(panel:GetFrameLevel() + 30)
  box:EnableMouse(true)
  box:Hide()

  ns.RoundBox(box, "win", "solid", "accentfill")     -- the edge stands out from the settings behind it
  local title = FS(box, 13, "text", "")
  title:SetPoint("TOPLEFT", 12, -9)
  title:SetText("Custom theme")
  local close = ns.MiniButton(box, "x", 20, 18, function() Closed(box) end, "Close")
  close:SetPoint("TOPRIGHT", -4, -5)

  local starts = function()
    local out = {}
    for _, key in ipairs(ns.THEME_ORDER) do
      if key ~= CUSTOM_KEY then out[#out + 1] = { ns.THEMES[key].label, key } end
    end
    return out
  end
  kit.Choice(box, 34, "Start from", starts, function()
    local base = cfg.custom.base
    return ns.THEMES[base or ""] and base or "dark"
  end, StartFrom, { width = 180, all = true, dot = function(key) return ns.THEMES[key].accent end })

  local sep = box:CreateTexture(nil, "BORDER")
  sep:SetPoint("TOPLEFT", 12, -62)
  sep:SetPoint("TOPRIGHT", -12, -62)
  sep:SetHeight(1)
  ns.RegTex(sep, "sep")

  box.swatches = {}
  for i, part in ipairs(PARTS) do
    local key, y = part[1], 68 + (i - 1) * 20
    local name = FS(box, 12, "text", "")
    name:SetPoint("TOPLEFT", 12, -(y + 2))
    name:SetText(part[2])
    local code = FS(box, 10, "faint", "")
    code:SetPoint("TOPRIGHT", -60, -(y + 3))
    code:SetJustifyH("RIGHT")

    local b = CreateFrame("Button", nil, box)
    b:SetSize(38, 16)
    b:SetPoint("TOPRIGHT", -12, -y)
    b.ring = ns.Back(b)
    b.fill = ns.Back(b, "ARTWORK", 0, nil, "tab", 2)
    b:SetScript("OnClick", function() OpenPicker(key) end)
    b:SetScript("OnEnter", function(self) self.ring:SetColor(1, 1, 1, 0.9) end)
    b:SetScript("OnLeave", function() ns.RefreshSettings() end)
    box.swatches[key] = b
    OnRefresh(function()
      if not Valid(cfg.custom) then return end
      local v = Part(cfg.custom, key)
      local r, g, bl = H(v)
      b.fill:SetColor(r, g, bl, 1)
      if box.picking == key then b.ring:SetColor(1, 1, 1, 0.9) else b.ring:SetColor(0.5, 0.5, 0.5, 0.6) end
      code:SetText(cfg.custom[key] and ("#" .. v:upper()) or (key == "mine" and "Pink" or "Game's"))
    end)
  end

  box.opacity = kit.Slider(box, 248, "Opacity", 0, 100, 5,
    function() return floor(ns.BgAlpha() * 100 + 0.5) end,
    function(v)
      ns.Set("bgAlpha", -1)
      SetPart("alpha", v / 100)
    end,
    function(v) return floor(v + 0.5) .. "%" end)
  box.corners = kit.Slider(box, 281, "Rounded corners", 0, 32, 1,
    function() return cfg.custom.corners or 12 end,
    function(v) SetPart("corners", floor(v + 0.5)) end,
    function(v) v = floor(v + 0.5); return v == 0 and "square" or v == 12 and "standard" or tostring(v) end)
  box.listSize = kit.Slider(box, 314, "List text size", 10, 18, 1,
    function() return cfg.custom.listSize or 12 end,
    function(v) SetPart("listSize", floor(v + 0.5)) end,
    function(v) v = floor(v + 0.5); return v == 12 and "standard" or (v .. " px") end)

  local hint = FS(box, 10, "faint", "")
  hint:SetPoint("TOPLEFT", 12, -347)
  hint:SetWidth(kit.W - 24)
  box.hint = hint
  OnRefresh(function()
    local s = cfg.custom
    if not Valid(s) then return end
    local text = "Your window changes as you pick. Name it and press Save to keep it."
    if FindSaved(box.name and box.name:GetText()) then text = "Your window changes as you pick. Press Update to keep changes." end
    if box.note then
      text = box.note
    elseif Brightness(s.bg) > 0.35 then
      text = "Careful: the game's chat colors are made for dark backgrounds."
    elseif Contrast(s.text, s.bg) < 3 then
      text = "Careful: that text color is hard to read on this background."
    elseif s.guild and Contrast(s.guild, s.bg) < 3 then
      text = "Careful: that guild text color is hard to read on this background."
    elseif s.mine and Contrast(s.mine, s.bg) < 3 then
      text = "Careful: that color for your messages is hard to read on this background."
    end
    hint:SetText(text)
  end)

  -- the name, Save (Update for one already saved) and, for a saved one, Delete
  local input = CreateFrame("EditBox", nil, box)
  box.name = input
  input:SetSize(kit.W - 90, 22)
  input:SetPoint("TOPLEFT", 12, -374)
  input:SetAutoFocus(false)
  input:SetMaxLetters(20)
  input:SetFontObject(ChatFontNormal)
  input:SetTextInsets(6, 6, 0, 0)
  input.bg = ns.Back(input)
  local empty = FS(input, 11, "faint", "")
  empty:SetPoint("LEFT", 6, 0)
  empty:SetText("Name this theme")

  local function small(label, onClick)
    local b = CreateFrame("Button", nil, box)
    b:SetSize(60, 22)
    b.bg = ns.Back(b)
    b.hover = ns.Back(b, "HIGHLIGHT")
    b.hover:SetColor(1, 1, 1, 0.08)
    b.fs = FS(b, 11, "text", "")
    b.fs:SetPoint("CENTER")
    b.fs:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
  end
  box.save = small("Save", Save)
  box.delete = small("Delete", Delete)

  local function PaintSave()
    local th = ns.Theme()
    local typed = CleanName(input:GetText())
    local saved = FindSaved(typed) ~= nil
    local sure = saved and box.sure and box.sure:lower() == typed:lower()
    input:SetWidth(kit.W - 24 - 66 - (saved and 66 or 0))
    input.bg.place()
    box.save:ClearAllPoints()
    box.save:SetPoint("TOPRIGHT", saved and -78 or -12, -374)
    box.delete:ClearAllPoints()
    box.delete:SetPoint("TOPRIGHT", -12, -374)
    box.delete:SetShown(saved)
    box.save.fs:SetText(saved and "Update" or "Save")
    box.delete.fs:SetText(sure and "Sure?" or "Delete")
    input.bg:SetColor(unpack(th.inbg))
    input:SetTextColor(H(th.text))
    box.save.bg:SetColor(unpack(th.activebg))
    if sure then box.delete.bg:SetColor(0.78, 0.14, 0.14, 1) else box.delete.bg:SetColor(unpack(th.activebg)) end
    empty:SetShown(typed == "")
  end
  OnRefresh(PaintSave)
  input:SetScript("OnTextChanged", function(_, typing)
    if typing then box.sure, box.note = nil, nil end
    PaintSave()
  end)
  input:SetScript("OnEnterPressed", Save)
  input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

  local function button(label, x, role, onClick)
    local b = CreateFrame("Button", nil, box)
    b:SetSize((kit.W - 24 - 8) / 2, 24)
    b:SetPoint("BOTTOMLEFT", 12 + x, 12)
    b.bg = ns.Back(b)
    b.fs = FS(b, 12, role, "")
    b.fs:SetPoint("CENTER")
    b.fs:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
  end
  box.reset = button("Reset", 0, "text", Reset)
  box.doneButton = button("Done", (kit.W - 24 - 8) / 2 + 8, "onAccent", function()
    box.done = true
    Closed(box)
  end)
  kit.Tooltip(box.reset, "Reset", "Back to how it was when you opened this box.")
  OnRefresh(function()
    local th = ns.Theme()
    box.reset.bg:SetColor(unpack(th.activebg))
    box.doneButton.bg:SetColor(H(th.accent))
  end)

  -- the picker closed itself (Okay, Cancel): drop the ring round that color
  box:SetScript("OnUpdate", function(self)
    local picker = _G.ColorPickerFrame
    if self.picking and not (picker and picker:IsShown()) then
      self.picking = nil
      ns.RefreshSettings()
    end
  end)

  -- closing the settings (Esc, the gear tab) closes this as well
  box:SetScript("OnHide", function(self)
    kit.CloseMenu()
    Closed(self)
  end)
  return box
end

-- The pencil and the bin beside a saved theme in the Theme list.
function ns.IsSavedTheme(key)
  return SavedName(key) ~= nil and ns.THEMES[key] ~= nil
end

function ns.DeleteTheme(key)
  local at, mine = FindSaved(SavedName(key))
  if not at then return end
  local list = Copy(cfg.saved)
  table.remove(list, at)
  ns.Set("saved", list)
  if cfg.theme == key then                   -- the one in use stays on screen, as "Custom"
    local work = Copy(mine)
    work.name = nil
    ns.Set("custom", work)
    ns.Set("theme", CUSTOM_KEY)
  end
  RefreshOwn()
  ns.ApplyTheme()
end

-- Opens on the theme in use, or on the saved theme named by its key.
function ns.OpenThemeBuilder(key)
  local b = Build()
  if b.open then return end
  b.before = { theme = cfg.theme, bgAlpha = cfg.bgAlpha, custom = cfg.custom }
  key = key or cfg.theme
  local _, mine = FindSaved(SavedName(key))
  if mine and Valid(mine) then
    local s = Copy(mine)
    s.base = key
    ns.Set("custom", s)
  elseif not Valid(cfg.custom) then
    local s = FromTheme(ns.THEMES[cfg.theme] and cfg.theme or "dark")
    s.alpha = ns.BgAlpha()                    -- look exactly as it did a moment ago
    ns.Set("custom", s)
  end
  b.atOpen = Copy(cfg.custom)
  b.open, b.done, b.note, b.sure = true, false, nil, nil
  b.name:SetText(cfg.custom.name or "")
  RefreshCustom()
  ns.Set("theme", CUSTOM_KEY)
  ns.ApplyColors()
  b:Show()
  ns.ApplyTheme()
end
