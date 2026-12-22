-- Blizzcord / Second window
-- An extra window, off unless you switch it on (Settings > Window), that you can put anywhere
-- and give any mix of chats and feeds. It only shows them: typing stays in the main window.

local _, ns = ...
local cfg = ns.cfg

local floor, max, min = math.floor, math.max, math.min
local H = ns.Hex2RGB

local HEAD, KEEP = 24, 200
local MIN_W, MIN_H, MAX_W, MAX_H = 220, 100, 800, 700
local ROW_H, COL_W = 18, 132
local CHEVRON = "Interface\\AddOns\\Blizzcord\\media\\chevron.tga"
local GRIP = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-"

local S = {}

local function Picked(conv) return ns.FeedMatches(cfg.secondFeeds, conv) end

local function Shown() return S.frame ~= nil and S.frame:IsShown() end

local function Add(rec, bulk)
  ns.GlideAdd(S.smf, function()
    S.smf:AddMessage(ns.FeedLine(rec, rec.secret and "" or ns.FeedSource(rec, S.many)))
  end, bulk or rec.old)
end

-- Faded right out with the main window: nothing to see, so nothing counts as read here.
local function Gone()
  return ns.W.idle and cfg.fade and (cfg.idleAlpha or 0) <= 0
end

-- What the title bar says: your name for it, else what shows in it.
local function Title()
  if cfg.secondName ~= "" then return cfg.secondName end
  return ns.FeedNames(cfg.secondFeeds) or "Second window"
end
-- Is this conversation on screen in the second window?
function ns.SecondShows(conv)
  return Shown() and not Gone() and Picked(conv) and true or false
end

-- What you can see here isn't unread any more.
local function MarkRead()
  if not Shown() or Gone() then return end
  local changed = false
  for _, c in pairs(ns.convs) do
    if (c.unread > 0 or c.mention > 0 or c.since) and Picked(c) then
      ns.MarkSeen(c)
      changed = true
    end
  end
  if changed then ns.MarkRailDirty() end
end

-- ---------------------------------------------------------------------------
-- Messages
-- ---------------------------------------------------------------------------
function ns.SecondRender()
  if not Shown() then return end
  local smf = S.smf
  local th = ns.Theme()
  S.arrow:SetVertexColor(H(th.dim))
  S.jumpArrow:SetVertexColor(H(th.onFrost))
  S.upArrow:SetVertexColor(H(th.onFrost))
  ns.FrostAccent(S.jump)
  ns.FrostAccent(S.up)
  local scroll = smf:GetScrollOffset()
  local list = ns.FeedConvs(cfg.secondFeeds)
  S.many, S.sig = #list > 1, ns.FeedSignature(list)
  local all = ns.FeedRecords(list, KEEP)
  smf:Clear()
  for _, rec in ipairs(all) do Add(rec, true) end
  smf:ScrollToBottom()
  smf:SetScrollOffset(scroll or 0)
  S.title:SetText(Title())
  -- the chevron sits just after the names
  local room = S.frame:GetWidth() - 52
  S.arrow:SetPoint("LEFT", S.head, "LEFT", 10 + min(room, S.title:GetStringWidth() or 0) + 5, 0)
  S.empty:SetText(next(cfg.secondFeeds) and "Nothing here yet." or "Click the title to choose what shows here.")
  S.empty:SetShown(#all == 0)
  MarkRead()
end

-- A message arrived somewhere.
function ns.SecondRecord(conv, rec)
  if not (Shown() and Picked(conv)) then return end
  -- an older line, or a conversation not shown yet: redraw so the order stays right
  if rec.old or ns.FeedSignature(ns.FeedConvs(cfg.secondFeeds)) ~= S.sig then
    S.dirty = true
    return
  end
  if ns.IsRepeat(rec, function(key) local c = ns.convs[key]; return c ~= nil and Picked(c) end) then return end
  Add(rec)
  S.empty:Hide()
end

function ns.SecondDirty()
  S.dirty = true
end

-- ---------------------------------------------------------------------------
-- The name: yours if you gave it one (right-click the title), else what shows in it
-- ---------------------------------------------------------------------------

local function Renaming() return S.edit ~= nil and S.edit:IsShown() end

local function EndRename(keep)
  if not Renaming() then return end
  local text = S.edit:GetText() or ""
  S.edit:Hide()                                     -- first: losing focus asks again
  S.edit:ClearFocus()
  S.title:Show()
  S.arrow:Show()
  if keep then
    local name = text:gsub("|", ""):gsub("^%s+", ""):gsub("%s+$", "")
    -- left as it was, or emptied: keep following what shows in it
    if name == (ns.FeedNames(cfg.secondFeeds) or "Second window") then name = "" end
    ns.Set("secondName", name)
  end
  ns.SecondRender()
end

local function Rename()
  local eb = S.edit
  if not eb then
    eb = CreateFrame("EditBox", nil, S.head)
    S.edit = eb
    eb:SetPoint("LEFT", 6, 0)
    eb:SetPoint("RIGHT", -30, 0)
    eb:SetHeight(18)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(30)
    eb:SetTextInsets(4, 4, 0, 0)
    eb.bg = eb:CreateTexture(nil, "BACKGROUND")
    eb.bg:SetAllPoints()
    eb:SetScript("OnEnterPressed", function() EndRename(true) end)
    eb:SetScript("OnEscapePressed", function() EndRename(false) end)
    eb:SetScript("OnEditFocusLost", function() EndRename(true) end)
    eb:Hide()
  end
  local th = ns.Theme()
  eb:SetFont(ns.FontPath(), 12, "")
  eb:SetTextColor(H(th.text))
  eb.bg:SetColorTexture(unpack(th.inbg))
  GameTooltip:Hide()
  S.title:Hide()
  S.arrow:Hide()
  eb:SetText(Title())
  eb:Show()
  eb:SetFocus()
  eb:HighlightText()
end

-- ---------------------------------------------------------------------------
-- Size and place
-- ---------------------------------------------------------------------------
-- cfg.secondBox: x, y = the top left corner measured from the screen's bottom left (screen
-- units), w, h = its own size. Empty until it is first shown.
local function Kept()
  local b = cfg.secondBox
  if type(b.x) == "number" and type(b.y) == "number" and type(b.w) == "number" and type(b.h) == "number" then
    return b
  end
end

-- Where it first appears: above the main window and whatever the activity panel takes up
-- there, as wide as the window. No room above: below. Neither: a top corner.
local function Fresh()
  local win = ns.W.win
  local s = win:GetScale() or 1
  local left, top, foot = win:GetLeft(), win:GetTop(), win:GetBottom()
  if not (left and top and foot) then return { x = 100, y = 500, w = 360, h = 200 }, false end
  local w, h = max(MIN_W, min(MAX_W, floor((win:GetWidth() or 360) + 0.5))), 200
  local reach = ns.TopDrawerReach or function() return 0 end
  local x = max(0, min(left * s, UIParent:GetWidth() - w * s))
  local above = (top + reach("UP") + 8) * s
  local room = floor((UIParent:GetHeight() - above) / s)
  if room >= MIN_H then
    h = min(h, room)
    return { x = floor(x + 0.5), y = floor(above + h * s + 0.5), w = w, h = h }, true
  end
  local below = (foot - reach("DOWN") - 8) * s
  room = floor(below / s)
  if room >= MIN_H then
    return { x = floor(x + 0.5), y = floor(below + 0.5), w = w, h = min(h, room) }, true
  end
  x = (left * s < UIParent:GetWidth() / 2) and UIParent:GetWidth() - w * s or 0
  return { x = floor(max(0, x) + 0.5), y = floor(UIParent:GetHeight() + 0.5), w = w, h = h }, true
end

-- The rounded pieces, to match the main window.
local function Shape()
  local f = S.frame
  local w, h = f:GetWidth(), f:GetHeight()
  ns.PlaceRounded(S.round, f, 0, 0, w, h)
  ns.PlaceRounded(S.washTop, f, 0, 0, w, h)
  ns.PlaceRounded(S.washBottom, f, 0, 0, w, h)
  ns.PlaceRounded(S.roundHead, S.head, 0, 0, w, HEAD)
  ns.PlaceRounded(S.card, f, 4, HEAD + 2, w - 8, h - HEAD - 6)
  local inside = max(0, ns.CornerRadius() * 0.3 - 2)
  S.grip:ClearAllPoints()
  S.grip:SetPoint("BOTTOMRIGHT", -1 - inside, 1 + inside)
end

function ns.SecondPlace()
  if not Shown() then return end
  local f, b = S.frame, Kept()
  if not b then
    local sure
    b, sure = Fresh()
    if sure then ns.Set("secondBox", b) end     -- it stays put from here on
  end
  local scale = ns.W.win:GetScale() or 1
  f:SetScale(scale)
  f:SetSize(b.w, b.h)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", b.x / scale, b.y / scale)
  S.grip:SetShown(not cfg.locked)
  Shape()
end

local function Save()
  local f = S.frame
  local s = f:GetScale() or 1
  local left, top = f:GetLeft(), f:GetTop()
  if not (left and top) then return end
  ns.Set("secondBox", { x = floor(left * s + 0.5), y = floor(top * s + 0.5),
    w = floor(f:GetWidth() + 0.5), h = floor(f:GetHeight() + 0.5) })
  ns.SecondPlace()
end

local function Cursor()
  local x, y = GetCursorPosition()
  local s = S.frame:GetEffectiveScale()
  return x / s, y / s
end

local function StopSizing()
  if not S.sizing then return end
  S.sizing = nil
  Save()
  ns.SecondRender()
end

-- ---------------------------------------------------------------------------
-- The list you pick from
-- ---------------------------------------------------------------------------
local function FillPicker()
  local m = S.menu
  local th = ns.Theme()
  local choices = ns.TopDrawerChoices(cfg.secondFeeds)
  local down = max(1, math.ceil(#choices / 2))
  for i, choice in ipairs(choices) do
    local row = m.rows[i]
    if not row then
      row = CreateFrame("Button", nil, m)
      row:SetSize(COL_W, ROW_H)
      row.box = row:CreateTexture(nil, "ARTWORK")
      row.box:SetSize(11, 11)
      row.box:SetPoint("LEFT", 2, 0)
      row.tick = row:CreateTexture(nil, "OVERLAY")
      row.tick:SetSize(5, 5)
      row.tick:SetPoint("CENTER", row.box, "CENTER")
      row.fs = ns.FS(row, 11, "text", "")
      row.fs:SetPoint("LEFT", 19, 0)
      row.fs:SetPoint("RIGHT", -2, 0)
      row.fs:SetWordWrap(false)
      local glow = row:CreateTexture(nil, "HIGHLIGHT")
      glow:SetAllPoints()
      glow:SetColorTexture(1, 1, 1, 0.08)
      row:SetScript("OnClick", function(self)
        ns.SetEntry("secondFeeds", self.key, not cfg.secondFeeds[self.key] and true or nil)
        ns.SecondRender()
        FillPicker()
      end)
      m.rows[i] = row
    end
    local on = cfg.secondFeeds[choice.key] and true or false
    local col, line = floor((i - 1) / down), (i - 1) % down
    row.key, row.on = choice.key, on
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 8 + col * (COL_W + 6), -(24 + line * ROW_H))
    row.box:SetColorTexture(H(on and th.accent or th.faint))
    row.tick:SetColorTexture(H(th.onAccent or "FFFFFF"))
    row.tick:SetShown(on)
    row.fs:SetText(choice.label)
    row.fs:SetTextColor(H(on and th.text or th.dim))
    row:Show()
  end
  for i = #choices + 1, #m.rows do m.rows[i]:Hide() end
  m:SetSize(16 + 2 * COL_W + 6, 30 + down * ROW_H)
  m.box:Place()
end

local function ClosePicker()
  if S.menu then S.menu:Hide() end
end

local function BuildPicker()
  local catcher = CreateFrame("Button", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN_DIALOG")
  catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  catcher:SetScript("OnClick", ClosePicker)
  catcher:Hide()

  local m = CreateFrame("Frame", "BlizzcordSecondPicker", UIParent)
  S.menu = m
  m.catcher, m.rows = catcher, {}
  m:SetFrameStrata("FULLSCREEN_DIALOG")
  m:SetFrameLevel(catcher:GetFrameLevel() + 5)
  m:SetClampedToScreen(true)
  m:EnableMouse(true)
  m.box = ns.RoundBox(m, "row", "solid", "border")
  local head = ns.FS(m, 11, "dim", "")
  head:SetPoint("TOPLEFT", 10, -7)
  head:SetText("Show in this window")
  m:SetScript("OnHide", function(self) self.catcher:Hide() end)
  m:Hide()
  if _G.UISpecialFrames then tinsert(UISpecialFrames, "BlizzcordSecondPicker") end   -- Esc closes it
end

local function TogglePicker()
  if not S.menu then BuildPicker() end
  local m = S.menu
  if m:IsShown() then return m:Hide() end
  m:SetScale(S.frame:GetScale() or 1)
  FillPicker()
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", S.head, "BOTTOMLEFT", 4, -2)
  m.catcher:Show()
  m:Show()
  ns.ApplyColors()
  FillPicker()                        -- ApplyColors paints all text one color: put ours back
end

-- ---------------------------------------------------------------------------
-- Build
-- ---------------------------------------------------------------------------
local function Arrow(parent, size, turn)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetTexture(CHEVRON)
  t:SetSize(size, size)
  t:SetRotation(turn)
  return t
end

local function Build()
  local f = CreateFrame("Frame", "BlizzcordSecond", UIParent)
  S.frame = f
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)

  -- the same pieces the main window is made of, so it follows the theme and its corners
  S.round = ns.Rounded(f, "BACKGROUND", 0, "win", "win")
  S.washTop = ns.Rounded(f, "BACKGROUND", 1, nil, "win", nil, "top")
  S.washBottom = ns.Rounded(f, "BACKGROUND", 1, nil, "win", nil, "bottom")
  ns.AddWashSets(S.washTop, S.washBottom)
  S.card = ns.Rounded(f, "BACKGROUND", 3, "inbg", "panel")

  -- the title bar: drag it to move, click it to choose what shows
  local head = CreateFrame("Button", nil, f)
  S.head = head
  head:SetPoint("TOPLEFT")
  head:SetPoint("TOPRIGHT")
  head:SetHeight(HEAD)
  S.roundHead = ns.Rounded(head, "BACKGROUND", 0, "head", "win", "top")
  S.title = ns.FS(head, 12, "text", "")
  S.title:SetPoint("LEFT", 10, 0)
  S.title:SetPoint("RIGHT", -38, 0)
  S.title:SetWordWrap(false)
  S.arrow = Arrow(head, 9, math.pi)
  head:RegisterForDrag("LeftButton")
  head:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  head:SetScript("OnClick", function(_, button)
    if button == "RightButton" then
      ClosePicker()
      Rename()
    else
      TogglePicker()
    end
  end)
  head:SetScript("OnDragStart", function()
    if cfg.locked then return end
    ClosePicker()
    S.moving = true
    f:StartMoving()
  end)
  head:SetScript("OnDragStop", function()
    if not S.moving then return end
    S.moving = nil
    f:StopMovingOrSizing()
    Save()
  end)
  head:SetScript("OnEnter", function(self)
    ns.TipAt(self)
    GameTooltip:SetText(Title())
    GameTooltip:AddLine("Click to choose what shows here.", 0.7, 0.7, 0.7)
    GameTooltip:AddLine("Right-click to rename.", 0.7, 0.7, 0.7)
    if not cfg.locked then GameTooltip:AddLine("Drag to move.", 0.7, 0.7, 0.7) end
    GameTooltip:Show()
  end)
  head:SetScript("OnLeave", function() GameTooltip:Hide() end)

  local close = CreateFrame("Button", nil, head)
  S.close = close
  close:SetSize(20, 20)
  close:SetPoint("RIGHT", -4, 0)
  local x = ns.FS(close, 12, "dim", "")
  x:SetPoint("CENTER")
  x:SetText("x")
  close:SetScript("OnClick", function()
    ns.SetSecondWindow(false)
    if ns.RefreshSettings then ns.RefreshSettings() end
  end)
  close:SetScript("OnEnter", function(self)
    ns.TipAt(self)
    GameTooltip:SetText("Close")
    GameTooltip:AddLine("Settings > Window brings it back.", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  close:SetScript("OnLeave", function() GameTooltip:Hide() end)

  local smf, box = ns.ChatBox("BlizzcordSecondMessages", f, f:GetFrameLevel() + 3)
  S.smf = smf
  box:SetPoint("TOPLEFT", 10, -(HEAD + 6))
  box:SetPoint("BOTTOMRIGHT", -10, 9)
  smf:SetFrameLevel(f:GetFrameLevel() + 3)
  smf:SetFading(false)
  smf:SetMaxLines(KEEP * 2)
  smf:SetFont(ns.FontPath(), cfg.fontSize, "")
  smf:SetShadowOffset(1, -1)
  smf:SetShadowColor(0, 0, 0, 0.9)
  smf:SetJustifyH("LEFT")
  smf:SetIndentedWordWrap(true)
  smf:SetSpacing(1)
  smf:SetHyperlinksEnabled(true)
  smf:EnableMouse(true)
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
  smf:SetScript("OnHyperlinkClick", function(_, link, text, button) ns.LinkClick(link, text, button) end)
  smf:SetScript("OnHyperlinkEnter", function(self, link, text) ns.LinkEnter(self, link, text) end)
  smf:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)

  S.empty = ns.FS(smf, 11, "faint", "")
  S.empty:SetPoint("BOTTOMLEFT", 0, 2)
  S.empty:SetPoint("RIGHT")

  local jump = CreateFrame("Button", nil, f)
  S.jump = jump
  jump:SetFrameLevel(smf:GetFrameLevel() + 5)
  jump:SetSize(22, 18)
  jump:SetPoint("BOTTOMRIGHT", smf, "BOTTOMRIGHT", -12, 1)
  ns.FrostMake(jump)
  S.jumpArrow = Arrow(jump, 10, math.pi)
  S.jumpArrow:SetPoint("CENTER")
  jump:SetScript("OnClick", function() smf:ScrollToBottom() end)
  jump:Hide()

  local up = CreateFrame("Button", nil, f)
  S.up = up
  up:SetFrameLevel(smf:GetFrameLevel() + 5)
  up:SetSize(22, 18)
  up:SetPoint("TOPRIGHT", smf, "TOPRIGHT", -1, -1)
  ns.FrostMake(up)
  S.upArrow = Arrow(up, 10, 0)
  S.upArrow:SetPoint("CENTER")
  up:SetScript("OnClick", function() ns.ScrollUpClick(smf) end)
  up:Hide()
  smf.flowSkip = "flowSkipSecond"
  ns.FlowRegister({ smf = smf,
    jump = { f = jump, point = "BOTTOMRIGHT", rel = box, relPoint = "BOTTOMRIGHT", x = -12, y = 1, tex = S.jumpArrow, rot = math.pi },
    up = { f = up, point = "TOPRIGHT", rel = box, relPoint = "TOPRIGHT", x = -1, y = -1, tex = S.upArrow, rot = 0 } })

  local grip = CreateFrame("Button", nil, f)
  S.grip = grip
  grip:SetSize(14, 14)
  grip:SetPoint("BOTTOMRIGHT", -1, 1)
  grip:SetFrameLevel(f:GetFrameLevel() + 20)
  grip:SetNormalTexture(GRIP .. "Up")
  grip:SetPushedTexture(GRIP .. "Down")
  grip:SetHighlightTexture(GRIP .. "Highlight")
  grip:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" or cfg.locked then return end
    local cx, cy = Cursor()
    S.sizing = { x = cx, y = cy, w = f:GetWidth(), h = f:GetHeight() }
  end)
  grip:SetScript("OnMouseUp", StopSizing)

  f:SetScript("OnHide", function() ClosePicker(); EndRename(false) end)
  f:Hide()
end

-- ---------------------------------------------------------------------------
-- Upkeep
-- ---------------------------------------------------------------------------
function ns.SecondTick()
  if not Shown() then return end
  local drag = S.sizing
  if drag then
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
      StopSizing()
    else
      -- the top left corner stays put; the bottom right one follows the mouse
      local cx, cy = Cursor()
      S.frame:SetSize(max(MIN_W, min(MAX_W, drag.w + cx - drag.x)), max(MIN_H, min(MAX_H, drag.h - (cy - drag.y))))
      Shape()
    end
  end
  if S.dirty then
    S.dirty = false
    ns.SecondRender()
  end
  -- fades in step with the main window, and lets the mouse through once it has
  local faded = ns.W.idle and cfg.fade and true or false
  S.frame:SetAlpha(ns.W.win:GetAlpha() or 1)
  if S.faded ~= faded then
    S.faded = faded
    S.smf:EnableMouse(not faded)
    S.smf:EnableMouseWheel(not faded)
    S.head:EnableMouse(not faded)
    S.close:EnableMouse(not faded)
    S.grip:EnableMouse(not faded)
    S.frame:EnableMouse(not faded)
    if faded then ClosePicker(); EndRename(true) else MarkRead() end
  end
  local smf = S.smf
  local hover = not faded and ns.MouseOnChat(smf, S.jump, S.up)     -- pills show on mouseover only
  S.jump:SetShown(hover and (smf:GetScrollOffset() or 0) > 0)
  if S.jump:IsShown() then ns.FrostPlace(S.jump, "all") end
  S.up:SetShown(hover and ns.CanScrollUp(smf))
  if S.up:IsShown() then ns.FrostPlace(S.up, "all") end
end

function ns.SecondMouseOver()
  return Shown() and (S.frame:IsMouseOver() or Renaming() or (S.menu ~= nil and S.menu:IsShown())) and true or false
end

function ns.SecondFont(path)
  if S.smf then S.smf:SetFont(path, cfg.fontSize, "") end
end

local function Show()
  if not S.frame then
    Build()
    ns.ApplyFlow(true)          -- built after login: give it the chat direction now
  end
  S.frame:Show()
  ns.SecondPlace()
  ns.ApplyColors()
  ns.SecondRender()
end

-- The switch in Settings > Window, and the window's own "x".
function ns.SetSecondWindow(on)
  ns.Set("second", on and true or false)
  if on then
    Show()
  elseif S.frame then
    S.sizing, S.moving = nil, nil
    S.frame:Hide()
  end
end

-- After the main window is built at login.
function ns.BuildSecond()
  if cfg.second then Show() end
end
