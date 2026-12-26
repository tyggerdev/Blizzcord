-- Blizzcord / Window
-- Our own chat window: header, channel rail, one ScrollingMessageFrame,
-- member panel, composer slot for Blizzard's own edit box, toasts, idle fade.
-- Everything here is a frame / texture / font string of ours. Blizzard chat
-- widgets are only touched with plain setters (alpha, mouse, anchors, font).

local _, ns = ...
local cfg = ns.cfg
local issecret = ns.issecret
local format, floor, max, min = string.format, math.floor, math.max, math.min
local H = ns.Hex2RGB

local W = { railOpen = true, railWide = true, railW = 142, railOffset = 0, active = nil, idle = false,
            alphaCur = 1, alphaTarget = 1, toasts = {}, rules = {}, lastRec = nil, selected = {}, merged = false,
            minimized = false }
ns.W = W

local DEFAULT_FONT = "Fonts\\ARIALN.TTF"
if _G.ChatFontNormal and ChatFontNormal.GetFont then
  local f = ChatFontNormal:GetFont()
  if type(f) == "string" then DEFAULT_FONT = f end
end

local HEAD_H, COMP_H = 22, 26
local COMP_CLASSIC, COMP_PILL = 26, 40      -- the input line's height: plain strip / rounded
local RAIL_OPEN, RAIL_CLOSED = 142, 30
-- The open list is as wide as its names need, until you drag the line beside it.
local RAIL_FIT, RAIL_MIN = 100, 90     -- narrowest when fitting names / when dragged
local CHAT_MIN = 150                   -- what the messages always keep
local MEMBERS_W = 150   -- wide enough for "First Last" names on WoW Forever
local SEARCH_W, SEARCH_MIN = 280, 180   -- the search drawer, narrower if the screen's edge is close
local TAB_W = 13        -- the side tabs that roll the drawers out
local RAILTAB_W, RAILTAB_H = 14, 46      -- the channel list's fold button
local FIND_H = 30       -- the search tab, above the members tab
-- The channel list's text size comes with the theme (only your own themes change it), and
-- the rows and headings follow it: see ApplyListSize.
local LIST_SIZE = 12
local listSize, ROW_H, GROUP_H = LIST_SIZE, 20, 16
local SLIDE_TIME = 0.35          -- seconds each way: minimizing, and folding a category

-- ---------------------------------------------------------------------------
-- Fonts: the game's own, plus any registered with LibSharedMedia by other addons
-- ---------------------------------------------------------------------------
function ns.FontList()
  local list = {
    { "Default", DEFAULT_FONT },
    { "Friz Quadrata", "Fonts\\FRIZQT__.TTF" },
    { "Arial Narrow", "Fonts\\ARIALN.TTF" },
    { "Skurri", "Fonts\\skurri.ttf" },
    { "Morpheus", "Fonts\\MORPHEUS.ttf" },
  }
  local lsm = _G.LibStub and _G.LibStub("LibSharedMedia-3.0", true)
  if lsm then
    local have = {}
    for _, f in ipairs(list) do have[f[1]] = true end
    for _, name in ipairs(lsm:List("font")) do
      if not have[name] then list[#list + 1] = { name, lsm:Fetch("font", name) } end
    end
  end
  return list
end

local function FontPath()
  for _, f in ipairs(ns.FontList()) do
    if f[1] == cfg.font then return f[2] end
  end
  return DEFAULT_FONT
end

-- ---------------------------------------------------------------------------
-- Theme color registry
-- ---------------------------------------------------------------------------
local texTargets, fsTargets = {}, {}

local function RegTex(t, role)
  texTargets[#texTargets + 1] = { t = t, role = role }
  return t
end

local function RegFS(fs, role)
  fsTargets[#fsTargets + 1] = { fs = fs, role = role }
  return fs
end

local function FS(parent, size, role, flags)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFont(FontPath(), size, flags or "")
  fs:SetJustifyH("LEFT")
  RegFS(fs, role or "text")
  return fs
end

-- The channel list always uses the default font, whatever font the chat is set to.
local function RailFS(parent, size, role, flags)
  local fs = FS(parent, size, role, flags)
  fs:SetFont(DEFAULT_FONT, size, flags or "")
  fs.keepFont = true
  return fs
end

-- The theme's color in each background: a fade from the top and a second from the bottom,
-- both deep colors so the window stays dark. `strength` is the background opacity.
local FADE = "Interface\\AddOns\\Blizzcord\\media\\fade.tga"
local washTargets = {}

local function MakeWash(parent, sublevel)
  local top = parent:CreateTexture(nil, "BACKGROUND", nil, sublevel)
  top:SetTexture(FADE)
  top:SetAllPoints()
  local bottom = parent:CreateTexture(nil, "BACKGROUND", nil, sublevel)
  bottom:SetTexture(FADE)
  bottom:SetTexCoord(0, 1, 1, 0)                 -- the same fade, upside down
  bottom:SetAllPoints()
  return top, bottom
end

local function TintWash(top, bottom, th, strength)
  local r, g, b = H(th.wash)
  top:SetVertexColor(r, g, b, 0.65 * strength)
  r, g, b = H(th.wash2)
  bottom:SetVertexColor(r, g, b, 0.55 * strength)
end

-- A wash that follows the theme. It follows the transparency setting too, unless `fixed`
-- gives it a strength of its own (the settings and copy windows stay readable).
function ns.AddWash(parent, sublevel, fixed)
  local top, bottom = MakeWash(parent, sublevel)
  washTargets[#washTargets + 1] = { top, bottom, fixed }
  return top, bottom
end

-- The same for a pair of rounded pieces (see Rounded) in place of two plain textures.
function ns.AddWashSets(top, bottom, fixed)
  washTargets[#washTargets + 1] = { top, bottom, fixed }
end

-- Header, channel list and input strip are thinner where they are solid colors, so the
-- fade shows through them.
local function SectionAlpha(ba, k)
  return ba * k * (k >= 0.5 and 0.55 or 1)
end

ns.MakeWash, ns.TintWash, ns.SectionAlpha = MakeWash, TintWash, SectionAlpha

local softTargets = {}      -- the pull-out buttons' shapes (see Soft)

-- The pull-out buttons take the theme's window color with a little of its accent.
local function TabColor(th)
  local wr, wg, wb = H(th.win)
  local ar, ag, ab = H(th.accent)
  return wr * 0.86 + ar * 0.14, wg * 0.86 + ag * 0.14, wb * 0.86 + ab * 0.14, 0.94
end

local function PaintTex(t, role, th, ba)
  local r, g, b, a
  if role == "win" then r, g, b = H(th.win); a = ba
  elseif role == "head" then r, g, b = H(th.head); a = SectionAlpha(ba, th.hk)
  elseif role == "rail" then r, g, b = H(th.rail); a = SectionAlpha(ba, th.rk)
  elseif role == "comp" then r, g, b = H(th.head); a = SectionAlpha(ba, th.ck)
  elseif role == "sep" then r, g, b, a = unpack(th.sep)
  elseif role == "border" then r, g, b, a = unpack(th.border)
  elseif role == "inbg" then r, g, b, a = unpack(th.inbg)
  elseif role == "panel" then r, g, b = H(th.win); a = 0.97
  elseif role == "solid" then r, g, b = H(th.win); a = 1
  elseif role == "faintbox" then r, g, b = H(th.faint); a = 1
  elseif role == "accentfill" then r, g, b = H(th.accent); a = 1
  elseif role == "activebg" then r, g, b, a = unpack(th.activebg)
  else r, g, b, a = 1, 1, 1, 1 end
  t:SetColorTexture(r, g, b, a)
end

local function ApplyColors()
  local th = ns.Theme()
  local ba = ns.BgAlpha()
  for _, w in ipairs(washTargets) do TintWash(w[1], w[2], th, w[3] or ba) end
  for _, set in ipairs(softTargets) do set:SetColor(TabColor(th)) end
  for _, e in ipairs(texTargets) do PaintTex(e.t, e.role, th, ba) end
  for _, e in ipairs(fsTargets) do
    local c = th[e.role]
    if c then e.fs:SetTextColor(H(c)) end
  end
end

ns.RegTex, ns.RegFS, ns.FS = RegTex, RegFS, FS
-- for the other files: this repaints all text, so the list puts its chats' own colors back
function ns.ApplyColors()
  ApplyColors()
  if ns.RefreshRail then ns.RefreshRail() end
end

local function MakeBorder(parent)
  local edges = {}
  local function edge(p1, p2, horizontal)
    local t = parent:CreateTexture(nil, "BORDER")
    edges[#edges + 1] = t
    t:SetPoint(p1)
    t:SetPoint(p2)
    if horizontal then t:SetHeight(1) else t:SetWidth(1) end
    RegTex(t, "border")
  end
  edge("TOPLEFT", "TOPRIGHT", true)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
  edge("TOPLEFT", "BOTTOMLEFT", false)
  edge("TOPRIGHT", "BOTTOMRIGHT", false)
  return edges
end

-- One physical screen pixel, in this window's units. Everything rounded below is sized in
-- whole pixels, so it comes out the same at any resolution, UI scale or window scale.
local function Pixel()
  local ph = select(2, (_G.GetPhysicalScreenSize or function() end)())
  local es = W.win and W.win:GetEffectiveScale()
  if not (ph and ph > 0 and es and es > 0) then return 1 end
  return (768 / ph) / es
end

-- A softly rounded rectangle made of plain textures, so there is no picture to load: a
-- block for the middle, and next to it strips that are shorter step by step, which cuts a
-- curve out of each corner. `insets` says how far in each step starts, outermost first.
-- `r` is about the radius the steps make. A custom theme can choose the window's radius
-- (ns.SetCorners), and the smaller shapes follow in proportion.
local ROUND = {
  pill  = { r = 4,  3, 1 },                          -- the input line: a small curve
  panel = { r = 8,  5, 3, 2, 1, 1 },                 -- the window's panels
  win   = { r = 12, 9, 6, 5, 3, 3, 2, 1, 1, 1 },     -- the window itself
  row   = { r = 4,  3, 1, 1 },                       -- the selected channel
  tab   = { r = 4, damp = 0.4, 3, 1, 1 },           -- the settings tabs: 32 looks like 20
  card  = { r = 8, damp = 0.4, 5, 3, 2, 1, 1 },     -- pop-ups, toned down the same way
  radius = nil,                                      -- chosen for the window; nil: as above
  stamp = 0,                                         -- goes up each time it changes
  boxes = {},                                        -- the pop-up windows (ns.RoundBox)
}

-- The radius a kind of shape is meant to have just now, in screen pixels.
function ROUND.want(kind)
  local base = ROUND[kind]
  local r = ROUND.radius
  if not r then return base.r end
  if base.damp and r > 12 then r = 12 + (r - 12) * base.damp end
  return floor(base.r * r / 12 + 0.5)
end

function ROUND.steps(kind, r)
  local base = ROUND[kind]
  if r == base.r then return base end
  local out = {}
  for row = 1, r do
    local d = r - row + 0.5
    local inset = floor(r - math.sqrt(r * r - d * d) + 0.5)
    if inset > 0 then out[#out + 1] = inset end
  end
  return out
end

-- Cut a shape to radius `r`. Textures are made as they are needed, and take the colors the
-- others have.
function ROUND.cut(set, r)
  local insets = ROUND.steps(set.kind, r)
  set.at, set.depth, set.groups = r, #insets, {}
  for row, inset in ipairs(insets) do                 -- steps with the same inset share a strip
    local g = set.groups[#set.groups]
    if g and g.inset == inset then g.count = g.count + 1
    else set.groups[#set.groups + 1] = { first = row - 1, count = 1, inset = inset } end
  end
  set.n = 1 + (set.part and 1 or 2) * #set.groups
  for i = #set + 1, set.n do
    local t = set.parent:CreateTexture(nil, set.layer, nil, set.sub)
    if set.fade then t:SetTexture(FADE) end
    if set.role then
      RegTex(t, set.role)
      PaintTex(t, set.role, ns.Theme(), ns.BgAlpha())
    end
    if set.color then t:SetColorTexture(unpack(set.color)) end
    if set.tint then t:SetVertexColor(unpack(set.tint)) end
    set[i] = t
  end
  for i = 1, #set do set[i]:Hide() end
  set.on = false
end

-- part: nil rounds all four corners. "top", "bottom", "left" or "right" round only the two
-- corners on that side (the header, a button that is joined to the window); PlaceRounded can
-- be told another side later.
-- fade "top" or "bottom": the pieces show the theme's fade picture instead of a flat color,
-- cut up so that the fade runs unbroken across the whole shape.
local function Rounded(parent, layer, sub, role, kind, part, fade)
  local set = { parent = parent, layer = layer or "BACKGROUND", sub = sub or 3, role = role,
    kind = kind or "pill", part = part, side = part, fade = fade }
  function set:SetVertexColor(r, g, b, a)
    self.tint = { r, g, b, a }
    for i = 1, #self do self[i]:SetVertexColor(r, g, b, a) end
  end
  function set:SetColor(r, g, b, a)
    self.color = { r, g, b, a }
    for i = 1, #self do self[i]:SetColorTexture(r, g, b, a) end
  end
  ROUND.cut(set, ROUND[set.kind].r)
  return set
end
-- x, y: right and down from the top left corner of `rel`. side: as `part` above, for this
-- placing only. square: no corners at all, where something is joined on.
local function PlaceRounded(set, rel, x, y, w, h, side, square)
  side = side or set.side
  local u = Pixel()
  -- no rounder than the shape can hold; the window's no rounder than its title bar can
  local r = 0
  if not square then
    local across = (side == "left" or side == "right") and w or w / 2
    local down = (side == "top" or side == "bottom") and h or h / 2
    r = min(ROUND.want(set.kind), floor(across / u), floor(down / u))
    if set.kind == "win" then r = min(r, floor(HEAD_H / u)) end
    r = max(0, r)
  end
  if r ~= set.at then ROUND.cut(set, r) end
  local d = set.depth
  local least = (side and d + 2 or 2 * d + 4) * u
  w, h = max(least, floor(w / u + 0.5) * u), max(least, floor(h / u + 0.5) * u)
  local function put(t, dx, dy, tw, th)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", rel, "TOPLEFT", x + dx, -(y + dy))
    t:SetSize(tw, th)
    if set.fade == "top" then t:SetTexCoord(0, 1, dy / h, (dy + th) / h)
    elseif set.fade == "bottom" then t:SetTexCoord(0, 1, 1 - dy / h, 1 - (dy + th) / h) end
  end
  local n = #set.groups
  if side == "left" or side == "right" then
    local near = side == "left"
    put(set[1], near and d * u or 0, 0, w - d * u, h)                    -- the middle
    for i, g in ipairs(set.groups) do
      local inset = g.inset * u
      put(set[1 + i], near and g.first * u or w - (g.first + g.count) * u, inset, g.count * u, h - 2 * inset)
    end
  else
    local top = side == "top"
    put(set[1], 0, side == "bottom" and 0 or d * u, w, h - (side and 1 or 2) * d * u)   -- the middle
    for i, g in ipairs(set.groups) do
      local inset = g.inset * u
      if side ~= "bottom" then
        put(set[1 + i], inset, g.first * u, w - 2 * inset, g.count * u)                              -- top
      end
      if not top then
        local at = side == "bottom" and i or n + i
        put(set[1 + at], inset, h - (g.first + g.count) * u, w - 2 * inset, g.count * u)           -- bottom
      end
    end
  end
  local used = 1 + (side and 1 or 2) * n             -- the pieces this placing has put somewhere
  if not set.on or set.used ~= used then
    set.on, set.used = true, used
    for i = 1, #set do set[i]:SetShown(i <= used) end
  end
end

local function HideRounded(set)
  if set.on then
    set.on = false
    for i = 1, #set do set[i]:Hide() end
  end
end

ns.Rounded, ns.PlaceRounded, ns.HideRounded = Rounded, PlaceRounded, HideRounded

-- The window's corner radius as drawn, in window units.
function ns.CornerRadius()
  local u = Pixel()
  return max(0, min(ROUND.want("win"), floor(HEAD_H / u))) * u
end
function ns.CornerStamp() return ROUND.stamp end
function ns.RadiusOf(set) return (set.at or 0) * Pixel() end     -- as drawn, in window units
-- For shapes a file lays out itself: called again when the corners change.
function ns.OnCorners(place) ROUND.boxes[#ROUND.boxes + 1] = { Place = place } end

-- A rounded backing for a control: covers the frame (less `inset` all round) and follows the
-- theme's roundness, toned down like the settings tabs unless another kind is asked for.
-- Color it with back:SetColor(r, g, b, a); back.place() lays it out again.
function ns.Back(frame, layer, sub, role, kind, inset)
  local set = Rounded(frame, layer or "BACKGROUND", sub or 0, role, kind or "tab")
  inset = inset or 0
  function set.place()
    local w, h = (frame:GetWidth() or 0) - 2 * inset, (frame:GetHeight() or 0) - 2 * inset
    if w > 0 and h > 0 then PlaceRounded(set, frame, inset, inset, w, h) end
  end
  frame:HookScript("OnShow", set.place)
  frame:HookScript("OnSizeChanged", set.place)
  ns.OnCorners(set.place)
  set.place()
  return set
end-- A rounded backing for a pop-up window: an edge color with the fill just inside it.
-- edge: a theme role, or a color { r, g, b, a } of its own. box:Wash(alpha) adds the theme's
-- fade over the fill; box:Place() lays it out (done for you when the frame shows or resizes).
function ns.RoundBox(frame, kind, fill, edge, thick)
  local box = { thick = thick or 1 }
  box.edge = Rounded(frame, "BACKGROUND", -3, type(edge) == "string" and edge or nil, kind)
  box.fill = Rounded(frame, "BACKGROUND", -2, fill, kind)
  if type(edge) == "table" then box.edge:SetColor(unpack(edge)) end
  function box:Wash(alpha)
    self.top = Rounded(frame, "BACKGROUND", 1, nil, kind, nil, "top")
    self.bottom = Rounded(frame, "BACKGROUND", 1, nil, kind, nil, "bottom")
    ns.AddWashSets(self.top, self.bottom, alpha)
    TintWash(self.top, self.bottom, ns.Theme(), alpha)
    self:Place()
  end
  function box:Place()
    local w, h, t = frame:GetWidth() or 0, frame:GetHeight() or 0, self.thick
    if w <= 2 * t or h <= 2 * t then return end
    PlaceRounded(self.edge, frame, 0, 0, w, h)
    PlaceRounded(self.fill, frame, t, t, w - 2 * t, h - 2 * t)
    if self.top then
      PlaceRounded(self.top, frame, t, t, w - 2 * t, h - 2 * t)
      PlaceRounded(self.bottom, frame, t, t, w - 2 * t, h - 2 * t)
    end
  end
  local function place() box:Place() end
  frame:HookScript("OnShow", place)
  frame:HookScript("OnSizeChanged", place)
  ROUND.boxes[#ROUND.boxes + 1] = box
  box:Place()
  return box
end
-- A smoothly rounded block for the pull-out buttons, from one 128 pixel picture
-- (media\tab.tga) in up to nine pieces: corners, edges, middle. The corners are always a
-- whole number of screen pixels across and the picture is scaled to them, so the curve is
-- as smooth at any resolution, UI scale or window scale. `radius` is in window units.
local SOFT_PIC = "Interface\\AddOns\\Blizzcord\\media\\tab.tga"
local SOFT_F = 52 / 128              -- the part of the picture that is each corner
local SOFT_MID = { 0.45, 0.55 }      -- somewhere in the plain middle of it
local SOFT_COLS = { { 0, SOFT_F }, SOFT_MID, { 1 - SOFT_F, 1 } }

-- own: a shape with a color of its own, which the theme does not recolor (the count badge).
local function Soft(parent, layer, sub, radius, own)
  local set = { on = false, radius = radius or 5, own = own }
  for i = 1, 9 do
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 3)
    t:SetTexture(SOFT_PIC)
    t:Hide()
    set[i] = t
  end
  function set:SetColor(r, g, b, a)
    for i = 1, 9 do self[i]:SetVertexColor(r, g, b, a) end
  end
  if not own then softTargets[#softTargets + 1] = set end
  return set
end

-- side: which corners are round. "all", or the side they are on: "left", "right", "top",
-- "bottom" (the other side is joined to something and stays square).
local function PlaceSoft(set, rel, x, y, w, h, side)
  side = side or "all"
  local u = Pixel()
  w, h = max(2 * u, floor(w / u + 0.5) * u), max(2 * u, floor(h / u + 0.5) * u)
  local radius = set.radius
  if not set.own and ROUND.radius then radius = radius * ROUND.radius / 12 end   -- the theme's corners
  local c = floor(radius / u + 0.5) * u
  c = max(u, min(c, floor(w / 2 / u) * u, floor(h / 2 / u) * u))
  local l = (side == "all" or side == "left" or side == "top" or side == "bottom") and c or 0
  local r = (side == "all" or side == "right" or side == "top" or side == "bottom") and c or 0
  local t = (side == "all" or side == "top" or side == "left" or side == "right") and c or 0
  local b = (side == "all" or side == "bottom" or side == "left" or side == "right") and c or 0
  local cw, rh = { l, w - l - r, r }, { t, h - t - b, b }
  local n, oy = 0, 0
  for row = 1, 3 do
    local ox = 0
    for col = 1, 3 do
      n = n + 1
      local piece = set[n]
      if cw[col] > 0 and rh[row] > 0 then
        local cols, rows = SOFT_COLS[col], SOFT_COLS[row]
        piece:ClearAllPoints()
        piece:SetPoint("TOPLEFT", rel, "TOPLEFT", x + ox, -(y + oy))
        piece:SetSize(cw[col], rh[row])
        piece:SetTexCoord(cols[1], cols[2], rows[1], rows[2])
        piece:Show()
      else
        piece:Hide()
      end
      ox = ox + cw[col]
    end
    oy = oy + rh[row]
  end
  set.on = true
end

local function HideSoft(set)
  if set.on then
    set.on = false
    for i = 1, 9 do set[i]:Hide() end
  end
end
ns.Soft, ns.PlaceSoft, ns.HideSoft = Soft, PlaceSoft, HideSoft

-- The unread count's badge: a small rounded pill on the right of a row. It answers to the
-- calls of a plain texture (SetColorTexture, Show, Hide), and `anchor` is what the number is
-- centred on. Fit widens it for a longer number ("99+").
local BADGE_W, BADGE_H = 16, 13
local function Badge(parent)
  local anchor = parent:CreateTexture(nil, "ARTWORK")
  anchor:SetSize(BADGE_W, BADGE_H)
  anchor:SetPoint("RIGHT", -5, 0)
  local shape = Soft(parent, "ARTWORK", 0, 6, true)
  local b = { anchor = anchor, shape = shape, w = BADGE_W, h = BADGE_H, min = BADGE_W }
  local function place() PlaceSoft(shape, anchor, 0, 0, b.w, b.h) end
  function b:SetColorTexture(r, g, bl, a) shape:SetColor(r, g, bl, a or 1) end
  function b:Show() place() end
  function b:Hide() HideSoft(shape) end
  function b:IsShown() return shape.on end
  -- for the list's text size: the pill grows with the number in it
  function b:Size(size)
    self.h = BADGE_H + size - LIST_SIZE
    self.min = BADGE_W + size - LIST_SIZE
    self.w = self.min
    anchor:SetSize(self.w, self.h)
    if shape.on then place() end
  end
  function b:Fit(fs)
    local w = max(self.min, floor((fs:GetStringWidth() or 0) + 7.5))
    if w == self.w then return end
    self.w = w
    anchor:SetWidth(w)
    if shape.on then place() end
  end
  return b
end

-- A pull-out button: a smooth rounded shape. `side` is where its corners are round:
-- "left", "right", "top", "bottom" (away from what it is joined to) or "all".
-- tab.flat: flat pieces from the square look, switched off when the window is rounded.
local function ShapeTab(tab, side)
  if not (tab and tab.shape) then return end
  local round = cfg.shape == "round"
  local soft = round or #tab.flat == 0
  local key = (soft and side or "flat") .. (tab:GetWidth() or 0) .. "x" .. (tab:GetHeight() or 0) .. Pixel() .. "r" .. (ROUND.radius or "")
  if tab.shapeKey == key then return end
  tab.shapeKey = key
  for _, t in ipairs(tab.flat) do t:SetShown(not round) end
  if soft then
    PlaceSoft(tab.shape, tab, 0, 0, tab:GetWidth() or 0, tab:GetHeight() or 0, side)
  else
    HideSoft(tab.shape)
  end
end
ns.ShapeTab = ShapeTab

-- The "new messages" pair and the "Jump to present" pill: frosted glass. A window cannot blur
-- what is behind it, so the frost is faked: a pale base under a see-through color, and a faint
-- sheen over the top half. Always rounded, whatever the window's shape.
local PILL_H = 20
local function FrostMake(btn)
  local f = {
    edge = Soft(btn, "BACKGROUND", 1, 10, true),    -- the pale base, which shows as a rim
    body = Soft(btn, "BACKGROUND", 2, 9, true),     -- the color, one pixel in
    gloss = btn:CreateTexture(nil, "BACKGROUND", nil, 3),
  }
  btn.frost = f
  return f
end

-- side: which end is round ("left", "right", or "all").
local function FrostPlace(btn, side)
  local f = btn.frost
  local w, h = btn:GetWidth() or 0, btn:GetHeight() or 0
  local key = side .. w .. "x" .. h .. Pixel()
  if f.key == key then return end
  f.key = key
  PlaceSoft(f.edge, btn, 0, 0, w, h, side)
  PlaceSoft(f.body, btn, 1, 1, max(2, w - 2), max(2, h - 2), side)
  local inL = (side == "right") and 2 or 8
  local inR = (side == "left") and 2 or 8
  f.gloss:ClearAllPoints()
  f.gloss:SetPoint("TOPLEFT", btn, "TOPLEFT", inL, -2)
  f.gloss:SetPoint("BOTTOMRIGHT", btn, "TOPRIGHT", -inR, -floor(h * 0.45))
end

-- base: the pale color under it (r, g, b, a); body: the color; sheen: how bright the top is.
local function FrostColor(btn, base, body, sheen)
  local f = btn.frost
  f.edge:SetColor(base[1], base[2], base[3], base[4])
  f.body:SetColor(body[1], body[2], body[3], body[4])
  f.gloss:SetColorTexture(1, 1, 1, sheen)
end

-- The accent coloring (the "new" half and the pills): a deep rim round a mostly opaque accent.
local function FrostAccent(btn)
  local th = ns.Theme()
  local ar, ag, ab = H(th.accent)
  FrostColor(btn, { ar * 0.25, ag * 0.25, ab * 0.25, 0.95 }, { ar, ag, ab, 0.86 }, 0.18)
end
ns.FrostMake, ns.FrostPlace, ns.FrostAccent = FrostMake, FrostPlace, FrostAccent

-- Is the mouse on the chat (or on one of its pills)? The scroll arrows only show then.
function ns.MouseOnChat(smf, ...)
  if smf:IsMouseOver() then return true end
  for i = 1, select("#", ...) do
    local f = select(i, ...)
    if f:IsMouseOver() then return true end
  end
  return false
end

-- Is there older chat above what is showing? (the "scroll up" arrows)
function ns.CanScrollUp(smf)
  local off = smf:GetScrollOffset() or 0
  if smf.GetMaxScrollRange then
    local ok, max = pcall(smf.GetMaxScrollRange, smf)
    if ok and type(max) == "number" then return off < max end
  end
  local fits = floor((smf:GetHeight() or 0) / ((cfg.fontSize or 12) + 3))
  return smf:GetNumMessages() - off > fits
end

-- A click pages up; with Shift it goes right to the oldest.
function ns.ScrollUpClick(smf)
  if IsShiftKeyDown and IsShiftKeyDown() then smf:ScrollToTop() else smf:PageUp() end
end
local function ApplyFrost()
  local th = ns.Theme()
  local ar, ag, ab = H(th.accent)
  -- (mostly opaque: chat text behind a pill must not show through and fight its own text)
  FrostAccent(W.jump)
  FrostAccent(W.up)
  FrostAccent(W.newGo)
  FrostColor(W.newRead, { ar * 0.25, ag * 0.25, ab * 0.25, 0.95 }, { 0, 0, 0, 0.74 }, 0.08)
  W.jumpTex:SetVertexColor(H(th.onFrost))
  W.upTex:SetVertexColor(H(th.onFrost))
  W.newTex:SetVertexColor(H(th.onFrost))
end

-- Every tooltip for something in the window appears in one place: beside the window, at its
-- top, on the right (on the left when there is no room), so it never covers the chat.
local TIP_ROOM = 340
local function TipAt(owner)
  local win = W.win
  local right, screen = win and win:GetRight(), UIParent:GetRight()
  if not (right and screen) then
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    return
  end
  local ratio = (win:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
  local per = ratio / (GameTooltip:GetScale() or 1)        -- window units -> the tooltip's own
  GameTooltip:SetOwner(owner, "ANCHOR_NONE")
  GameTooltip:ClearAllPoints()
  local inset = (ns.SideInset and ns.SideInset("RIGHT") or 0) + 8
  if screen - (right + inset) * ratio >= TIP_ROOM then
    GameTooltip:SetPoint("TOPLEFT", win, "TOPRIGHT", inset * per, 0)
  else
    local gap = (ns.SideInset and ns.SideInset("LEFT") or 0) + 8
    GameTooltip:SetPoint("TOPRIGHT", win, "TOPLEFT", -gap * per, 0)
  end
end
ns.TipAt = TipAt
local function MiniButton(parent, text, w, h, onClick, tip)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.hl = ns.Back(b)
  local fs = FS(b, 12, "dim")
  fs:SetPoint("CENTER", 0, 0)
  fs:SetJustifyH("CENTER")
  fs:SetText(text)
  b.fs = fs
  b:SetScript("OnEnter", function(self)
    self.hl:SetColor(unpack(ns.Theme().hover))
    if tip then
      TipAt(self)
      GameTooltip:SetText(tip)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self)
    self.hl:SetColor(0, 0, 0, 0)
    GameTooltip:Hide()
  end)
  b:SetScript("OnClick", onClick)
  return b
end

ns.MiniButton = MiniButton

-- ---------------------------------------------------------------------------
-- Text helpers
-- ---------------------------------------------------------------------------
-- Follows the game: the chat timestamp format if one is chosen (Options > Social),
-- otherwise the 12 / 24 hour choice of the game's clock.
local function TimeStr(ts)
  local fmt = GetCVar and GetCVar("showTimestamps")
  if type(fmt) == "string" and fmt ~= "" and fmt ~= "none" then
    return (date(fmt, ts):gsub("%s+$", ""))
  end
  if GetCVar and GetCVar("timeMgrUseMilitaryTime") == "1" then return date("%H:%M", ts) end
  return (date("%I:%M %p", ts):gsub("^0", ""))
end

local function DayKey(ts)
  return date("%Y%m%d", ts)
end

local function StripEscapes(s)
  s = s:gsub("|H.-|h(.-)|h", "%1")
  s = s:gsub("|T.-|t", "")
  s = s:gsub("|A.-|a", "")
  s = s:gsub("|c%x%x%x%x%x%x%x%x", "")
  s = s:gsub("|r", "")
  return s
end

ns.TimeStr, ns.StripEscapes, ns.H = TimeStr, StripEscapes, H

-- Wrap occurrences of `name` in gold, but never inside a hyperlink or a color code.
local function GoldName(body, name, goldHex, wholeWord)
  local low = body:lower()
  local out, pos = {}, 1
  while true do
    local s, e = low:find(name, pos, true)
    if not s then break end
    local pre = body:sub(1, s - 1)
    local inLink = false
    local lh = pre:match(".*()|H")
    if lh then
      local cnt = 0
      for _ in pre:sub(lh):gmatch("|h") do cnt = cnt + 1 end
      if cnt < 2 then inLink = true end
    end
    local hex = pre:match("|c(%x*)$")
    if (hex and #hex < 8) or pre:sub(-1) == "|" or (wholeWord and not ns.IsWholeWord(low, s, e)) then
      inLink = true                                   -- leave this one alone
    end
    out[#out + 1] = body:sub(pos, s - 1)
    if inLink then
      out[#out + 1] = body:sub(s, e)
    else
      out[#out + 1] = "|cff" .. goldHex .. body:sub(s, e) .. "|r"
    end
    pos = e + 1
  end
  out[#out + 1] = body:sub(pos)
  return table.concat(out)
end

ns.GoldName = GoldName

local MENTION_BAR = "|TInterface\\Buttons\\WHITE8X8:12:2:0:0:8:8:0:8:0:8:255:211:77|t "
local INDENT = "   "

-- Grouped layout header: icon, time, (level), first name, last name.
local function HeaderString(rec, th, oneLine, gap)
  -- A message frame has one font size, so the header can't use a bigger font; a bigger
  -- class icon makes its line taller instead (about 3px over the text size; the
  -- one-line layout keeps the icon at text size).
  local icon = cfg.showIcon and ns.ClassIcon(rec.class, (cfg.fontSize or 13) + (oneLine and 1 or 3)) or ""
  if icon ~= "" then icon = (gap or icon) .. " " end     -- gap: room left for an icon drawn as a texture
  local level = cfg.showLevel and (ns.LevelOf(rec.author) or rec.level)
  local lv = level and format(" |cff%s(%d)|r", th.dim, level) or ""
  local col = ns.ClassHex(rec.class) or th.text
  local name
  if rec.link then
    name = format("|cff%s|H%s|h%s|h|r", col, rec.link, rec.author)
  else
    name = format("|cff%s%s|r", col, rec.author)
  end
  return format("%s|cff%s%s|r%s %s", icon, th.faint, TimeStr(rec.ts), lv, name)
end

-- ---------------------------------------------------------------------------
-- Separators between speakers (Settings > Chat). A "group" is one speaker's run of
-- messages in one channel (up to 5 minutes apart), or one channel's run of notices.
--   line: a divider between groups      gap: a blank line between groups
--   name: a line beside the name        bar: a class-colored edge on each message
-- ---------------------------------------------------------------------------
local function SameGroup(prev, rec)
  if not prev or prev.secret or rec.secret then return false end
  if prev.kind ~= rec.kind or prev.convKey ~= rec.convKey or prev.from ~= rec.from then return false end
  if rec.kind ~= "speech" then return true end
  return prev.author == rec.author and (rec.ts - prev.ts) < 300
end

-- A strip of solid color drawn inline with the text.
local function Strip(height, width, hex)
  local r, g, b = H(hex)
  return format("|TInterface\\Buttons\\WHITE8X8:%d:%d:0:0:8:8:0:8:0:8:%d:%d:%d|t",
    height, width, floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5))
end

-- The message frame's own record of its newest line.
local function NewestEntry()
  local hb = W.smf.historyBuffer
  return hb and hb.GetEntryAtIndex and hb:GetEntryAtIndex(1)
end

-- The same for the visible line `fs`, number `i` from the bottom.
local function LineEntry(i, fs)
  if fs.messageInfo then return fs.messageInfo end
  local hb = W.smf.historyBuffer
  return hb and hb.GetEntryAtIndex and hb:GetEntryAtIndex(i + (W.smf:GetScrollOffset() or 0))
end

-- Remember which message the newest line belongs to, for the react button.
local function TagLine(rec)
  local entry = NewestEntry()
  if entry then entry.bzRec = rec end
end

-- Separator lines are textures laid over the chat rows, never pictures inside the
-- text: a picture even slightly too wide for its row gets cut off by the game, which
-- then prints its code ("|TInterface\Buttons\...") instead.
-- Mark the newest row for a line starting `left` pixels along it.
local function TagRule(left)
  local entry = NewestEntry()
  if entry then entry.bzRule = left end
end

-- Where a line goes after `text`: just past its end.
local function TextWidth(text)
  if not W.ruler then
    W.ruler = W.win:CreateFontString(nil, "OVERLAY")
    W.ruler:Hide()
  end
  local m = W.ruler
  m:SetFont(FontPath(), cfg.fontSize, "")
  m:SetText(text)
  return floor((m.GetUnboundedStringWidth and m:GetUnboundedStringWidth()) or m:GetStringWidth())
end

local function AfterText(text)
  return TextWidth(text) + 6
end

-- Faces typed as text (:) :D <3 ...) shown as their pictures. What is sent is the text, so
-- people without Blizzcord read it as usual and nothing extra is posted. Only a word that
-- is a face by itself counts (not the :/ in a web address), with ., ! or ? allowed after.
local function FaceSwap(body)
  if cfg.facePics == false or not ns.FaceIndex or not body:find("[:;<>%-xX8O]") then return body end
  local size = (cfg.fontSize or 13) + 2
  local out, any, at, len = {}, false, 1, #body
  while at <= len do
    local s, e, space, word = body:find("^(%s*)(%S+)", at)
    if not s then out[#out + 1] = body:sub(at); break end
    at = e + 1
    local idx, tail = ns.FaceIndex(word), ""
    if not idx then
      local c, x = word:match("^(.-)([%.!%?]+)$")
      if c and c ~= "" then idx, tail = ns.FaceIndex(c), x end
    end
    if idx then
      out[#out + 1] = space .. ns.FaceIcon(idx, size) .. tail
      any = true
    else
      out[#out + 1] = space .. word
    end
  end
  return any and table.concat(out) or body
end
-- Lays the lines over whichever rows are showing; runs every frame so they stay with
-- their rows through scrolling, new messages and resizing.
local function PlaceRules()
  local smf = W.smf
  local lines = smf.visibleLines
  if type(lines) ~= "table" then return end
  local rules = W.rules
  local n = 0
  local sep = cfg.separator
  if (sep == "line" or sep == "name") and smf:IsShown() then
    local width = smf:GetWidth() or 0
    local _, foot, _, tall = smf:GetRect()
    for i = 1, #lines do
      local fs = lines[i]
      local entry = fs:IsShown() and LineEntry(i, fs)
      local left = entry and entry.bzRule
      local room = left and floor(width - 8 - left)
      -- The game keeps rows that have gone above the chat and only clips their text, so
      -- a line is drawn only while the middle of its row is inside the message area.
      if room and foot then
        local _, b, _, h = fs:GetRect()
        local mid = b and not (issecret(b) or issecret(h)) and b + h / 2
        if not (mid and mid > foot and mid < foot + tall) then room = nil end
      end
      -- a line after a name needs some length to be worth drawing
      if room and room >= (left > 0 and 24 or 1) then
        n = n + 1
        local t = rules[n]
        if not t then
          t = smf:CreateTexture(nil, "ARTWORK")
          t:SetHeight(1)
          rules[n] = t
        end
        local hex = ns.Theme().faint
        if t.row ~= fs or t.left ~= left or t.room ~= room or t.hex ~= hex then
          t.row, t.left, t.room, t.hex = fs, left, room, hex
          t:ClearAllPoints()
          t:SetPoint("LEFT", fs, "LEFT", left, 0)
          t:SetWidth(room)
          t:SetColorTexture(H(hex))
        end
        t:Show()
      end
    end
  end
  for i = n + 1, #rules do rules[i]:Hide() end
end

-- ---------------------------------------------------------------------------
-- The window's look. Square: as ever. Round: the channel list and the chat become
-- rounded panels with a gap between them, and the hard lines go. The input line is a
-- rounded pill when the input line is set to Rounded.
-- ---------------------------------------------------------------------------
local function PlaceLook()
  local chrome, comp = W.chrome, W.comp
  if not (chrome and comp and W.cardRail) then return end
  local round = cfg.shape == "round"
  local pill = cfg.inputStyle == "pill"
  local cw, ch = chrome:GetWidth() or 0, chrome:GetHeight() or 0
  local pw = comp:GetWidth() or 0
  local rw, lk = W.railW or 0, W.look
  local minimized = W.minimized and not W.slide
  local joined = round and ns.TopDrawerJoined and ns.TopDrawerJoined() or false
  local up = cfg.inputTop and true or false                      -- input line on top, title bar below
  if lk and lk.round == round and lk.joined == joined and lk.pill == pill and lk.cw == cw and lk.ch == ch and lk.pw == pw
      and lk.rw == rw and lk.ph == COMP_H and lk.min == minimized and lk.up == up then
    return
  end
  W.look = { round = round, pill = pill, cw = cw, ch = ch, pw = pw, rw = rw, ph = COMP_H, min = minimized,
    joined = joined, up = up }
  if W.grip then
    local inside = ROUND.radius and max(0, ns.CornerRadius() * 0.3 - 2) or 0
    W.grip:ClearAllPoints()
    W.grip:SetPoint("BOTTOMRIGHT", -1 - inside, 1 + inside)
  end
  if W.railTab then
    local rt = W.railTab
    rt:SetShown(not minimized)
    rt:ClearAllPoints()
    -- on the line between the list and the chat, halfway down the list
    rt:SetPoint("CENTER", chrome, "TOPLEFT", rw + (round and 1 or 0), -((up and 0 or HEAD_H) + (ch - HEAD_H) / 2))
    rt.shapeKey = nil
    ShapeTab(rt, "all")
  end
  if round then
    -- the activity panel carries on from one edge: square there, so the two read as one
    local keep = joined == "UP" and "bottom" or joined == "DOWN" and "top" or nil
    PlaceRounded(W.roundWin, chrome, 0, 0, cw, ch, keep)
    PlaceRounded(W.roundHead, W.head, 0, 0, cw, HEAD_H, up and "bottom" or "top", joined == (up and "DOWN" or "UP"))
    PlaceRounded(W.roundWashTop, chrome, 0, 0, cw, ch, keep)
    PlaceRounded(W.roundWashBottom, chrome, 0, 0, cw, ch, keep)
  else
    HideRounded(W.roundWashTop)
    HideRounded(W.roundWashBottom)
    HideRounded(W.roundWin)
    HideRounded(W.roundHead)
  end
  if (W.compExtra or 0) > 0 then ns.Safe(ns.GrowComposer, W.compEB) end   -- the line's width changed: wrap again
  if round and not minimized and ch - HEAD_H - COMP_H > 30 then
    PlaceRounded(W.cardRail, W.rail, 4, 3, rw - 6, ch - HEAD_H - 8)
    PlaceRounded(W.cardChat, chrome, rw + 4, (up and COMP_H or HEAD_H) + 3, cw - rw - 8, ch - HEAD_H - COMP_H - 5)
  else
    HideRounded(W.cardRail)
    HideRounded(W.cardChat)
  end
  if pill then
    PlaceRounded(W.pill, comp, 8, 6, pw - 16, COMP_H - 12)
  else
    HideRounded(W.pill)
  end
end

-- The reactions under a message; each one can be clicked to add or take back yours.
local function ReactionLine(rec, th, edge)
  local list = ns.ReactionsOf and ns.ReactionsOf(rec)
  if not list then return end
  local parts = {}
  for i, r in ipairs(list) do
    parts[i] = format("|cff%s|Hbzr:%d:%s|h%s %d|h|r", r.mine and th.gold or th.dim, rec.seq, r.id,
      ns.ReactionIcon(r.id, cfg.fontSize + 2), r.count)
  end
  W.smf:AddMessage(edge .. INDENT .. table.concat(parts, "    "), 1, 1, 1)
  TagLine(rec)
end

-- Your own messages are whisper pink in every chat; whispers you receive are the
-- normal text color. Returns nil to leave a line as it is.
local SENT = { WHISPER_INFORM = true, BN_WHISPER_INFORM = true }
local RECEIVED = { WHISPER = true, BN_WHISPER = true }
local GUILD_GREEN = { 0.25, 1, 0.25 }     -- the game's guild chat green

local function MessageColor(rec, th)
  -- a chat given its own color; a copy in a feed keeps the color of where it was said
  local picked = cfg.chatColors[rec.from or rec.convKey]
  if picked and not (SENT[rec.etype] or rec.mine) then return H(picked) end
  if rec.etype == "GUILD" and rec.kind == "speech" and not rec.mine then
    if th.guild then return H(th.guild) end       -- a custom theme's own
    local info = _G.ChatTypeInfo and _G.ChatTypeInfo.GUILD
    if info and info.r then return info.r, info.g, info.b end
    return GUILD_GREEN[1], GUILD_GREEN[2], GUILD_GREEN[3]
  end
  if SENT[rec.etype] or (rec.kind == "speech" and rec.mine) then
    if th.mine then return H(th.mine) end         -- a custom theme's own
    local info = _G.ChatTypeInfo and _G.ChatTypeInfo.WHISPER
    if info then return info.r, info.g, info.b end
    return 1, 0.5, 1
  end
  if RECEIVED[rec.etype] then return H(th.text) end
  return nil
end

-- Your name and alert words in gold, in a message that is about you.
local function Highlight(rec, th)
  local body = rec.body
  if rec.mention then
    if ns.myNameLower then body = GoldName(body, ns.myNameLower, th.gold) end
    for _, word in ipairs(ns.AlertWords()) do body = GoldName(body, word, th.gold, true) end
  end
  return body
end

-- One message as a single line, for the top drawer (the one-line layout, whatever the
-- chat itself uses). `source` says where it came from. Returns text, r, g, b.
function ns.FeedLine(rec, source)
  if rec.secret then return rec.text, rec.r, rec.g, rec.b end
  local th = ns.Theme()
  local r, g, b = MessageColor(rec, th)
  if rec.kind == "speech" then
    if not r then r, g, b = H(th.text) end
    return format("%s%s: %s", source, HeaderString(rec, th, true), Highlight(rec, th)), r, g, b
  end
  return format("|cff%s%s|r %s%s", th.faint, TimeStr(rec.ts), source, rec.text), r or rec.r, g or rec.g, b or rec.b
end

-- Adds the line(s) for one record. `prev` is the previously rendered record
-- (for grouping and day dividers). Returns rec.
local function RenderRec(rec, prev)
  local smf = W.smf
  local th = ns.Theme()
  local tr, tg, tb = H(th.text)
  local sep = cfg.separator

  if not rec.secret and prev and not prev.secret and DayKey(prev.ts) ~= DayKey(rec.ts) then
    smf:AddMessage(format("|cff%s----  %s  ----|r", th.faint, date("%A, %B %d", rec.ts)), 1, 1, 1)
    prev = nil
  end

  local starts = not SameGroup(prev, rec)
  if starts and prev then
    if sep == "line" then
      smf:AddMessage(" ", 1, 1, 1)
      TagRule(0)
    elseif sep == "gap" then
      smf:AddMessage(" ", 1, 1, 1)
    end
  end

  if rec.secret then
    smf:AddMessage(rec.text, rec.r, rec.g, rec.b)
    return rec
  end

  -- Merged view (several channels selected): say where each line came from.
  -- A copy in a feed always says where it was said.
  local srcLabel, srcShort = "", ""
  local tag, label, color
  if rec.from then
    tag, label, color = ns.SourceInfo(rec.from)
  elseif W.merged then
    local c = ns.convs[rec.convKey]
    if c then tag, label, color = c.tag, c.label, c.color end
    -- your own side of a whisper says who it went to
    if c and c.isWhisper and rec.mine then tag = "to " .. c.label end
  end
  if tag then
    local chex = ns.RGB2Hex(color[1], color[2], color[3])
    srcLabel = format("|cff%s%s|r", chex, label)
    srcShort = format("|cff%s[%s]|r ", chex, tag)
  end

  local wr, wg, wb = MessageColor(rec, th)
  if rec.kind == "speech" then
    if wr then tr, tg, tb = wr, wg, wb end
    local body = Highlight(rec, th)
    body = FaceSwap(body)
    local bar = rec.mention and cfg.fancy ~= false and MENTION_BAR or ""
    -- side bar style: a class-colored edge (gold for a mention) instead of the mention bar
    local edge = ""
    if sep == "bar" then
      edge = Strip(cfg.fontSize, 2, rec.mention and th.gold or ns.ClassHex(rec.class) or th.dim) .. " "
      bar = ""
    end
    -- The lines of one message, top to bottom as they read. Where new chat comes in at the
    -- top the game stacks each line above the one before it, so they are added last first.
    local steps = {}
    if cfg.layout == "line" then
      -- same order as the grouped header: [channel] icon time (level) First Last: text
      local line = format("%s%s%s%s: %s", edge, bar, srcShort, HeaderString(rec, th, true), body)
      steps[#steps + 1] = function()
        smf:AddMessage(line, tr, tg, tb)
        TagLine(rec)
        if sep == "name" and starts then TagRule(AfterText(line)) end
      end
    else
      if starts then
        -- one channel: icon time (level) First Last.
        -- several: the channel on its own line, then icon time (level) First Last
        local first, second = edge .. HeaderString(rec, th), nil
        if srcLabel ~= "" then first, second = edge .. srcLabel, first end
        steps[#steps + 1] = function()
          smf:AddMessage(first, tr, tg, tb)
          if sep == "name" then TagRule(AfterText(first)) end
        end
        if second then steps[#steps + 1] = function() smf:AddMessage(second, tr, tg, tb) end end
      end
      steps[#steps + 1] = function()
        smf:AddMessage(edge .. INDENT .. bar .. body, tr, tg, tb)
        TagLine(rec)
      end
    end
    steps[#steps + 1] = function() ReactionLine(rec, th, edge) end
    if cfg.flowDown then
      for i = #steps, 1, -1 do steps[i]() end
    else
      for i = 1, #steps do steps[i]() end
    end
  else
    smf:AddMessage(format("|cff%s%s|r %s%s", th.faint, TimeStr(rec.ts), srcShort, rec.text),
      wr or rec.r, wg or rec.g, wb or rec.b)
  end
  return rec
end

-- The records of every selected conversation, oldest first.
-- By time; lines in the same second keep their arrival order (saved lines from
-- earlier sessions have older times than anything live).
local function ViewRecords(perConv)
  local all = {}
  for key in pairs(W.selected) do
    local c = ns.convs[key]
    if c then
      local h = c.history
      for i = max(1, #h - perConv + 1), #h do all[#all + 1] = h[i] end
    end
  end
  table.sort(all, function(a, b)
    if a.ts ~= b.ts then return a.ts < b.ts end
    return a.seq < b.seq
  end)
  return ns.WithoutCopies(all)
end

-- The current view as plain text, for the copy window.
function ns.ViewText()
  local out = {}
  local many = ns.SelectedCount() > 1
  for _, rec in ipairs(ViewRecords(1000)) do
    local line
    if rec.secret then
      line = "[protected message]"
    else
      local c = many and ns.convs[rec.convKey]
      local where = c and ("[" .. c.label .. "] ") or ""
      if rec.from then where = "[" .. select(2, ns.SourceInfo(rec.from)) .. "] " end
      if rec.kind == "speech" then
        line = TimeStr(rec.ts) .. " " .. where .. rec.author .. ": " .. rec.body
      else
        line = TimeStr(rec.ts) .. " " .. where .. rec.text
      end
      line = StripEscapes(line):gsub("|cn.-:", ""):gsub("|K.-|k", "?"):gsub("|n", "\n")
    end
    out[#out + 1] = line
  end
  return table.concat(out, "\n")
end

function ns.RenderAll()
  local smf = W.smf
  if not smf then return end
  if ns.RenderTopDrawer then ns.RenderTopDrawer() end   -- same theme, font and name settings
  if ns.SecondRender then ns.SecondRender() end
  smf:Clear()
  W.lastRec, W.newAt = nil, nil

  local th = ns.Theme()
  W.merged = ns.SelectedCount() > 1
  local list
  if W.merged then
    list = ViewRecords(250)             -- several channels: interleave their histories
  else
    local conv = ns.convs[W.active]
    if not conv then return end
    list = conv.history
  end
  local first = max(1, #list - 249)
  local mark = W.newMark                -- the first message you haven't seen
  for i = first, #list do
    local rec = list[i]
    if mark and (rec == mark or (i == first and mark.ts < rec.ts)) then
      smf:AddMessage(format("|cff%s----  NEW  ----|r", th.red), 1, 1, 1)
      W.lastRec, mark = nil, nil
      W.newAt, W.newCount = smf:GetNumMessages(), #list - i + 1
    end
    W.lastRec = RenderRec(rec, W.lastRec)
  end
  smf:ScrollToBottom()
end

-- Is the NEW line above what fits on screen? Once you have had it in view, that's that.
local function NewAbove()
  local smf = W.smf
  if not W.newAt or W.newSeen == W.newMark then return false end
  local after = smf:GetNumMessages() - W.newAt
  local fits = floor(smf:GetHeight() / (cfg.fontSize + 3))
  if after - (smf:GetScrollOffset() or 0) < fits then
    if not (W.minimized or W.slide) then W.newSeen = W.newMark end
    return false
  end
  return true
end

-- Scroll so the line sits just above the first new messages.
local function ShowNewLine()
  if not W.newAt then return end
  W.smf:SetScrollOffset(max(0, W.smf:GetNumMessages() - W.newAt - 2))
end

function ns.RenderAppend(rec)
  W.lastRec = RenderRec(rec, W.lastRec)
end

-- ---------------------------------------------------------------------------
-- Links
-- ---------------------------------------------------------------------------
-- Links whose tooltip can be shown on hover. Profession links ("trade:") must never
-- go in here: giving one to a tooltip opens the profession window.
local TIPS = {
  item = true, spell = true, enchant = true, quest = true, achievement = true, talent = true,
  currency = true, unit = true, glyph = true, instancelock = true, battlepet = true,
  azessence = true, mount = true, transmogappearance = true, conduit = true, keystone = true,
}

-- A message on screen, by the number in a reaction's link.
local function ShownRecord(seq)
  for key in pairs(W.selected) do
    local c = ns.convs[key]
    local h = c and c.history
    for i = h and #h or 0, 1, -1 do
      if h[i].seq == seq then return h[i] end
    end
  end
end

local function ReactionLink(link)
  if type(link) ~= "string" then return nil end
  local seq, id = link:match("^bzr:(%d+):(%a+)$")
  if not seq then return nil end
  return ShownRecord(tonumber(seq)), id
end

local function LinkEnter(owner, link, text)
  local t = type(link) == "string" and link:match("^(%a+):")
  if t == "bzr" then
    local rec, id = ReactionLink(link)
    for _, r in ipairs(rec and ns.ReactionsOf(rec) or {}) do
      if r.id == id then
        TipAt(owner)
        GameTooltip:SetText(ns.ReactionName(id))
        GameTooltip:AddLine(table.concat(r.names, ", "), 1, 1, 1, true)
        GameTooltip:Show()
      end
    end
    return
  end
  if t == "trade" then
    TipAt(owner)
    GameTooltip:SetText(type(text) == "string" and text or "Profession")
    GameTooltip:AddLine("Click to open", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  elseif t and TIPS[t] then
    TipAt(owner)
    local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, link)
    if ok then GameTooltip:Show() else GameTooltip:Hide() end
  end
end

local function LinkClick(link, text, button)
  if type(link) == "string" and link:find("^bzr:") then
    local rec, id = ReactionLink(link)
    if rec then
      GameTooltip:Hide()
      ns.Safe(ns.ToggleReaction, rec, id)
    end
    return
  end
  local cf = _G.SELECTED_CHAT_FRAME or _G.DEFAULT_CHAT_FRAME
  local function open()
    if not _G.SetItemRef then return false, "no SetItemRef" end
    return pcall(_G.SetItemRef, link, text, button, cf)
  end
  if ns.ChatNameMenu then ns.ChatNameMenu(link, button, open) else open() end
end

ns.LinkEnter, ns.LinkClick, ns.MakeBorder, ns.FontPath = LinkEnter, LinkClick, MakeBorder, FontPath

-- ---------------------------------------------------------------------------
-- Rail (channel list)
-- ---------------------------------------------------------------------------
-- The key held while clicking to add a channel to the view (Settings > Channels).
local MULTI_KEYS = {
  ctrl = { "Ctrl", function() return IsControlKeyDown() end },
  shift = { "Shift", function() return IsShiftKeyDown() end },
  alt = { "Alt", function() return IsAltKeyDown() end },
}
local function MultiKey()
  return MULTI_KEYS[cfg.multiKey] or MULTI_KEYS.ctrl
end

-- What each entry in the list is, for its tooltip: { description, command that talks there }
local ABOUT = {
  quests   = { "Quests you accept, make progress on, finish or fail." },
  say      = { "Heard by players close to you. Yells, emotes and NPC talk show here too.", "/s" },
  party    = { "Your party only.", "/p" },
  raid     = { "Everyone in your raid, including raid warnings.", "/raid" },
  instance = { "Your dungeon or battleground group.", "/i" },
  guild    = { "Your guild. The message of the day shows here.", "/g" },
  officer  = { "Guild officers only.", "/o" },
  loot     = { "Loot, money, experience, honor, reputation and skill-ups." },
  system   = { "Game messages and notices." },
  chx      = { "Chat channel messages that have no channel number." },
  whisperx = { "Private messages whose sender could not be read." },

  ["ch:general"]          = { "General talk and questions for everyone in your zone." },
  ["ch:trade"]            = { "Buying and selling, with a wider audience than TradeLocal." },
  ["ch:trade (services)"] = { "Offering and asking for services, such as crafting and summons." },
  ["ch:trade (local)"]    = { "Local trade chat for %s only. Use Trade to reach more players." },
  ["ch:localdefense"]     = { "Warnings when your zone is under attack." },
  ["ch:worlddefense"]     = { "Warnings about attacks anywhere in the world." },
  ["ch:lookingforgroup"]  = { "Finding players for dungeons and group quests." },
  ["ch:guildrecruitment"] = { "Guilds looking for members, and players looking for a guild." },
}

local ONLINE, OFFLINE = { 0.26, 0.76, 0.45 }, { 0.5, 0.52, 0.56 }   -- whisper status dot

local function ChannelTooltip(conv)
  GameTooltip:SetText(conv.label)
  local about = ABOUT[conv.key]
  local text, command = about and about[1], about and about[2]
  if conv.key:find("^ch:") then
    if conv.topic then GameTooltip:AddLine(conv.topic, 0.7, 0.7, 0.7, true) end   -- number and full name
    if conv.key == "ch:trade (local)" then
      local city = not conv.unavailable and GetRealZoneText and GetRealZoneText()
      if not city or city == "" then city = "the city you're in" end
      text = format(text, city)
    elseif conv.key:find("^ch:community:") then
      text = "A community channel. Only members of that community see it."
    elseif not text then
      text = "A chat channel you joined. Everyone in it sees your messages."
    end
    if conv.chIndex and not conv.unavailable then command = "/" .. conv.chIndex end
  elseif conv.isWhisper then
    -- no "/w name" hint: two-part names don't type cleanly there; selecting the row replies
    text = "Private messages with " .. (conv.who or conv.label) .. ". Only the two of you see them. Select it to reply."
  end
  if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
  if conv.isWhisper and ns.Presence then
    local online = ns.Presence(conv)
    if online then
      GameTooltip:AddLine("Online", ONLINE[1], ONLINE[2], ONLINE[3])
    elseif online == false then
      GameTooltip:AddLine("Offline", OFFLINE[1], OFFLINE[2], OFFLINE[3])
    else
      GameTooltip:AddLine("The game only shows who is online among friends, guild and group.", 0.5, 0.5, 0.5, true)
    end
  end

  if command then
    GameTooltip:AddLine("Talk here from anywhere: " .. command, 0.5, 0.8, 1, true)
  elseif conv.custom then
    local def = ns.CustomFeed(conv.key)
    if def then GameTooltip:AddLine("Shows " .. ns.FeedSummary(def) .. ".", 1, 1, 1, true) end
  elseif conv.feed then
    GameTooltip:AddLine("You can type while reading it. Sorting is in Settings > Feeds.", 0.5, 0.8, 1, true)
  end
  if conv.mention > 0 then
    GameTooltip:AddLine(conv.mention .. (conv.mention == 1 and " message" or " messages") .. " for you", 1, 0.4, 0.4)
  elseif conv.unread > 0 then
    GameTooltip:AddLine(conv.unread .. (conv.unread == 1 and " new message" or " new messages"), 1, 0.82, 0.3)
  end
  if conv.unavailable then
    GameTooltip:AddLine("Not available right now. It stays selected and comes back when you join it again.", 1, 0.7, 0.3, true)
  end
  local muted = cfg.muted[conv.key]
  if muted then
    GameTooltip:AddLine(conv.isWhisper and "Muted: no glow, count or pop-up."
      or "Muted: no glow or count, except for your name.", 0.6, 0.6, 0.6, true)
  end
  if not conv.custom then
    GameTooltip:AddLine(MultiKey()[1] .. "-click: add to / remove from the combined view", 0.5, 0.5, 0.5)
  end
  local mute = muted and "unmute" or "mute"
  if conv.custom then
    GameTooltip:AddLine("Right-click: edit this feed", 0.5, 0.5, 0.5)
  elseif conv.key:find("^w:") then
    GameTooltip:AddLine("Right-click: invite, " .. mute .. ", close and more", 0.5, 0.5, 0.5)
  elseif ns.GROUP_CHATS[conv.key] then
    GameTooltip:AddLine("Right-click: " .. mute .. " or close", 0.5, 0.5, 0.5)
  elseif ns.CanLeave(conv.key) then
    GameTooltip:AddLine("Right-click: " .. mute .. ", leave and more", 0.5, 0.5, 0.5)
  else
    GameTooltip:AddLine("Right-click: " .. mute, 0.5, 0.5, 0.5)
  end
end
local function GetRow(i)
  local row = W.rows[i]
  if row then return row end
  -- each row sits in a slot that shrinks (and clips it) while its category folds
  local slot = CreateFrame("Frame", nil, W.rail)
  row = CreateFrame("Button", nil, slot)
  row:SetHeight(ROW_H)
  row:SetPoint("BOTTOMLEFT")
  row:SetPoint("BOTTOMRIGHT")
  row.slot = slot
  row.bg = row:CreateTexture(nil, "BACKGROUND")
  row.bg:SetAllPoints()
  row.pill = Rounded(row, "BACKGROUND", 0, nil, "row")          -- the rounded look's selection
  -- soft glow behind rows with messages waiting; it pulses for mentions and whispers
  row.glow = row:CreateTexture(nil, "BACKGROUND", nil, 1)
  row.glow:SetTexture("Interface\\AddOns\\Blizzcord\\media\\glow.tga")
  row.glow:SetBlendMode("ADD")
  row.glow:SetAllPoints()
  row.glow:Hide()
  row.pulse = row.glow:CreateAnimationGroup()
  row.pulse:SetLooping("BOUNCE")
  local fade = row.pulse:CreateAnimation("Alpha")
  fade:SetFromAlpha(0.2)
  fade:SetToAlpha(0.7)
  fade:SetDuration(0.9)
  fade:SetSmoothing("IN_OUT")
  row.bar = row:CreateTexture(nil, "ARTWORK")
  row.bar:SetPoint("TOPLEFT")
  row.bar:SetPoint("BOTTOMLEFT")
  row.bar:SetWidth(2)
  -- round indicator button: show channels together (modifier-clicking a row does the same)
  row.cb = CreateFrame("Button", nil, row)
  row.cb:SetSize(16, ROW_H)
  row.cb:SetPoint("LEFT", 4, 0)
  -- round indicator: a ring that fills with the channel color when the channel is selected
  row.cbBox = row.cb:CreateTexture(nil, "ARTWORK")
  row.cbBox:SetTexture("Interface\\AddOns\\Blizzcord\\media\\ring.tga")
  row.cbBox:SetSize(11, 11)
  row.cbBox:SetPoint("CENTER")
  row.cbIn = row.cb:CreateTexture(nil, "OVERLAY")
  row.cbIn:SetTexture("Interface\\AddOns\\Blizzcord\\media\\dot.tga")
  row.cbIn:SetSize(11, 11)
  row.cbIn:SetPoint("CENTER")
  row.cb:SetScript("OnClick", function(self)
    local r = self:GetParent()
    if r.conv then ns.ToggleSelected(r.conv.key) end
  end)
  row.cb:SetScript("OnEnter", function(self)
    if not cfg.channelTips then return end
    TipAt(self)
    GameTooltip:SetText("Show together")
    GameTooltip:AddLine("Click the circles to read several channels in one view.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  row.cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  row.label = RailFS(row, listSize, "dim")
  row.label:SetPoint("LEFT", 22, 0)
  row.label:SetPoint("RIGHT", -26, 0)
  row.label:SetWordWrap(false)
  row.tag = RailFS(row, listSize, "dim")
  row.tag:SetPoint("CENTER", 0, 0)
  row.tag:SetJustifyH("CENTER")
  row.badgeBg = Badge(row)
  row.badgeBg:Size(listSize)
  row.badge = RailFS(row, listSize - 2, "text", "OUTLINE")
  row.badge:SetPoint("CENTER", row.badgeBg.anchor, "CENTER", 0, 0)
  row.badge:SetJustifyH("CENTER")
  row.dot = row:CreateTexture(nil, "ARTWORK")
  row.dot:SetTexture("Interface\\AddOns\\Blizzcord\\media\\dot.tga")
  row.dot:SetSize(7, 7)
  row.presence = row:CreateTexture(nil, "OVERLAY")
  row.presence:SetTexture("Interface\\AddOns\\Blizzcord\\media\\dot.tga")
  row.presence:SetSize(8, 8)
  row.presence:Hide()
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  -- a small x on the right while the mouse is over a chat that can close
  row.x = MiniButton(row, "x", 16, 16, function(self)
    local r = self:GetParent()
    if r.conv then ns.CloseConv(r.conv.key) end
  end, "Close chat")
  row.x:SetPoint("RIGHT", -3, 0)
  row.x:SetFrameLevel(row:GetFrameLevel() + 3)
  row.x:Hide()
  row.x:HookScript("OnLeave", function(self) ns.RowCloseButton(self:GetParent()) end)
  row:SetScript("OnClick", function(self, button)
    if not self.conv then return end
    if button == "MiddleButton" then
      -- only registered while the setting is on, and only over this list
      if cfg.middleClose and ns.CanClose(self.conv.key) then ns.CloseConv(self.conv.key) end
      return
    end
    if button == "RightButton" then
      local c = self.conv
      if c.custom then return ns.EditFeed(ns.CustomFeed(c.key).id) end
      local person ={ conv = c.key, label = c.label, who = c.who, battleNet = c.battleNet, battleTag = c.battleTag }
      -- without a menu system, right-click closes what can close and mutes the rest
      if not (ns.OpenNameMenu and ns.OpenNameMenu(W.rail, person)) then
        if ns.CanClose(c.key) then ns.CloseConv(c.key) else ns.SetMuted(c.key, not cfg.muted[c.key]) end
      end
    elseif MultiKey()[2]() then
      ns.ToggleSelected(self.conv.key)
    elseif W.active == self.conv.key and (ns.SelectedCount() == 1 or self.conv.custom) then
      ns.ResetSend()          -- clicking the selected channel again: send here again
    else
      ns.SetActive(self.conv.key)
    end
  end)
  row:SetScript("OnEnter", function(self)
    if not self.conv then return end
    ns.RowCloseButton(self)
    if not self.bg:IsShown() then
      self.bg:SetColorTexture(unpack(ns.Theme().hover))
      self.bg:Show()
      self.hovered = true
    end
    -- the narrow list shows only a letter, so its tooltips stay on whatever the setting says
    if not (cfg.channelTips or not W.railWide) then return end
    TipAt(self)
    ChannelTooltip(self.conv)
    local c = self.conv
    if not W.railWide and c then
      if (c.mention or 0) > 0 then
        GameTooltip:AddLine(c.mention .. " mention" .. (c.mention == 1 and "" or "s"), H(ns.Theme().red))
      end
      if (c.unread or 0) > 0 then
        GameTooltip:AddLine(c.unread .. " unread", H(ns.Theme().accent))
      end
    end
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function(self)
    GameTooltip:Hide()
    ns.RowCloseButton(self)
    if self.hovered then
      self.hovered = nil
      if self.conv and not ns.Picked(self.conv.key) then self.bg:Hide() end
    end
  end)
  W.rows[i] = row
  ns.ApplyMiddleClose()
  return row
end

-- Middle-click closes a chat in the list, only while the setting is on. The row only listens
-- for the middle button then, and only over the list itself, so a keybind on it is untouched
-- anywhere else.
function ns.ApplyMiddleClose()
  for _, row in pairs(W.rows) do
    if cfg.middleClose then
      row:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    else
      row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
  end
end

-- The x on a row: shown while the mouse is over a chat that can close (the wide list only).
-- Its count badge steps aside while it is there.
function ns.RowCloseButton(row)
  local x = row.x
  if not x then return end
  local on = W.railWide and row.conv ~= nil and ns.CanClose(row.conv.key)
    and (row:IsMouseOver() or x:IsMouseOver()) and true or false
  if on == (x:IsShown() and true or false) then return end
  if on then
    x:Show()
    row.badge:Hide()
    row.badgeBg:Hide()
  else
    x:Hide()
    ns.MarkRailDirty()                -- repaint: the badge comes back
  end
end

-- A category heading: click it to fold its channels away or bring them back.
local function GetHeader(i)
  local b = W.groupLabels[i]
  if b then return b end
  b = CreateFrame("Button", nil, W.rail)
  b:SetHeight(GROUP_H)
  b.arrow = b:CreateTexture(nil, "ARTWORK")
  b.arrow:SetTexture("Interface\\AddOns\\Blizzcord\\media\\chevron.tga")
  b.arrow:SetSize(8, 8)
  b.label = RailFS(b, listSize - 3, "faint", "")
  b.label:SetPoint("TOPLEFT", 22, -3)
  b.badgeBg = Badge(b)
  b.badgeBg:Size(listSize)
  b.badge = RailFS(b, listSize - 2, "text", "OUTLINE")
  b.badge:SetPoint("CENTER", b.badgeBg.anchor, "CENTER", 0, 0)
  b.badge:SetJustifyH("CENTER")
  b.dot = b:CreateTexture(nil, "ARTWORK")
  b.dot:SetTexture("Interface\\AddOns\\Blizzcord\\media\\dot.tga")
  b.dot:SetSize(7, 7)
  b.dot:SetPoint("TOPRIGHT", -3, -2)
  b:SetScript("OnClick", function(self)
    if self.group then ns.SetCategoryCollapsed(self.group, not cfg.collapsed[self.group]) end
  end)
  b:SetScript("OnEnter", function(self)
    if not self.group then return end
    local r, g, bl = H(ns.Theme().text)
    self.label:SetTextColor(r, g, bl)
    self.arrow:SetVertexColor(r, g, bl)
    if not (cfg.channelTips or not W.railWide) then return end
    TipAt(self)
    GameTooltip:SetText(self.group)
    GameTooltip:AddLine(cfg.collapsed[self.group] and "Click to expand" or "Click to collapse", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(self)
    GameTooltip:Hide()
    local r, g, bl = H(ns.Theme().faint)
    self.label:SetTextColor(r, g, bl)
    self.arrow:SetVertexColor(r, g, bl)
  end)
  W.groupLabels[i] = b
  return b
end

-- `it` = { header = category, shut = collapsed, mention, unread = waiting in the folded rows }
local function FillHeader(b, it)
  local th = ns.Theme()
  b.group = it.header
  local r, g, bl = H(th.faint)
  b.arrow:SetVertexColor(r, g, bl)
  b.arrow:SetRotation(it.shut and -math.pi / 2 or math.pi)      -- right when folded, else down
  b.arrow:ClearAllPoints()
  b.badgeBg:Hide()
  b.badge:Hide()
  b.dot:Hide()
  if not W.railWide then          -- narrow list: only folded categories show, as an arrow
    b.label:Hide()
    b.arrow:SetPoint("CENTER", b, "CENTER", 0, 0)
    if it.mention > 0 or it.unread > 0 then
      b.dot:SetVertexColor(H(it.mention > 0 and th.red or th.accent))
      b.dot:Show()
    end
    return
  end
  b.arrow:SetPoint("CENTER", b, "TOPLEFT", 12, -floor(GROUP_H / 2))
  b.label:SetText(it.header:upper())
  b.label:SetTextColor(r, g, bl)
  b.label:Show()
  if it.mention > 0 then
    local rr, rg, rb = H(th.red)
    b.badgeBg:SetColorTexture(rr, rg, rb, 1)
    b.badgeBg:Show()
    b.badge:SetText(it.mention > 99 and "99+" or it.mention)
    b.badgeBg:Fit(b.badge)
    b.badge:SetTextColor(1, 1, 1)
    b.badge:Show()
  elseif it.unread > 0 then
    b.badge:SetText(it.unread > 99 and "99+" or it.unread)
    b.badge:SetTextColor(H(th.text))
    b.badge:Show()
  end
end

-- The list shows whispers by first name (Forever's names are "First Last"); the full
-- name stays in the chat, the title and the tooltip. Battle.net names are left alone.
local function FirstName(conv)
  local name = conv.label
  if not cfg.firstNames or not conv.isWhisper or conv.battleNet or name:find("|", 1, true) then return nil end
  local at = (ns.SEP ~= "" and name:find(ns.SEP, 1, true)) or name:find(" ", 1, true)
  return at and at > 1 and name:sub(1, at - 1) or name
end

-- W.firsts counts them (see RefreshRail): two people sharing one keep their full names.
local function RailName(conv)
  local first = FirstName(conv)
  return (first and W.firsts[first:lower()] == 1) and first or conv.label
end

local function FillRow(row, conv)
  local th = ns.Theme()
  row.conv = conv
  row.hovered = nil
  local active = ns.Picked(conv.key)
  local chex = ns.RGB2Hex(conv.color[1], conv.color[2], conv.color[3])
  local cr, cg, cb = conv.color[1], conv.color[2], conv.color[3]
  local away = conv.unavailable and true or false      -- not joined right now: greyed out, selection kept
  if away then
    cr, cg, cb = H(th.faint)
    chex = ns.RGB2Hex(cr, cg, cb)
  end
  if W.railWide then
    row.cb:Show()
    if active then
      row.cbBox:SetVertexColor(cr, cg, cb)
      row.cbIn:SetVertexColor(cr, cg, cb)
      row.cbIn:Show()
    else
      row.cbBox:SetVertexColor(H(th.faint))
      row.cbIn:Hide()
    end
  else
    row.cb:Hide()
  end
  if active and cfg.shape == "round" then
    -- a rounded highlight across the panel; the filled circle carries the channel's color
    row.bg:Hide()
    row.bar:Hide()
    row.pill:SetColor(unpack(th.activebg))
    PlaceRounded(row.pill, row, 4, 1, max(20, (W.railW or 0) - 6), ROW_H - 2)
  elseif active then
    HideRounded(row.pill)
    row.bg:SetColorTexture(unpack(th.activebg))
    row.bg:Show()
    row.bar:SetColorTexture(cr, cg, cb, 1)     -- selected rows carry their own color
    row.bar:Show()
  else
    HideRounded(row.pill)
    row.bg:Hide()
    row.bar:Hide()
  end
  local labelColor = (active or conv.unread > 0) and th.text or th.dim
  if away then labelColor = th.faint end
  local muted = cfg.muted[conv.key] and not active and conv.mention == 0      -- sits back in the list
  if muted then labelColor = th.faint end
  row:SetAlpha(away and 0.6 or (muted and 0.55) or 1)
  local rr, rg, rb = H(th.red)
  local urgent = conv.mention > 0
  if urgent or conv.unread > 0 then
    if urgent then row.glow:SetVertexColor(rr, rg, rb) else row.glow:SetVertexColor(cr, cg, cb) end
    row.glow:Show()
    if urgent then
      if not row.pulse:IsPlaying() then row.pulse:Play() end
    else
      row.pulse:Stop()
      row.glow:SetAlpha(0.28)
    end
  else
    row.pulse:Stop()
    row.glow:Hide()
  end
  if W.railWide then
    row.label:Show()
    row.tag:Hide()
    if active then
      -- selected: tag and name both in the channel color (the same color as its chat tag)
      row.label:SetText(format("%s  %s", conv.tag, RailName(conv)))
      row.label:SetTextColor(cr, cg, cb)
    else
      row.label:SetText(format("|cff%s%s|r  %s", chex, conv.tag, RailName(conv)))
      row.label:SetTextColor(H(labelColor))
    end
    row.dot:Hide()
    if conv.mention > 0 then
      row.badgeBg:SetColorTexture(rr, rg, rb, 1)
      row.badgeBg:Show()
      row.badge:SetText(conv.mention > 99 and "99+" or conv.mention)
      row.badgeBg:Fit(row.badge)
      row.badge:SetTextColor(1, 1, 1)
      row.badge:Show()
    elseif conv.unread > 0 then
      row.badgeBg:Hide()
      row.badge:SetText(conv.unread > 99 and "99+" or conv.unread)
      row.badge:SetTextColor(H(th.text))
      row.badge:Show()
    else
      row.badgeBg:Hide()
      row.badge:Hide()
    end
  else
    row.label:Hide()
    row.badgeBg:Hide()
    row.badge:Hide()
    row.tag:Show()
    row.tag:SetText(conv.tag)
    row.tag:SetTextColor(H(chex))
    if conv.mention > 0 then
      row.dot:SetVertexColor(rr, rg, rb)
      row.dot:ClearAllPoints()
      row.dot:SetPoint("TOPRIGHT", -3, -3)
      row.dot:Show()
    elseif conv.unread > 0 then
      row.dot:SetVertexColor(H(th.accent))
      row.dot:ClearAllPoints()
      row.dot:SetPoint("TOPRIGHT", -3, -3)
      row.dot:Show()
    else
      row.dot:Hide()
    end
  end

  -- whisper rows: a green or grey dot after the name (bottom corner when the list is closed)
  local online
  if conv.isWhisper and ns.Presence then online = ns.Presence(conv) end
  local reserve = listSize + (online == nil and 14 or 27)      -- room for the count (and the dot)
  row.label:SetPoint("RIGHT", -reserve, 0)
  if online == nil then
    row.presence:Hide()
  else
    local c = online and ONLINE or OFFLINE
    row.presence:SetVertexColor(c[1], c[2], c[3])
    row.presence:ClearAllPoints()
    if W.railWide then
      row.presence:SetPoint("LEFT", row, "LEFT", 26 + min(row.label:GetStringWidth() or 0, W.railW - 23 - reserve), 0)
    else
      row.presence:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -3, 3)
    end
    row.presence:Show()
  end

  -- the x stays only while the mouse is still over this row and it holds a chat that can close
  if row.x and row.x:IsShown() then
    if W.railWide and ns.CanClose(conv.key) and (row:IsMouseOver() or row.x:IsMouseOver()) then
      row.badge:Hide()
      row.badgeBg:Hide()
    else
      row.x:Hide()
    end
  end
end

local function Position(c)
  return cfg.order[c.key] or c.order
end

-- Conversations of one group in the order shown (the user's order first).
local function ByPosition(a, b)
  local pa, pb = Position(a), Position(b)
  if pa ~= pb then return pa < pb end
  return a.key < b.key
end

function ns.GroupList(group, includeHidden)
  local list = {}
  for _, c in pairs(ns.convs) do
    if c.group == group and (includeHidden or not cfg.hidden[c.key]) then list[#list + 1] = c end
  end
  table.sort(list, ByPosition)
  return list
end

-- Move one channel up (-1) or down (+1) within its group.
function ns.MoveConv(key, delta)
  local conv = ns.convs[key]
  if not conv then return end
  local list = ns.GroupList(conv.group, true)
  for i, c in ipairs(list) do
    if c.key == key then
      local j = i + delta
      if j < 1 or j > #list then return end
      list[i], list[j] = list[j], list[i]
      break
    end
  end
  local order = {}
  for k, v in pairs(cfg.order) do order[k] = v end
  for i, c in ipairs(list) do order[c.key] = i - 1000 end   -- chosen positions sort before new channels
  ns.Set("order", order)
  ns.RefreshRail()
end

-- Muted: it stays in the list but stops asking for attention.
function ns.SetMuted(key, on)
  ns.SetEntry("muted", key, on or nil)
  local conv = ns.convs[key]
  if conv and on then conv.unread, conv.mention = 0, 0 end
  ns.RefreshRail()
end

-- Hide a channel from the list (its messages are still collected and saved).
function ns.SetHidden(key, hide)
  if hide then
    local left = 0
    for _, g in ipairs(ns.GROUP_ORDER) do left = left + #ns.GroupList(g) end
    if left <= 1 then return end                 -- never hide the last one
  end
  ns.SetEntry("hidden", key, hide or nil)
  local conv = ns.convs[key]
  if conv then ns.MarkSeen(conv) end
  -- (a chat the open feed holds stays on screen with it, listed or not)
  local feed = ns.OpenFeed()
  if hide and W.selected[key] and not (feed and feed.key ~= key) then
    if ns.SelectedCount() > 1 and not feed then
      ns.ToggleSelected(key)
    else
      for _, g in ipairs(ns.GROUP_ORDER) do
        local first = ns.GroupList(g)[1]
        if first then ns.SetActive(first.key); break end
      end
    end
  end
  ns.RefreshRail()
end

local LayoutSMF      -- defined below; the pane's width moves the message frame

local function RailRoom()          -- the widest the list may be just now
  return max(RAIL_MIN, floor((W.win:GetWidth() or cfg.width) + 0.5) - CHAT_MIN)
end

-- Give the open list just the width its longest name needs (or the width you dragged
-- it to, until the next /reload), never crowding out the chat. The count's space is
-- always kept, so the width doesn't change when unread numbers come and go.
local function FitRail(convs)      -- every listed channel, folded away or not
  if not W.railWide then return end
  if not W.measure then
    W.measure = RailFS(W.rail, listSize, "dim")
    W.measure:Hide()
  end
  local m, widest = W.measure, 0
  for _, c in ipairs(convs) do
    m:SetText(format("%s  %s", c.tag, RailName(c)))
    local w = (m.GetUnboundedStringWidth and m:GetUnboundedStringWidth()) or m:GetStringWidth()
    if c.isWhisper then w = w + 13 end          -- room for the online dot
    widest = max(widest, w)
  end
  -- 22 left, the count (26 at the standard size), 3 spare
  local want = W.railUser or max(RAIL_FIT, floor(widest + 0.5) + 39 + listSize)
  local width = min(want, RailRoom())
  W.railFitW = width                       -- where the list ends up when it is open
  if W.railAnim then return end            -- (it is moving: AnimateRail sets the width)
  if width ~= W.railW then
    W.railW = width
    W.rail:SetWidth(width)
    LayoutSMF()
  end
end

-- How far open a category's folding rows are just now: 0 (folded) to 1.
local function OpenAmount(group, shut)
  local fold = W.fold
  if not (fold and fold.group == group) then return shut and 0 or 1 end
  local p = min(1, fold.t / SLIDE_TIME)
  p = p * p * (3 - 2 * p)                   -- ease in and out, like minimizing
  return shut and 1 - p or p
end

-- The list is rebuilt often (every message, and every frame while a category folds), so the
-- tables it works with are kept and reused rather than made again each time.
local railItems, itemPool = {}, {}

-- Take up the theme's list text size: fonts and heights of whatever has been made so far
-- (rows made later are born with it).
local function ApplyListSize()
  local size = max(10, min(18, tonumber(ns.Theme().listSize) or LIST_SIZE))
  if size == listSize then return end
  listSize, ROW_H, GROUP_H = size, size + 8, size + 4
  local function font(fs, to, flags) fs:SetFont(DEFAULT_FONT, to, flags or "") end
  for _, row in pairs(W.rows) do
    row:SetHeight(ROW_H)
    row.cb:SetHeight(ROW_H)
    font(row.label, size)
    font(row.tag, size)
    font(row.badge, size - 2, "OUTLINE")
    row.badgeBg:Size(size)
  end
  for _, b in pairs(W.groupLabels) do
    b:SetHeight(GROUP_H)
    font(b.label, size - 3)
    font(b.badge, size - 2, "OUTLINE")
    b.badgeBg:Size(size)
  end
  if W.measure then font(W.measure, size) end
end

function ns.RefreshRail()
  if not W.rail then return end
  ApplyListSize()
  local firsts = W.firsts
  if firsts then wipe(firsts) else firsts = {}; W.firsts = firsts end
  for _, c in pairs(ns.convs) do
    local first = not cfg.hidden[c.key] and FirstName(c)
    if first then
      first = first:lower()
      firsts[first] = (firsts[first] or 0) + 1
    end
  end
  local items, listed, total, used = railItems, {}, 4, 0
  for i = #items, 1, -1 do items[i] = nil end
  for i = 1, #itemPool do                    -- let go of last time's rows (a closed whisper must not be held)
    local it = itemPool[i]
    it.conv, it.header, it.shut, it.mention, it.unread = nil, nil, nil, nil, nil
  end
  local function Item()
    used = used + 1
    local it = itemPool[used]
    if not it then
      it = {}
      itemPool[used] = it
    end
    return it
  end
  local function add(item, height, size)
    item.size, item.h = size, height * size
    items[#items + 1] = item
    total = total + item.h
  end
  for _, g in ipairs(ns.GROUP_ORDER) do
    local list = ns.GroupList(g)
    if #list > 0 then
      local shut = cfg.collapsed[g] == true
      local open = OpenAmount(g, shut)
      local header
      if W.railWide or open < 1 then
        header = Item()
        header.header, header.shut, header.mention, header.unread = g, shut, 0, 0
        add(header, GROUP_H, W.railWide and 1 or 1 - open)     -- narrow list: the arrow comes and goes
      end
      for _, c in ipairs(list) do
        listed[#listed + 1] = c
        -- what you are reading stays in view even when its category is folded
        local stays = ns.Picked(c.key)
        if stays or open > 0 then
          local it = Item()
          it.conv = c
          add(it, ROW_H, stays and 1 or open)
        end
        if shut and not stays then
          header.mention, header.unread = header.mention + c.mention, header.unread + c.unread
        end
      end
    end
  end
  FitRail(listed)
  local avail = (W.win:GetHeight() or 200) - HEAD_H - 4     -- the input line sits under the chat, not the list
  W.railOffset = max(0, min(W.railOffset, max(0, #items - 1)))
  if total <= avail and not W.fold then W.railOffset = 0 end   -- it all fits: nothing to scroll past
  local y, rowUsed, groupUsed = 4, 0, 0
  for idx = W.railOffset + 1, #items do
    local it = items[idx]
    if y + it.h > avail then break end
    if it.h >= 0.5 then
      if it.header then
        groupUsed = groupUsed + 1
        local b = GetHeader(groupUsed)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", W.rail, "TOPLEFT", 0, -y)
        b:SetPoint("TOPRIGHT", W.rail, "TOPRIGHT", -1, -y)
        b:SetAlpha(it.size)
        FillHeader(b, it)
        b:Show()
      else
        rowUsed = rowUsed + 1
        local row = GetRow(rowUsed)
        local slot = row.slot
        slot:ClearAllPoints()
        slot:SetPoint("TOPLEFT", W.rail, "TOPLEFT", 0, -y)
        slot:SetPoint("TOPRIGHT", W.rail, "TOPRIGHT", -1, -y)
        slot:SetHeight(it.h)
        slot:SetClipsChildren(it.size < 1)
        slot:SetAlpha(it.size)
        FillRow(row, it.conv)
        row:Show()
      end
      y = y + it.h
    end
  end
  for i = rowUsed + 1, #W.rows do
    W.rows[i].conv = nil
    W.rows[i]:Hide()
  end
  for i = groupUsed + 1, #W.groupLabels do
    W.groupLabels[i].group = nil
    W.groupLabels[i]:Hide()
  end
end

function ns.SetCategoryCollapsed(group, shut)
  local fold = W.fold
  -- clicked again part way through: turn round from where it is
  local t = (fold and fold.group == group) and max(0, SLIDE_TIME - fold.t) or 0
  ns.SetEntry("collapsed", group, shut or nil)
  W.fold = (W.win:IsVisible() and not W.minimized) and { group = group, t = t } or nil
  GameTooltip:Hide()
  ns.RefreshRail()
end

local function AnimateFold(dt)
  local fold = W.fold
  if not fold then return end
  fold.t = fold.t + dt
  if fold.t >= SLIDE_TIME then W.fold = nil end
  ns.RefreshRail()
end

function ns.MarkRailDirty()
  W.railDirty = true
end

ns.OnConvListChanged = function()
  W.railDirty = true
  W.listChanged = true
  if ns.TopDrawerDirty then ns.TopDrawerDirty() end
  if ns.SecondDirty then ns.SecondDirty() end
  -- a selected channel came back (or dropped out): re-evaluate where the input line sends
  local sig = ""
  for k in pairs(W.selected or {}) do
    local c = ns.convs[k]
    if c and c.unavailable then sig = sig .. k .. ";" end
  end
  if sig ~= W.lostSig then
    W.lostSig = sig
    W.sendDirty = true
  end
end

-- ---------------------------------------------------------------------------
-- Layout: rail width, message frame, minimize, members
-- ---------------------------------------------------------------------------
function LayoutSMF()
  local smf, win = W.smf, W.win
  local side, top = 8, 4
  if cfg.shape == "round" then side, top = 14, 10 end        -- room inside the rounded panel

  -- the title bar and the input line trade places when the input line is on top
  local above, below = HEAD_H, COMP_H
  if cfg.inputTop then above, below = COMP_H, HEAD_H end
  local box = W.chatBox
  box:ClearAllPoints()
  box:SetPoint("TOPLEFT", win, "TOPLEFT", W.railW + side, -(above + top))
  box:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -side, below + top)
end

-- How far down from the window's top the chat area starts (what the title bar, or with the
-- input line on top that, takes), for things that hang off the window's side.
function ns.TopBar() return cfg.inputTop and COMP_H or HEAD_H end

local function CursorX()
  local x = GetCursorPosition()
  return x / W.win:GetEffectiveScale()
end

-- Following the mouse while the line between the list and the chat is held.
local function DragRail()
  local drag = W.railDrag
  if not W.railOpen or (IsMouseButtonDown and not IsMouseButtonDown("LeftButton")) then
    W.railDrag = nil
    return
  end
  local x = CursorX()
  if not drag.moved and math.abs(x - drag.x) < 2 then return end     -- a click isn't a drag
  drag.moved = true
  W.railUser = floor(max(RAIL_MIN, min(RailRoom(), drag.w + x - drag.x)) + 0.5)
  if W.railUser ~= W.railW then ns.RefreshRail() end
end

-- ---------------------------------------------------------------------------
-- Side drawer: the members or the history search rolls out from the side of the
-- window; the chat keeps its size. It goes to the right, or to the left when there
-- is no room on the right. One at a time: the other rolls in first.
-- ---------------------------------------------------------------------------
-- The window can be scaled (Settings > Window); its measures are in its own units.
local function Ratio()
  local ui = UIParent:GetEffectiveScale() or 1
  return (W.win:GetEffectiveScale() or ui) / ui
end

local function DrawerSide()
  if cfg.panelSide == "left" then return "LEFT" end
  if cfg.panelSide == "right" then return "RIGHT" end
  -- automatic: towards the middle of the screen. A window in the left half opens its
  -- panels to the right, one in the right half to the left. (With no room that way, the other.)
  local left, right, screen = W.win:GetLeft(), W.win:GetRight(), UIParent:GetRight()
  local cx = W.win:GetCenter()
  if not (left and right and screen and cx) then return "RIGHT" end
  local ratio, need = Ratio(), MEMBERS_W + TAB_W
  local side = (cx * ratio > screen / 2) and "LEFT" or "RIGHT"
  if side == "RIGHT" and (right + need) * ratio > screen and left * ratio >= need then return "LEFT" end
  if side == "LEFT" and left * ratio < need and (right + need) * ratio <= screen then return "RIGHT" end
  return side
end

local function DrawerWidth(which)
  -- the settings are not scaled with the window: their width in the window's own measure
  if which == "settings" then return ns.SettingsWidth() / Ratio() end
  if which ~= "search" then return MEMBERS_W end
  local left, right, screen = W.win:GetLeft(), W.win:GetRight(), UIParent:GetRight()
  local room = SEARCH_W
  if left and right and screen then
    room = (DrawerSide() == "RIGHT" and screen / Ratio() - right or left) - TAB_W
  end
  return floor(max(SEARCH_MIN, min(SEARCH_W, room)))
end

local function PlaceDrawer()
  local win, mem, find, tab, findTab = W.win, W.members, W.searchPane, W.sideTab, W.findTab
  local cur = W.drawerCur or 0
  local side = DrawerSide()
  local out = side == "RIGHT"
  local edge, corner = out and "TOPRIGHT" or "TOPLEFT", out and "TOPLEFT" or "TOPRIGHT"
  local foot = out and "BOTTOMLEFT" or "BOTTOMRIGHT"
  for _, pane in ipairs({ mem, find }) do
    pane:ClearAllPoints()
    pane:SetPoint(corner, win, edge, 0, 0)
    pane:SetPoint(foot, win, out and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, 0)
    pane:SetWidth(max(1, cur))
    -- shrinks with the window
    pane:SetShown(cur > 0 and W.drawerWhich == (pane == find and "search" or "members") and (not W.minimized or W.slide ~= nil))
  end
  W.searchBody:SetWidth(DrawerWidth("search"))
  -- the settings stay out while the window is minimized
  if ns.PlaceSettingsPane then ns.PlaceSettingsPane(W.drawerWhich == "settings" and cur or 0, side) end

  local x = out and cur or -cur
  findTab:ClearAllPoints()
  local bar = ns.TopBar()
  findTab:SetPoint(corner, win, edge, x, -(bar + 6))
  tab:ClearAllPoints()
  tab:SetPoint(corner, win, edge, x, -(bar + 6 + FIND_H + 4))
  -- the arrow points the way the drawer will go: left (towards the window) when it is out
  tab.arrow:SetRotation((W.membersShown == out) and math.pi / 2 or -math.pi / 2)
  local th = ns.Theme()
  tab.arrow:SetVertexColor(H(W.membersShown and th.text or th.dim))
  -- while the search is out its button is an arrow towards the window (to push it back in)
  local mode = W.searchShown and (out and "in-left" or "in-right") or "glass"
  if W.findMode ~= mode then
    W.findMode = mode
    if mode == "glass" then
      W.findTex:SetTexture("Interface\\AddOns\\Blizzcord\\media\\search.tga")
      W.findTex:SetRotation(0)
    else
      W.findTex:SetTexture("Interface\\AddOns\\Blizzcord\\media\\chevron.tga")
      W.findTex:SetRotation(out and math.pi / 2 or -math.pi / 2)
    end
  end
  W.findTex:SetVertexColor(H(W.searchShown and th.text or th.dim))
  tab:SetShown(not W.minimized and not W.slide)
  findTab:SetShown(not W.minimized and not W.slide)
  -- the gear, under the other two. Minimized, it is put away (a tab sticking out of a small
  -- window looks bulky), unless the settings are still out: then its arrow is how you close them.
  local gear = W.gearTab
  local small = W.minimized and not W.slide
  gear:ClearAllPoints()
  gear:SetPoint(corner, win, edge, (small and W.drawerWhich ~= "settings") and 0 or x,
    small and -(HEAD_H + COMP_H - FIND_H) / 2 or -(bar + 6 + FIND_H + 4 + 44 + 4))
  gear:SetShown(not W.slide and not (small and not W.settingsShown))
  -- open, its picture is the same arrow as the search tab's: back towards the window
  local face = W.settingsShown and (out and "in-left" or "in-right") or "gear"
  if W.gearMode ~= face then
    W.gearMode = face
    if face == "gear" then
      W.gearTex:SetTexture("Interface\\AddOns\\Blizzcord\\media\\gear.tga")
      W.gearTex:SetRotation(0)
    else
      W.gearTex:SetTexture("Interface\\AddOns\\Blizzcord\\media\\chevron.tga")
      W.gearTex:SetRotation(out and math.pi / 2 or -math.pi / 2)
    end
  end
  W.gearTex:SetVertexColor(H(W.settingsShown and th.text or th.dim))
  ShapeTab(tab, out and "right" or "left")
  ShapeTab(findTab, out and "right" or "left")
  ShapeTab(gear, out and "right" or "left")
  -- on the search or settings drawer's edge the tabs have to be as far forward as it is
  local strata = (W.drawerWhich == "search" or W.drawerWhich == "settings") and "HIGH" or "MEDIUM"
  tab:SetFrameStrata(strata)
  findTab:SetFrameStrata(strata)
  gear:SetFrameStrata(strata)
end
ns.PlaceDrawer = PlaceDrawer

local function AnimateDrawer(dt)
  local want = (W.searchShown and "search") or (W.settingsShown and "settings")
    or (W.membersShown and "members") or nil
  local cur = W.drawerCur or 0
  -- the window is being scaled: the settings keep their size, so keep up at once
  if W.scaleTo and cur > 0 and want == "settings" and W.drawerWhich == "settings" then
    W.drawerCur = DrawerWidth("settings")
    return PlaceDrawer()
  end
  if cur == 0 and W.drawerWhich ~= want then W.drawerWhich = want end
  local target = (want and W.drawerWhich == want) and DrawerWidth(want) or 0
  if cur == target then
    if W.searchFocus and W.drawerWhich == "search" and W.searchPane:IsShown() then
      W.searchFocus = nil
      ns.SearchFocus()
    end
    return
  end
  local step = dt * DrawerWidth(W.drawerWhich) * 6
  if cur < target then cur = min(target, cur + step) else cur = max(target, cur - step) end
  W.drawerCur = cur
  PlaceDrawer()
end

-- Settings > Window: which side the search and recent speakers panels use.
function ns.ApplyPanelSide()
  if not W.win then return end
  W.findMode, W.gearMode = nil, nil
  PlaceDrawer()
end

-- Room taken beside the window on the given side (used to place the settings panel).
function ns.SideInset(side)
  if DrawerSide() ~= side then return 0 end
  if W.minimized then return W.settingsShown and TAB_W + DrawerWidth("settings") or 0 end
  local which = (W.searchShown and "search") or (W.settingsShown and "settings") or (W.membersShown and "members")
  return TAB_W + (which and DrawerWidth(which) or 0)
end
local function SetRailWidth(w)
  if w == W.railW then return end
  W.railW = w
  W.rail:SetWidth(w)
  LayoutSMF()
end

local function RailTarget()
  return W.railOpen and (W.railFitW or RAIL_OPEN) or RAIL_CLOSED
end

local function RailDone()
  W.railAnim = nil
  W.rail:SetClipsChildren(false)
  W.railWide = W.railOpen
  SetRailWidth(RailTarget())
  W.split:SetShown(W.railOpen and not cfg.locked)
  ns.RefreshRail()
end

-- The list folds away and back like everything else: the same time and easing as
-- minimizing and folding a category. Its names stay while it narrows, clipped by its edge.
local function AnimateRail(dt)
  local a = W.railAnim
  if not a then return end
  a.t = a.t + dt
  local p = min(1, a.t / SLIDE_TIME)
  if p >= 1 then return RailDone() end
  p = p * p * (3 - 2 * p)
  SetRailWidth(floor(a.from + (RailTarget() - a.from) * p + 0.5))
  ns.RefreshRail()
end

local function ApplyRail()
  if W.railTab then W.railTab.arrow:SetRotation(W.railOpen and math.pi / 2 or -math.pi / 2) end
  local fresh = not W.railReady
  W.railReady = true
  if fresh or not (W.win:IsVisible() and not W.minimized) then
    W.railAnim = nil
    W.rail:SetClipsChildren(false)
    W.railWide = W.railOpen
    SetRailWidth(RailTarget())
    W.split:SetShown(W.railOpen and not cfg.locked)
    ns.RefreshRail()
    return
  end
  -- turn round from where it is if it is clicked again part way
  local from = W.railW
  W.railAnim = { from = from, t = 0 }
  W.railWide = true
  W.rail:SetClipsChildren(true)
  W.split:Hide()
  ns.RefreshRail()
end
-- user = true: the user pressed the toggle (saved). Otherwise it is the idle logic.
function ns.SetRailOpen(open, user)
  if user then
    W.railAuto = false
    ns.Set("rail", open)
  end
  W.railOpen = open
  if W.win then ApplyRail() end
end

function ns.ToggleRail()
  ns.SetRailOpen(not W.railOpen, true)
end

local function CloseSearch()
  W.searchShown, W.searchFocus = false, nil
  ns.SearchBlur()
end

-- The settings drawer is on its way out of use (the others are about to take its place).
local function LeaveSettings()
  if not W.settingsShown then return end
  W.settingsShown = false
  ns.SettingsLeft()
end

function ns.SetSettingsShown(on)
  if on then
    if W.searchShown then CloseSearch() end
    W.settingsShown, W.membersShown = true, false       -- one drawer at a time
  else
    LeaveSettings()
  end
  PlaceDrawer()
end

-- Closed at once (Esc): nothing left to roll in.
function ns.SettingsGone()
  if not W.settingsShown then return end
  LeaveSettings()
  if W.drawerWhich == "settings" then W.drawerCur, W.drawerWhich = 0, nil end
  PlaceDrawer()
end

function ns.SetMembersShown(on, user)
  W.membersShown = on and true or false
  if W.membersShown and W.searchShown then CloseSearch() end
  if W.membersShown then LeaveSettings() end
  if user then ns.Set("members", W.membersShown) end
  PlaceDrawer()
  if W.membersShown then ns.RefreshMembers() end
end

-- Opening search rolls the members in first (your saved choice for them is kept).
function ns.SetSearchShown(on)
  if on then
    LeaveSettings()
    W.searchShown, W.membersShown = true, false
    ns.SearchRefresh()
  else
    CloseSearch()
  end
  PlaceDrawer()
end

-- The magnifier tab and /blizzcord search. With words, look them up.
function ns.ToggleSearch(words)
  words = words and words:match("^%s*(.-)%s*$") or ""
  if W.searchShown and words == "" and not W.minimized then return ns.SetSearchShown(false) end
  if W.minimized then ns.SetMinimized(false, true) end
  ns.SetSearchShown(true)
  if words ~= "" then
    ns.SearchFor(words)
  else
    W.searchFocus = true                -- once the drawer is out
  end
  ns.Wake()
end

function ns.ApplyLock()
  if W.btnMin and cfg.inputTop then ns.PlaceBars() end
  if W.grip then W.grip:SetShown(not cfg.locked and not W.minimized and not W.slide) end
  if W.split then W.split:SetShown(not cfg.locked and W.railOpen) end
  if W.lockTex then
    W.lockTex:SetTexture("Interface\\AddOns\\Blizzcord\\media\\" .. (cfg.locked and "lock.tga" or "unlock.tga"))
  end
  if ns.PlaceTopDrawer then ns.PlaceTopDrawer() end
  if ns.SecondPlace then ns.SecondPlace() end
end

-- ---------------------------------------------------------------------------
-- Minimizing. The window is held by its bottom edge: the input line stays where it is
-- and the title bar slides down to rest on top of it, the top drawer riding along.
-- ---------------------------------------------------------------------------

local function RestHeight()
  return W.minimized and HEAD_H + COMP_H or cfg.height
end

-- The input line sits under the chat, beside the channel list's foot, not under it.
-- Minimized there is no list, so it takes the whole width.
-- With the input line on top (Settings > Window) everything here is turned upside down: the
-- input line takes the top, the title bar the bottom, and the list runs between them.
local function PlaceComp()
  local comp, head, rail = W.comp, W.head, W.rail
  if not (comp and W.csep) then return end
  local up = cfg.inputTop and true or false
  local edge, other = up and "TOP" or "BOTTOM", up and "BOTTOM" or "TOP"
  head:ClearAllPoints()
  head:SetPoint(other .. "LEFT")
  head:SetPoint(other .. "RIGHT")
  rail:ClearAllPoints()
  if up then
    rail:SetPoint("TOPLEFT", W.chrome, "TOPLEFT", 0, 0)
    rail:SetPoint("BOTTOMLEFT", head, "TOPLEFT")
  else
    rail:SetPoint("TOPLEFT", head, "BOTTOMLEFT")
    rail:SetPoint("BOTTOMLEFT", W.chrome, "BOTTOMLEFT", 0, 0)
  end
  comp:ClearAllPoints()
  comp:SetPoint(edge .. "RIGHT")
  if W.minimized and not W.slide then
    comp:SetPoint(edge .. "LEFT")
  else
    comp:SetPoint(edge .. "LEFT", rail, edge .. "RIGHT")
  end
  comp:SetHeight(COMP_H)
  -- the thin lines of the square look sit on the edge that faces the chat
  W.hsep:ClearAllPoints()
  W.hsep:SetPoint(edge .. "LEFT")
  W.hsep:SetPoint(edge .. "RIGHT")
  W.csep:ClearAllPoints()
  W.csep:SetPoint(other .. "LEFT")
  W.csep:SetPoint(other .. "RIGHT")
  -- the resize grip is in the bottom corner: the title bar's buttons stand clear of it while it shows
  local grip = up and not cfg.locked and not (W.minimized and not W.slide)
  W.btnMin:ClearAllPoints()
  W.btnMin:SetPoint("RIGHT", grip and -17 or -3, 0)
end
ns.PlaceBars = PlaceComp

-- Draw the window at height h, part way between the two sizes.
local function SlideTo(h)
  local room = h - HEAD_H - COMP_H          -- what is left for the chat
  W.win:SetHeight(h)
  PlaceComp()
  W.rail:SetShown(room > 0)
  W.smf:SetShown(room > 24)                 -- gone once there isn't room for a line
  W.smf:SetAlpha(max(0, min(1, room / max(1, cfg.height - HEAD_H - COMP_H))))
  W.smf:SetClipsChildren(true)
  ns.RefreshRail()                          -- lists as many channels as fit just now
end

local function EndSlide()
  W.slide = nil
  W.win:SetHeight(RestHeight())
  PlaceComp()
  W.rail:SetShown(not W.minimized)
  W.smf:SetShown(not W.minimized)
  W.smf:SetAlpha(1)
  W.smf:SetClipsChildren(false)
  ns.ApplyLock()
  PlaceDrawer()
  if not W.minimized then
    ns.RefreshRail()
    if W.membersShown then ns.RefreshMembers() end
  end
end

local function AnimateSlide(dt)
  local s = W.slide
  if not s then return end
  s.t = s.t + dt
  local p = s.t / SLIDE_TIME
  if p >= 1 then return EndSlide() end
  p = p * p * (3 - 2 * p)                   -- ease in and out
  SlideTo(s.from + (s.to - s.from) * p)
end

-- `user`: your own click, which is remembered. `slide`: animate without remembering
-- (instance mode). Otherwise the window just takes its new size.
function ns.SetMinimized(on, user, slide)
  W.minimized = on
  -- while instance mode has the window, your clicks don't replace your usual choice
  if user and not (W.inst and W.inst.minimized ~= nil) then ns.Set("minimized", on) end
  W.btnMin.fs:SetText(on and "+" or "_")
  W.jump:Hide()
  W.up:Hide()
  W.newBtn:Hide()
  if on then
    W.awayMarked = nil
    if W.newMark then W.newMark = nil; ns.RenderAll() end     -- you've seen that one
  end
  local from, to = W.win:GetHeight(), RestHeight()
  -- logging in or resetting the window just sets the size
  if not ((user or slide) and from ~= to and W.win:IsVisible()) then return EndSlide() end
  W.slide = { from = from, to = to, t = 0 }
  SlideTo(from)
  ns.ApplyLock()
  PlaceDrawer()
  if not on and W.membersShown then ns.RefreshMembers() end
end

function ns.SelectedCount()
  local n = 0
  for _ in pairs(W.selected) do n = n + 1 end
  return n
end

-- The line beside the title says something only when it adds to it: "Guild" and "Guild chat",
-- or a whisper called "Sam" and "Whisper with Sam", say the same thing twice.
local FILLER = { chat = true, messages = true, message = true, notices = true, with = true,
  group = true, whisper = true, whispers = true }

local function Words(text)
  local list = {}
  for w in text:lower():gmatch("[%w]+") do list[#list + 1] = (w:gsub("s$", "")) end
  return list
end

local function SubTitle(topic, label)
  if not topic or topic == "" then return "" end
  if topic:find("^Battle%.net chat with ") then return "Battle.net" end
  local known = {}
  for _, w in ipairs(Words(label)) do known[w] = true end
  for w in pairs(FILLER) do known[(w:gsub("s$", ""))] = true end
  for _, w in ipairs(Words(topic)) do
    if not known[w] then return topic end            -- something new in it: keep it all
  end
  return ""
end
ns.SubTitle = SubTitle

function ns.UpdateHeader()
  local conv = ns.convs[W.active]
  if not conv then
    W.title:SetText("")
    W.topic:SetText("")
    return
  end
  local count = ns.SelectedCount()
  if conv.custom then
    W.title:SetText(conv.label)
    local def = ns.CustomFeed(conv.key)
    W.topic:SetText(def and ns.FeedSummary(def) or "")
    return
  end
  if count > 1 then
    local names = {}
    for key in pairs(W.selected) do
      local c = ns.convs[key]
      if c then names[#names + 1] = c end
    end
    table.sort(names, function(a, b)
      if a.group ~= b.group then return a.group < b.group end
      if a.order ~= b.order then return a.order < b.order end
      return a.key < b.key
    end)
    local labels = {}
    for i = 1, min(3, #names) do labels[i] = names[i].label end
    local title = table.concat(labels, " + ")
    if #names > 3 then title = title .. " +" .. (#names - 3) end
    W.title:SetText(title)
    W.topic:SetText(count .. " channels together. Click a channel on its own to go back to one.")
    return
  end
  W.title:SetText(conv.label)
  W.topic:SetText(SubTitle(conv.topic, conv.label))
end

-- ---------------------------------------------------------------------------
-- Active conversation
-- ---------------------------------------------------------------------------
-- Show exactly one conversation. auto = chosen by the addon (not the user).
function ns.SetActive(key, auto)
  local conv = ns.convs[key]
  if not conv or not W.win then return end
  if not auto then W.userPicked = true end
  wipe(W.selected)
  W.selected[key] = true
  W.active = key
  W.newMark, W.newSeen = conv.since, nil
  ns.MarkSeen(conv)
  if conv.custom then
    ns.FeedUsed(key)
    ns.FillFeed()
  end
  ns.UpdateHeader()
  ns.RenderAll()
  ns.MarkRailDirty()
  ns.ApplySendTarget()
  if not auto then ns.SaveSelection() end
  if W.membersShown then ns.RefreshMembers() end
end

-- What the user picked is remembered (per character) and restored at login.
function ns.SaveSelection()
  if ns.OpenFeed() then return ns.SelectionSave(W.active, { W.active }) end
  local keys = {}
  for k in pairs(W.selected) do keys[#keys + 1] = k end
  table.sort(keys)
  if #keys > 0 then ns.SelectionSave(W.active, keys) end
end

-- Put the remembered selection back. Channels can join a moment after login, so this
-- waits until every saved conversation exists; final = use whatever exists now.
-- interim = show the saved channels that already exist right now, and keep waiting for the rest.
function ns.RestoreSelection(final, interim)
  local sel = W.pendingSel
  if not sel then return false end
  if W.userPicked or not W.win then W.pendingSel = nil; return false end
  -- A saved channel we are not in right now (Trade outside a city) still comes back, greyed out
  -- and selected; it lights up again when the channel is joined. Old saves used "ch2"-style keys.
  local function Resolve(k)
    k = ns.CanonKey(k)
    if ns.convs[k] then return k end
    local n = k:match("^ch(%d+)$")
    if n then
      for ck, c in pairs(ns.convs) do
        if c.chIndex == tonumber(n) then return ck end
      end
      return nil
    end
    if k:find("^ch:") then
      local meta = ns.Arch().convs[k]
      ns.ChannelPlaceholder(k, meta and meta.label, meta and tonumber(meta.idx))
      return k
    end
    return nil
  end
  for i = #sel.keys, 1, -1 do
    if cfg.hidden[sel.keys[i]] then table.remove(sel.keys, i) end
  end
  local keys, seen, map = {}, {}, {}
  for _, k in ipairs(sel.keys) do
    local rk = Resolve(k)
    map[k] = rk
    if rk and not seen[rk] then seen[rk] = true; keys[#keys + 1] = rk end
  end
  sel.active = map[sel.active] or sel.active
  if #keys == 0 then
    if final then W.pendingSel = nil end
    return false
  end
  if #keys < #sel.keys and not final and not interim then return false end
  local complete = #keys == #sel.keys or final
  wipe(W.selected)
  local feedView = ns.convs[sel.active] and ns.convs[sel.active].custom
  for _, k in ipairs(keys) do
    W.selected[k] = true
    -- a whisper that rides along in a feed stays unread until you answer or open it
    if not (feedView and ns.convs[k].isWhisper) then ns.MarkSeen(ns.convs[k]) end
  end
  W.newMark = nil
  W.active = ns.convs[sel.active] and sel.active or keys[1]
  if ns.OpenFeed() then
    ns.FeedUsed(W.active)
    ns.FillFeed()
  end
  if complete then
    W.userPicked = true
    W.pendingSel = nil
  end
  ns.UpdateHeader()
  ns.RenderAll()
  ns.MarkRailDirty()
  ns.ApplySendTarget()
  if W.membersShown then ns.RefreshMembers() end
  return true
end

-- Add / remove one conversation from the combined view (never removes the last one).
function ns.ToggleSelected(key)
  local conv = ns.convs[key]
  if not conv or not W.win then return end
  -- a feed is read by itself: picking anything from one, or one itself, just goes there
  if conv.custom or ns.OpenFeed() then return ns.SetActive(key) end
  W.userPicked = true
  if W.selected[key] then
    if ns.SelectedCount() <= 1 then return end
    W.selected[key] = nil
    if W.active == key then W.active = next(W.selected) end
    W.newMark = nil
  else
    W.selected[key] = true
    W.active = key
    W.newMark, W.newSeen = conv.since, nil
    ns.MarkSeen(conv)
  end
  ns.UpdateHeader()
  ns.RenderAll()
  ns.MarkRailDirty()
  ns.ApplySendTarget()
  ns.SaveSelection()
  if W.membersShown then ns.RefreshMembers() end
end

-- First start: Guild when the character has one, otherwise System. Re-checked as
-- guild info arrives, until the user picks something themselves.
function ns.MaybeDefaultGuild()
  if W.win and not W.userPicked and not W.pendingSel and W.active == "system" and ns.convs["guild"] then
    ns.SetActive("guild", true)
  end
end

ns.OnConvClosed = function(key)
  if key == W.active and key:find("^f:") then       -- the feed you were reading was deleted
    for _, g in ipairs(ns.GROUP_ORDER) do
      local first = ns.GroupList(g)[1]
      if first then return ns.SetActive(first.key) end
    end
  end
  if W.selected[key] then
    W.selected[key] = nil
    W.newMark = nil
    if W.active == key then W.active = next(W.selected) end
    if not W.active then
      ns.SetActive(ns.convs["system"] and "system" or next(ns.convs), true)
    else
      ns.UpdateHeader()
      ns.RenderAll()
      ns.ApplySendTarget()
    end
    ns.SaveSelection()          -- don't wait for the closed one at the next login
  end
end

-- ---------------------------------------------------------------------------
-- Members panel
-- ---------------------------------------------------------------------------
-- A name in the list; clicking it opens the input line as a whisper to them,
-- right-clicking it opens the name menu.
local function MemberRow(i)
  local row = W.memberRows[i]
  if row then return row end
  row = CreateFrame("Button", nil, W.members)
  row:SetPoint("TOPLEFT", W.members, "TOPLEFT", 2, -(25 + (i - 1) * 15))
  row:SetSize(MEMBERS_W - 4, 15)        -- fixed, so names don't reflow while the drawer rolls
  row.fs = FS(row, 11, "text")
  row.fs:SetPoint("LEFT", 6, 0)
  row.fs:SetWidth(MEMBERS_W - 12)
  row.fs:SetHeight(14)
  row.fs:SetWordWrap(false)
  row.hover = row:CreateTexture(nil, "HIGHLIGHT")
  row.hover:SetAllPoints()
  row.hover:SetColorTexture(1, 1, 1, 0.08)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button)
    if not self.who then return end
    if button == "RightButton" then
      -- the drawer owns the menu: rows are reused as the list changes
      ns.Safe(ns.OpenNameMenu, W.members, {
        who = self.who, label = self.name, battleNet = self.battleNet,
        battleTag = self.battleNet and ns.BNetTag(self.who) or nil,
      })
    else
      ns.Safe(ns.StartWhisper, self.who, self.battleNet)
    end
  end)
  row:SetScript("OnEnter", function(self)
    if not (self.who and cfg.channelTips) then return end
    TipAt(self)
    GameTooltip:SetText(self.who)
    GameTooltip:AddLine("Click to whisper", 0.7, 0.7, 0.7)
    GameTooltip:AddLine("Right-click: invite and more", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  W.memberRows[i] = row
  return row
end

local function UnitClassFile(unit)
  if UnitClassBase then
    local c = UnitClassBase(unit)
    if type(c) == "string" and not issecret(c) then return c end
  end
  local _, c = UnitClass(unit)
  if type(c) == "string" and not issecret(c) then return c end
  return nil
end

function ns.RefreshMembers()
  if not (W.members and W.membersShown) then return end
  local conv = ns.convs[W.active]
  local th = ns.Theme()
  local lines, title = {}, "RECENT"
  -- while minimized or sliding, list for the full height the drawer is heading back to
  local height = (W.minimized or W.slide) and cfg.height or W.members:GetHeight()
  local cap = max(1, floor((height - 28) / 15))
  -- `who` is the name a whisper goes to, when it differs from the one shown
  local function add(name, class, who, battleNet)
    if #lines >= cap or type(name) ~= "string" or issecret(name) then return end
    local icon = cfg.showIcon and ns.ClassIcon(class, 12) or ""
    if icon ~= "" then icon = icon .. " " end
    who = who or name
    if who == ns.myName then who = nil end        -- not yourself
    lines[#lines + 1] = {
      text = format("%s|cff%s%s|r", icon, ns.ClassHex(class) or th.text, name),
      who = who, name = name, battleNet = battleNet,
    }
  end
  local key = conv and conv.key
  if key == "party" or key == "raid" or key == "instance" then
    title = "GROUP"
    if IsInRaid and IsInRaid() then
      for i = 1, GetNumGroupMembers() do
        local u = "raid" .. i
        if UnitExists(u) then add((ns.UnitFull(u)), UnitClassFile(u), ns.RealmName(u)) end
      end
    else
      add((ns.UnitFull("player")), UnitClassFile("player"))
      for i = 1, 4 do
        local u = "party" .. i
        if UnitExists(u) then add((ns.UnitFull(u)), UnitClassFile(u), ns.RealmName(u)) end
      end
    end
  elseif key == "guild" or key == "officer" then
    title = "ONLINE"
    if GetNumGuildMembers and GetGuildRosterInfo then
      local total = GetNumGuildMembers()
      for i = 1, total do
        if #lines >= cap then break end
        local name, _, _, _, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
        if online and type(name) == "string" and not issecret(name) then
          -- Forever's roster name is already "First Last"; retail names carry "-Realm"
          add(ns.IS_FOREVER and name or (name:match("^([^-]+)") or name), classFile, name)
        end
      end
    end
  elseif conv then
    local seen, h = {}, conv.custom and ViewRecords(80) or conv.history
    for i = #h, max(1, #h - 80), -1 do
      local r = h[i]
      if r.kind == "speech" and r.author and not seen[r.author] then
        seen[r.author] = true
        local battleNet = r.etype == "BN_WHISPER"
        add(r.author, r.class, (battleNet and conv.who) or ns.LinkName(r.link), battleNet)
      end
    end
  end
  W.membersTitle:SetText(title)
  for i = 1, #lines do
    local row, line = MemberRow(i), lines[i]
    row.who, row.name, row.battleNet = line.who, line.name, line.battleNet
    row.hover:SetAlpha(line.who and 1 or 0)
    row.fs:SetText(line.text)
    row:Show()
  end
  for i = #lines + 1, #W.memberRows do W.memberRows[i]:Hide() end
end

-- ---------------------------------------------------------------------------
-- Toasts
-- ---------------------------------------------------------------------------
local TOAST_H, TOAST_MAX = 36, 3

local function ToastReflow()
  ns.PlaceToasts(W.toasts, TOAST_H)          -- Alerts.lua knows where they go
end
ns.ReflowToasts = function() if W.toasts then ToastReflow() end end

local function ToastRemove(t)
  for i = #W.toasts, 1, -1 do
    if W.toasts[i] == t then table.remove(W.toasts, i) end
  end
  t:Hide()
  t.expire = nil
  W.toastPool[#W.toastPool + 1] = t
  ToastReflow()
end

local function ToastColors(t)
  local th = ns.Theme()
  local r, g, b = H(th.win)
  t.bg:SetColor(r, g, b, 0.97)
  TintWash(t.washTop, t.washBottom, th, 0.97)
  t.title:SetTextColor(H(th.text))
  t.body:SetTextColor(H(th.dim))
end

local function GetToast()
  local t = table.remove(W.toastPool)
  if t then return t end
  t = CreateFrame("Button", nil, UIParent)
  t:SetSize(ns.ToastWidth(), TOAST_H)
  t:SetFrameStrata("HIGH")
  t:SetClampedToScreen(true)
  -- a card of its own, following the theme's roundness (laid out in Alerts.lua)
  t.bg = Rounded(t, "BACKGROUND", -2, nil, "card")
  t.washTop = Rounded(t, "BACKGROUND", 1, nil, "card", nil, "top")
  t.washBottom = Rounded(t, "BACKGROUND", 1, nil, "card", nil, "bottom")
  t.stripe = t:CreateTexture(nil, "ARTWORK")
  t.stripe:SetWidth(3)
  t.title = FS(t, 12, "text", "")
  t.title:SetWordWrap(false)
  t.body = FS(t, 11, "dim", "")
  t.body:SetPoint("TOPLEFT", t.title, "BOTTOMLEFT", 0, -2)
  t.body:SetWordWrap(false)
  t:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  t:SetScript("OnClick", function(self, button)
    local key = self.convKey
    ToastRemove(self)
    if button == "LeftButton" and key and ns.convs[key] then
      if W.minimized then ns.SetMinimized(false, true) end
      if not ns.GoTo(key) then ns.SetActive(key) end
      ns.Wake()
    end
  end)
  return t
end

function ns.Toast(title, text, convKey, color)
  if not W.win then return end
  while #W.toasts >= TOAST_MAX do ToastRemove(W.toasts[1]) end
  local t = GetToast()
  W.toasts[#W.toasts + 1] = t
  t.convKey = convKey
  t.title:SetText(title)
  t.body:SetText(StripEscapes(text or ""))
  local c = color or { 1, 1, 1 }
  t.stripe:SetColorTexture(c[1], c[2], c[3], 1)
  ToastColors(t)
  t:SetAlpha(1)
  t:Show()
  local sec = cfg.toastSec
  t.expire = (sec and sec > 0) and (GetTime() + sec) or nil
  ToastReflow()
end

local function ToastTick()
  local now = GetTime()
  for i = #W.toasts, 1, -1 do
    local t = W.toasts[i]
    if t.expire then
      local left = t.expire - now
      if left <= 0 then
        ToastRemove(t)
      elseif left < 0.5 then
        t:SetAlpha(left / 0.5)
      end
    end
  end
end

-- ---------------------------------------------------------------------------
-- Records arriving from the bridge
-- ---------------------------------------------------------------------------
ns.OnRecord = function(conv, rec)
  if not W.win or conv.key == "hidden" then return end
  -- before the "hidden from the list" check: the top drawer can watch those too
  if ns.TopDrawerRecord then ns.Safe(ns.TopDrawerRecord, conv, rec) end
  if ns.SecondRecord then ns.Safe(ns.SecondRecord, conv, rec) end
  local joined = ns.FeedTake(conv)                -- the first line of a chat the open feed holds
  if joined then ns.RenderAll() end
  if ns.BarRecord then ns.Safe(ns.BarRecord, conv, rec) end       -- the unread count on a bar addon
  -- your own message, just typed: go where you can see it
  if rec.mine and not (rec.old or rec.from) and ns.sentAt and GetTime() - ns.sentAt < 10 then
    ns.sentAt = nil
    if ns.FollowSent(conv, rec) then
      W.railDirty = true
      return
    end
  end
  local active = W.selected[conv.key] and true or false
  local isWhisper = conv.key:find("^w:") ~= nil or conv.key == "whisperx"
  -- a whisper on screen only because the open feed holds it: it still counts as unread until
  -- you answer it or open it
  local viaFeed = active and isWhisper and ns.OpenFeed() ~= nil
  if viaFeed and rec.mine and not rec.old then ns.MarkSeen(conv) end
  -- Hidden from the list: nothing is counted or announced, unless one of your feeds holds
  -- it. Then it counts there.
  local count = conv
  if cfg.hidden[conv.key] and not active then
    count = ns.FeedFor(conv.key)
    if not count then return end
    -- a copy of a line that is already counted (on its own row, or in this feed)
    if rec.from and (not cfg.hidden[rec.from] or ns.FeedHolds(count, rec.from)) then return end
  end
  -- on screen beside the chat: in the activity panel, or in the second window
  local inDrawer = (ns.TopDrawerShows and ns.TopDrawerShows(conv)) or (ns.SecondShows and ns.SecondShows(conv))
  -- a copy in a feed counts as seen if you can see it where it was said
  local seen = false
  if rec.from then
    local origin = ns.convs[rec.from]
    seen = origin ~= nil and ((W.selected[rec.from] and not W.idle and not W.minimized)
      or (ns.TopDrawerShows and ns.TopDrawerShows(origin))
      or (ns.SecondShows and ns.SecondShows(origin))) and true or false
  end
  local muted = cfg.muted[conv.key] or (count ~= conv and cfg.muted[count.key])
  if active then
    if not joined and not ns.IsRepeat(rec, function(key) return W.selected[key] end) then
      -- the first line to arrive while minimized is where you left off
      if W.minimized and not W.awayMarked and not (rec.mine or rec.old or inDrawer) then
        W.awayMarked, W.newMark = true, rec
        ns.RenderAll()
      else
        ns.GlideAdd(W.smf, function() ns.RenderAppend(rec) end, rec.old)
      end
    end
  end
  if (viaFeed and not rec.mine or not active) and not rec.old and not inDrawer and not seen then
    if not rec.mine then count.since = count.since or rec end
    local forMe = (rec.mention and (not rec.from or conv.key == "mentions")) or (isWhisper and not rec.mine)
    -- muted: only your name, in a channel, still counts
    if muted then forMe = rec.byName and not rec.from and not isWhisper end
    if forMe or not muted then
      count.unread = count.unread + 1
      if forMe then count.mention = count.mention + 1 end
    end
  end
  W.railDirty = true

  if rec.old or rec.mine or rec.from then return end      -- a copy: the original did the alerting
  if muted and isWhisper then return end
  -- what shows in the activity panel or the second window is already on screen: it does not wake idle
  if cfg.wakeOnMessage and W.idle and not inDrawer and ns.WakesIdle(conv, rec, isWhisper, muted) then ns.Wake() end

  -- the drawer's text stays on screen while the window is faded, so it counts either way
  local visible = (active and not W.idle and not W.minimized) or inDrawer
  if ns.Alert then ns.Safe(ns.Alert, conv, rec, visible, isWhisper) end
end

-- ---------------------------------------------------------------------------
-- Stock chat: hide visuals (alpha + mouse only), keep the edit box
-- ---------------------------------------------------------------------------
local STOCK_EXTRA = {
  "GeneralDockManager", "ChatFrameMenuButton", "ChatFrameChannelButton",
  "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton",
}

local function WindowCount()
  return _G.NUM_CHAT_WINDOWS or 10
end

function ns.HideStock(on)
  local a = on and 0 or 1
  for i = 1, WindowCount() do
    local cf = _G["ChatFrame" .. i]
    if cf then
      pcall(function()
        cf:SetAlpha(a)
        cf:EnableMouse(not on)
        cf:EnableMouseWheel(not on)
        local tab = _G["ChatFrame" .. i .. "Tab"]
        if tab then tab:SetAlpha(a); tab:EnableMouse(not on) end
        local bf = cf.ButtonFrame or _G["ChatFrame" .. i .. "ButtonFrame"]
        if bf then
          if bf.EnableMouse then bf:EnableMouse(not on) end
          for _, ch in ipairs({ bf:GetChildren() }) do
            if ch.EnableMouse then ch:EnableMouse(not on) end
          end
        end
        local sb = cf.ScrollBar
        if sb and sb.EnableMouse then sb:EnableMouse(not on) end
        local eb = _G["ChatFrame" .. i .. "EditBox"]
        if eb and eb.SetIgnoreParentAlpha then eb:SetIgnoreParentAlpha(on and true or false) end
      end)
    end
  end
  for _, n in ipairs(STOCK_EXTRA) do
    local f = _G[n]
    if f then
      pcall(function()
        f:SetAlpha(a)
        if f.EnableMouse then f:EnableMouse(not on) end
      end)
    end
  end
  W.stockHidden = on and true or false
end

-- Blizzard re-applies some alphas on its own (tab flash, fades): keep them down.
local function StockReapply()
  if not W.stockHidden then return end
  for i = 1, WindowCount() do
    local cf = _G["ChatFrame" .. i]
    if cf and cf:GetAlpha() > 0 then cf:SetAlpha(0) end
    local tab = _G["ChatFrame" .. i .. "Tab"]
    if tab and tab:GetAlpha() > 0 then tab:SetAlpha(0) end
  end
  local d = _G.GeneralDockManager
  if d and d:GetAlpha() > 0 then d:SetAlpha(0) end
end

local EB_PARTS = { "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight" }

-- The input line fills the room under the chat, less a button for emotes at its end.
-- Set to Rounded it is a taller pill.
-- The header before what you type ("To Name:", "Guild:") is a little smaller than the chat text.
function ns.InputSize() return max(9, (cfg.fontSize or 13) - 2) end
local EMOJI_W = 28
local HEAD_X = 3            -- how far from the left edge of the box the input line's header starts
local function SeatEditBox(eb)
  local l, t, r = 8, 2, 18 + EMOJI_W
  if cfg.inputStyle == "pill" then l, t, r = 18, 7, 16 + EMOJI_W end
  -- A wrapping box keeps its text at the top, so the box starts far enough down that the
  -- first line sits in the middle of a one-line input; the channel name ("Guild:") is
  -- fixed to the top of the box beside that line, and the box grows upward from there.
  local one = (cfg.inputStyle == "pill" and COMP_PILL or COMP_CLASSIC) - 2 * t
  local pad = max(0, floor((one - (cfg.fontSize + 2)) / 2))
  eb:ClearAllPoints()
  eb:SetPoint("TOPLEFT", W.comp, "TOPLEFT", l, -(t + pad))
  eb:SetPoint("BOTTOMRIGHT", W.comp, "BOTTOMRIGHT", -r, t)
  local head = eb.header or (eb.GetName and _G[eb:GetName() .. "Header"])
  if head and head.GetPoint and head.SetPoint then
    head:ClearAllPoints()
    head:SetPoint("TOPLEFT", eb, "TOPLEFT", HEAD_X, 0)    -- level with the text line, which sits a little low in the box
  end
end

-- The game heads the input line with where it goes: "Tell Falco Shadowborne:", "2. Trade - City:".
-- There is little room on the line, so a whisper shows the first name and a channel its short
-- name, and the header sits at the very left of the box with the typed text right after it.
-- The game fits the header to its text once; when the text is changed here the header is fitted
-- again (its width, the colon after it, and how far in the typed text starts).
do
  local function HeaderText(eb)
    local typ = eb:GetAttribute("chatType")
    if typ == "WHISPER" or typ == "BN_WHISPER" then
      local who = eb:GetAttribute("tellTarget")
      if type(who) ~= "string" or who == "" or ns.issecret(who) or who:find("|", 1, true) then return nil end
      who = who:gsub("#%d+$", "")                         -- a Battle.net tag without its number
      local at = (ns.SEP ~= "" and who:find(ns.SEP, 1, true)) or who:find(" ", 1, true)
      if at and at > 1 then who = who:sub(1, at - 1) end
      local fmt = _G["CHAT_" .. typ .. "_SEND"]
      if type(fmt) ~= "string" or not fmt:find("%s", 1, true) then fmt = "To %s:" end
      local ok, text = pcall(string.format, fmt, who)
      return ok and text or (who .. ":")
    elseif typ == "CHANNEL" then
      local target = eb:GetAttribute("channelTarget")
      if type(target) == "string" and tonumber(target) then target = tonumber(target) end
      if not ((type(target) == "number" and target > 0) or (type(target) == "string" and target ~= "")) then return nil end
      local ok, _, name = pcall(GetChannelName, target)
      if not ok or type(name) ~= "string" or name == "" or ns.issecret(name) then return nil end
      return ns.ShortChannelName(ns.ChannelLabel(name)) .. ":"
    end
    return nil
  end

  function ns.ShortHeader(eb)
    local head = eb.header or (eb.GetName and _G[eb:GetName() .. "Header"])
    if not (head and head.SetText and head.GetStringWidth) then return end
    local suffix = eb.headerSuffix or (eb.GetName and _G[eb:GetName() .. "HeaderSuffix"])
    local suffixShown = suffix and suffix.IsShown and suffix:IsShown()
    local text = HeaderText(eb)
    if text then
      -- the game may draw the colon itself, as a separate piece after the header
      local mark = suffixShown and suffix:GetText()
      if type(mark) == "string" and not ns.issecret(mark) and mark:find("^%s*:") then text = text:gsub(":%s*$", "") end
      head:SetText(text)
    end
    head:SetJustifyH("LEFT")
    local w = math.ceil(head:GetStringWidth() or 0)
    head:SetWidth(max(1, w))
    local extra = 0
    if suffixShown then
      suffix:ClearAllPoints()
      suffix:SetPoint("LEFT", head, "RIGHT", 0, 0)
      extra = math.ceil(suffix:GetStringWidth() or 0)
    end
    local _, r, t, b = eb:GetTextInsets()
    eb:SetTextInsets(HEAD_X + w + extra + 3, r, t, b)
  end
end
-- Where an input box sits, typed in or not: in the window's own strata, just above the input
-- line, so a window that covers the input line covers the box too and gets its clicks.
-- The game marks the box "top level", as it does the spellbook and mail. Such a frame is not
-- ordered by level against our window in the same way, so the box drew over a spellbook that
-- covered it whatever its level. The mark is taken off.
function ns.RestEditBox(eb)
  if not (W.comp and eb.SetFrameStrata) then return end
  if eb.IsToplevel and eb:IsToplevel() then eb:SetToplevel(false) end
  local level = W.comp:GetFrameLevel() + 2
  if eb:GetFrameStrata() ~= "MEDIUM" then eb:SetFrameStrata("MEDIUM") end
  if eb:GetFrameLevel() ~= level then eb:SetFrameLevel(level) end
end

-- The game lifts a box above everything each time it opens it. This puts it back, and runs
-- every frame so the box is not seen over a window first.
function ns.KeepEditBoxesDown()
  for i = 1, WindowCount() do
    local eb = _G["ChatFrame" .. i .. "EditBox"]
    if eb and eb:IsShown() then pcall(ns.RestEditBox, eb) end
  end
end

function ns.SeatEditBoxes()
  for i = 1, WindowCount() do
    local eb = _G["ChatFrame" .. i .. "EditBox"]
    if eb then pcall(SeatEditBox, eb) end
  end
end

-- Seat Blizzard's own edit boxes on our composer (anchors + font). The only script
-- hook on them is the key press in Recall.lua, so the secure chat code runs as stock.
-- A wrapping box takes Enter as a new line. It is a message, not a document: a line break typed
-- at the end sends it as the game would; any other (a paste) becomes a space.
function ns.KeepOneMessage(eb)
  local text = eb:GetText()
  if type(text) ~= "string" or issecret(text) or not text:find("[\r\n]") then return end
  local send = text:find("[\r\n]%s*$") ~= nil
  local flat = text:gsub("%s*[\r\n]+%s*", " "):gsub("%s+$", "")
  if flat ~= text then eb:SetText(flat) end
  if send and flat ~= "" then
    local go = eb:GetScript("OnEnterPressed")
    if go then go(eb) end
  elseif send then
    eb:SetText("")
  end
end

function ns.SetupEditBoxes()
  for i = 1, WindowCount() do
    local name = "ChatFrame" .. i .. "EditBox"
    local eb = _G[name]
    if eb then
      pcall(function()
        SeatEditBox(eb)
        ns.RestEditBox(eb)
        for _, part in ipairs(EB_PARTS) do
          local t = _G[name .. part]
          if t then t:SetAlpha(0) end
        end
        if eb.focusLeft then eb.focusLeft:SetAlpha(0) end
        if eb.focusMid then eb.focusMid:SetAlpha(0) end
        if eb.focusRight then eb.focusRight:SetAlpha(0) end
        eb:SetFont(FontPath(), cfg.fontSize, "")
        for _, part in ipairs({ "header", "headerSuffix" }) do
          local fs = eb[part] or _G[name .. (part == "header" and "Header" or "HeaderSuffix")]
          if fs and fs.SetFont then fs:SetFont(FontPath(), ns.InputSize(), "") end
        end
        if ns.ShortHeader then ns.ShortHeader(eb) end        -- the header's width follows its size
        if eb.SetTextInsets then eb:SetTextInsets(2, 2, 0, 0) end
        -- wrapping: the game's line is one long line that scrolls sideways. As a multi-line box
        -- the text wraps (and the input line grows with it); Enter still sends (see KeepOneMessage).
        if eb.SetMultiLine and not (eb.IsMultiLine and eb:IsMultiLine()) then eb:SetMultiLine(true) end
      end)
      if ns.HookRecall then ns.Safe(ns.HookRecall, eb) end
      -- shorter headers on the input line (see ns.ShortHeader), whenever the game rewrites one
      if not eb.bzHead then
        eb.bzHead = true
        local after = function(self) ns.Safe(ns.ShortHeader, self) end
        if _G.hooksecurefunc then
          if eb.UpdateHeader then pcall(hooksecurefunc, eb, "UpdateHeader", after) end
          if not W.headHooked and _G.ChatEdit_UpdateHeader then
            W.headHooked = true
            pcall(hooksecurefunc, "ChatEdit_UpdateHeader", after)
          end
        end
        ns.Safe(ns.ShortHeader, eb)
      end
      -- the input line grows while what is typed wraps (see ns.GrowComposer)
      if eb.HookScript and not eb.bzGrow then
        eb.bzGrow = true
        eb:HookScript("OnTextChanged", function(self)
          ns.Safe(ns.KeepOneMessage, self)
          ns.Safe(ns.GrowComposer, self)
        end)
        eb:HookScript("OnHide", function(self) ns.Safe(ns.GrowComposer, self) end)
        -- (after the game's own handler has sent it: see ns.FollowSent)
        eb:HookScript("OnEnterPressed", function() ns.sentAt = GetTime() end)
      end
    end
  end
end

local function ActiveEditBox()
  local cf = _G.SELECTED_CHAT_FRAME or _G.DEFAULT_CHAT_FRAME
  if not cf then return nil end
  return cf.editBox or _G[cf:GetName() .. "EditBox"]
end

-- Is one of Blizzard's input boxes being typed in, or sitting on our input line waiting?
-- A waiting one (the IM chat style) sits just above the input line (see ns.RestEditBox), so
-- clicking it is handled by the game itself.
local function InputState()
  local typing, waiting, hasText = false, false, false
  for i = 1, WindowCount() do
    local eb = _G["ChatFrame" .. i .. "EditBox"]
    if eb and eb:IsShown() then
      local text = eb:GetText()
      if issecret(text) or (type(text) == "string" and text ~= "") then hasText = true end
      if eb:HasFocus() then
        typing = true
      else
        waiting = true
      end
    end
  end
  return typing, waiting, hasText
end

local function SetEditBoxAlpha(a)
  for i = 1, WindowCount() do
    local eb = _G["ChatFrame" .. i .. "EditBox"]
    if eb then pcall(eb.SetAlpha, eb, a) end
  end
end

-- ---------------------------------------------------------------------------
-- Where the input line sends
--   one channel selected  -> that channel
--   several selected      -> Say
-- A "/g", "/p", "/2" ... command changes it (Blizzard's own sticky chat type does
-- that); the new target is remembered for that selection and comes back whenever
-- the same channels are selected again. Clicking the selected channel again resets
-- it. Targets are plain strings: "SAY", "GUILD", "CHANNEL:2", "WHISPER:First Last".
-- Only the edit box's own chat-type attributes are written (no hooks).
-- ---------------------------------------------------------------------------
local function SelectionSig()
  if ns.OpenFeed() then return W.active end       -- a feed remembers, whatever is in it
  local keys = {}
  for k in pairs(W.selected) do keys[#keys + 1] = k end
  table.sort(keys)
  return table.concat(keys, "+")
end

local function TargetUsable(t)
  local typ, arg = t:match("^([^:]+):?(.*)$")
  if not typ then return false end
  if typ == "SAY" or typ == "YELL" or typ == "EMOTE" then return true end
  if typ == "PARTY" then return IsInGroup and IsInGroup() and true or false end
  if typ == "RAID" then return IsInRaid and IsInRaid() and true or false end
  if typ == "INSTANCE_CHAT" then
    local cat = _G.LE_PARTY_CATEGORY_INSTANCE
    return IsInGroup and cat and IsInGroup(cat) and true or false
  end
  if typ == "GUILD" or typ == "OFFICER" then return IsInGuild and IsInGuild() and true or false end
  if typ == "CHANNEL" then
    local id = GetChannelName and GetChannelName(tonumber(arg) or 0)
    return type(id) == "number" and id > 0
  end
  if typ == "WHISPER" then return arg ~= "" and not arg:find("|K", 1, true) end
  return false      -- includes a remembered Battle.net target: it may be someone else by now
end

local TARGET_OF = {
  say = "SAY", party = "PARTY", raid = "RAID", instance = "INSTANCE_CHAT", guild = "GUILD", officer = "OFFICER",
}

-- How a message to one conversation is addressed; nil for one you can't speak in.
function ns.TargetFor(conv)
  if not conv then return nil end
  -- Always Battle.net for a Battle.net chat: a reply must never fall through to Say.
  if conv.battleNet then
    return "BN_WHISPER:" .. (ns.BNetName(conv.battleTag) or conv.who or conv.label)
  end
  local t = TARGET_OF[conv.key]
  if not t and conv.chIndex and not conv.unavailable then t = "CHANNEL:" .. conv.chIndex end
  if not t and conv.isWhisper and conv.who then t = "WHISPER:" .. conv.who end
  return t
end

-- In a feed: the chat you last spoke in if the feed holds it, else the first one in it you
-- can speak in. A feed of nothing but notices sends where you last spoke.
local function FeedTargetOf(feed)
  local last = ns.lastSent
  local def = ns.CustomFeed(feed.key)
  if def then
    if last and def.keys[last.key] and TargetUsable(last.target) then return last.target end
    for _, key in ipairs({ "guild", "party", "raid", "instance", "officer", "say" }) do
      local t = def.keys[key] and TARGET_OF[key] or nil
      if t and TargetUsable(t) then return t end
    end
    for _, c in ipairs(ns.GroupList("Channels", true)) do
      local t = def.keys[c.key] and ns.TargetFor(c)
      if t and TargetUsable(t) then return t end
    end
  end
  if last and TargetUsable(last.target) then return last.target end
  return TargetUsable("GUILD") and "GUILD" or "SAY"
end

local function DefaultTarget()
  local feed = ns.OpenFeed()
  if feed then return FeedTargetOf(feed) end
  if ns.SelectedCount() == 1 then
    local conv = ns.convs[W.active]
    local t = ns.TargetFor(conv)
    if t and (conv.battleNet or TargetUsable(t)) then return t end
  end
  return "SAY"
end

local function WantedTarget()
  local mem = ns.SendGet(SelectionSig())
  if mem and TargetUsable(mem) then return mem end
  return DefaultTarget()
end

local function ReadTarget(eb)
  local typ = eb:GetAttribute("stickyType") or eb:GetAttribute("chatType")
  if type(typ) ~= "string" then return nil end
  if typ == "CHANNEL" then return "CHANNEL:" .. tostring(eb:GetAttribute("channelTarget") or "") end
  if typ == "WHISPER" or typ == "BN_WHISPER" then return typ .. ":" .. tostring(eb:GetAttribute("tellTarget") or "") end
  return typ
end

local function WriteTarget(eb, t)
  local typ, arg = t:match("^([^:]+):?(.*)$")
  eb:SetAttribute("chatType", typ)
  eb:SetAttribute("stickyType", typ)
  if typ == "CHANNEL" then eb:SetAttribute("channelTarget", tonumber(arg) or arg) end
  if typ == "WHISPER" or typ == "BN_WHISPER" then eb:SetAttribute("tellTarget", arg) end
  if eb.UpdateHeader then
    eb:UpdateHeader()
  elseif _G.ChatEdit_UpdateHeader then
    ChatEdit_UpdateHeader(eb)
  end
end

local function ChatLocked()
  local ci = _G.C_ChatInfo
  if ci and ci.InChatMessagingLockdown then
    local ok, locked = pcall(ci.InChatMessagingLockdown)
    return ok and locked and true or false
  end
  return false
end

-- The selection changed (or was reset): write the wanted target on the next tick.
function ns.ApplySendTarget()
  W.sendDirty = true
end

-- Something about one conversation changed. Only re-aim the input line if it is selected:
-- otherwise a message being typed to someone else must be left alone.
function ns.Retarget(key)
  if W.selected and W.selected[key] then W.sendDirty = true end
end

function ns.ResetSend()
  ns.SendSet(SelectionSig(), nil)
  W.sendDirty = true
end

function ns.SendForget() ns.SendSet(SelectionSig(), nil) end

function ns.SendRemember(target)
  if not target or target:find("^BN_WHISPER") then return end
  ns.SendSet(SelectionSig(), target ~= DefaultTarget() and target or nil)
  W.sendDirty = true
end

local function Activate(eb)
  if eb:HasFocus() then return end
  local util = _G.ChatFrameUtil
  if util and util.ActivateChat then
    util.ActivateChat(eb)
  elseif _G.ChatEdit_ActivateChat then
    ChatEdit_ActivateChat(eb)
  else
    eb:Show()
    eb:SetFocus()
  end
end

-- A click on the input line while the game has its box put away (the classic chat style).
function ns.OpenInput()
  if ChatLocked() then
    ns.Print("the game limits addon chat here. Press Enter to type.")
    return
  end
  local eb = ActiveEditBox()
  if eb then Activate(eb) end
end

ns.TargetUsable = TargetUsable

-- The chat menu: address the input line to a channel, opening it. What is typed stays.
function ns.StartChat(target)
  if ChatLocked() then
    ns.Print("the game limits addon chat here. Press Enter to type.")
    return
  end
  local eb = ActiveEditBox()
  if not eb then return end
  Activate(eb)
  WriteTarget(eb, target)
end

-- Put text (an emote, a face, a marker) in the input line, opening it if need be.
function ns.InsertText(text)
  if ChatLocked() then
    ns.Print("the game limits addon chat here. Press Enter to type.")
    return
  end
  local eb = ActiveEditBox()
  if not eb then return end
  Activate(eb)
  eb:Insert(text)
end

-- Open the input line addressed to someone. Anything already typed stays.
function ns.StartWhisper(who, battleNet)
  if ChatLocked() then
    ns.Print("the game limits addon chat here. Type /w " .. who .. " instead.")
    return
  end
  local eb = ActiveEditBox()
  if not eb then return end
  Activate(eb)
  eb:SetAttribute("chatType", battleNet and "BN_WHISPER" or "WHISPER")
  eb:SetAttribute("tellTarget", who)
  if eb.UpdateHeader then
    eb:UpdateHeader()
  elseif _G.ChatEdit_UpdateHeader then
    ChatEdit_UpdateHeader(eb)
  end
end

-- Put a slash command on the input line for the player to send with Enter. Some actions
-- (guild invites) are blocked when an addon does them, but fine when the game runs the
-- command you typed. A message already being written is never replaced.
function ns.StartCommand(text)
  if ChatLocked() then
    ns.Print("the game limits addon chat here. Type " .. text .. " instead.")
    return
  end
  local eb = ActiveEditBox()
  if not eb then ns.Print("type " .. text); return end
  Activate(eb)
  local cur = eb:GetText()
  if type(cur) == "string" and cur ~= "" then
    ns.Print("finish your message first, then type " .. text)
    return
  end
  eb:SetText(text)
  eb:SetCursorPosition(#text)
end

local function SendTick()
  if not W.win then return end
  if W.sendDirty then
    if ChatLocked() then return end
    local t = WantedTarget()
    for i = 1, WindowCount() do
      local eb = _G["ChatFrame" .. i .. "EditBox"]
      if eb then pcall(WriteTarget, eb, t) end
    end
    W.sendApplied = t
    W.sendDirty = false
    ns.ShowTarget(t)
    return
  end
  -- Did the user change it (a "/g ..." message made Guild the sticky type)? Remember it.
  local eb = ActiveEditBox()
  if not eb or not W.sendApplied then return end
  local ok, cur = pcall(ReadTarget, eb)
  if ok and cur and cur ~= W.sendApplied then
    W.sendApplied = cur
    ns.ShowTarget(cur)
    if cur:find("^BN_WHISPER") then return end      -- never remembered: the name code changes
    if cur == DefaultTarget() then ns.SendSet(SelectionSig(), nil) else ns.SendSet(SelectionSig(), cur) end
  end
end

-- ---------------------------------------------------------------------------
-- Idle fade (chrome fades out and hides; text stays; channel list collapses)
-- ---------------------------------------------------------------------------
function ns.ApplyIdle(on)
  if on == W.idle then return end
  W.idle = on
  local fade = cfg.fade                          -- (folding the list needs no fading)
  if ns.TopDrawerIdle then ns.TopDrawerIdle(on and fade) end
  if on then
    if fade then
      W.alphaTarget = max(0, min(1, cfg.idleAlpha or 0))
      W.win:EnableMouse(false)
      W.smf:EnableMouse(false)
      W.smf:EnableMouseWheel(false)
    end
    if cfg.idleCollapse and W.railOpen then
      W.railAuto = true
      ns.SetRailOpen(false, false)
    end
    -- minimize, as instance mode does, unless it is already (yours, or instance mode's)
    if cfg.idleMinimize and not W.minimized and not W.inst then
      W.idleMin = true
      ns.SetMinimized(true, false, true)
    end
  else
    if W.idleMin then
      W.idleMin = nil
      ns.SetMinimized(false, false, true)
    end
    W.alphaTarget = 1
    W.chrome:Show()
    W.win:EnableMouse(true)
    W.smf:EnableMouse(true)
    W.smf:EnableMouseWheel(true)
    if W.railAuto then
      W.railAuto = false
      ns.SetRailOpen(true, false)
    end
  end
end

-- Live change of the idle opacity (settings slider).
function ns.SetIdleAlpha(v)
  ns.Set("idleAlpha", max(0, min(1, v)))
  if W.idle and cfg.fade then
    W.alphaTarget = cfg.idleAlpha
    if cfg.idleAlpha > 0 then W.chrome:Show() end
  end
end

-- Only what you picked (Settings > Idle) ends idle: whispers and guild to begin with, and
-- your name in anything. A muted channel only counts for your name.
function ns.WakesIdle(conv, rec, isWhisper, muted)
  local pick = cfg.wakeFor
  if rec.byName and pick.mentions then return true end
  if muted then return false end
  return pick[isWhisper and "whispers" or conv.key] == true
end

function ns.Wake()
  W.idleFor = 0
  if W.idle then ns.ApplyIdle(false) end
end

local function AnimateAlpha(dt)
  if W.alphaCur == W.alphaTarget then return end
  local step = dt * 4
  if W.alphaCur < W.alphaTarget then
    W.alphaCur = min(W.alphaTarget, W.alphaCur + step)
  else
    W.alphaCur = max(W.alphaTarget, W.alphaCur - step)
  end
  W.win:SetAlpha(W.alphaCur)               -- everything in the window: background, text, input line, panels
  SetEditBoxAlpha(W.alphaCur)
  if W.alphaCur <= 0 and W.alphaTarget <= 0 then W.chrome:Hide() end
end

local function IdleCheck(dt)
  if W.idleMin and not W.minimized then W.idleMin = nil end       -- brought back by hand
  -- instance mode has the window while you are inside: idle leaves it alone
  if cfg.idleOn == false or W.inst or not (cfg.fade or cfg.idleCollapse or cfg.idleMinimize)
      or (W.minimized and not W.idleMin) then
    if W.idle then ns.Wake() end
    W.idleFor = 0
    return
  end
  local active = W.win:IsMouseOver()
  if not active and ns.SettingsOpen and ns.SettingsOpen() then active = true end
  if not active and ns.CopyOpen and ns.CopyOpen() then active = true end
  if not active and ns.ChatMenuOpen and ns.ChatMenuOpen() then active = true end
  if not active and ns.SecondMouseOver and ns.SecondMouseOver() then active = true end
  if not active and W.searchShown then active = true end      -- reading results: stay bright
  if not active and W.chrome:IsShown() then
    active = (W.members:IsShown() and W.members:IsMouseOver()) or (W.sideTab:IsShown() and W.sideTab:IsMouseOver())
      or (W.searchPane:IsShown() and W.searchPane:IsMouseOver()) or (W.findTab:IsShown() and W.findTab:IsMouseOver())
      or (W.gearTab:IsShown() and W.gearTab:IsMouseOver())
      or (ns.TopDrawerMouseOver and ns.TopDrawerMouseOver())
  end
  if not active then
    local getActive = (_G.ChatFrameUtil and _G.ChatFrameUtil.GetActiveWindow) or _G.ChatEdit_GetActiveWindow
    local focus = getActive and getActive()
    if focus and focus.HasFocus and focus:HasFocus() then active = true end
  end
  if not active and _G.DropDownList1 and DropDownList1:IsShown() and DropDownList1:IsMouseOver() then active = true end
  if active then
    W.idleFor = 0
    if W.idle then ns.ApplyIdle(false) end
  else
    W.idleFor = (W.idleFor or 0) + dt
    if not W.idle and W.idleFor >= cfg.fadeDelay then ns.ApplyIdle(true) end
  end
end

-- ---------------------------------------------------------------------------
-- Reactions: a small button on the message under the mouse, and the picker it opens
-- ---------------------------------------------------------------------------
local function MessageUnderMouse()
  local smf = W.smf
  if not (smf:IsShown() and smf:IsMouseOver()) then return nil end
  local lines = smf.visibleLines
  if type(lines) ~= "table" then return nil end
  local x, y = GetCursorPosition()
  local scale = smf:GetEffectiveScale()
  x, y = x / scale, y / scale
  for i = 1, #lines do
    local fs = lines[i]
    if fs:IsShown() then
      local l, b, w, h = fs:GetRect()
      if l and not (issecret(l) or issecret(b) or issecret(w) or issecret(h))
          and x >= l and x <= l + w and y >= b and y <= b + h then
        local info = LineEntry(i, fs)
        return info and info.bzRec, fs
      end
    end
  end
  return nil
end

local function IconButton(parent, id, size)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size + 4, size + 4)
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.tex = b:CreateTexture(nil, "ARTWORK")
  b.tex:SetPoint("CENTER")
  b.tex:SetSize(size, size)
  local file, l, r, t, bottom = ns.ReactionCoords(id)
  b.tex:SetTexture(file)
  b.tex:SetTexCoord(l, r, t, bottom)
  return b
end

local function HideReactions()
  if W.react then W.react:Hide() end
  if W.picker then W.picker:Hide() end
end

local function OpenPicker()
  local rec = W.react.rec
  if not rec then return end
  local p = W.picker
  if not p then
    p = CreateFrame("Frame", nil, W.win)
    p:SetFrameLevel(W.smf:GetFrameLevel() + 20)
    p:SetSize(#ns.REACTIONS * 24 + 4, 28)
    p:EnableMouse(true)
    p.bg = p:CreateTexture(nil, "BACKGROUND")
    p.bg:SetAllPoints()
    RegTex(p.bg, "panel")
    MakeBorder(p)
    for i, id in ipairs(ns.REACTIONS) do
      local b = IconButton(p, id, 18)
      b:SetPoint("LEFT", p, "LEFT", 3 + (i - 1) * 24, 0)
      b:SetScript("OnEnter", function(self) self.bg:SetColorTexture(unpack(ns.Theme().hover)) end)
      b:SetScript("OnLeave", function(self) self.bg:SetColorTexture(0, 0, 0, 0) end)
      b:SetScript("OnClick", function()
        local target = p.rec
        HideReactions()
        if target then ns.Safe(ns.ToggleReaction, target, id) end
      end)
    end
    W.picker = p
    ApplyColors()
  end
  p.rec, p.away = rec, 0
  -- placed on the window, not on the line, so new chat doesn't carry it away
  local top = (W.react:GetTop() or 0) - (W.smf:GetBottom() or 0)
  p:ClearAllPoints()
  p:SetPoint("BOTTOMRIGHT", W.smf, "BOTTOMRIGHT", 0, top + 2)
  p:Show()
end

local function ReactTick(dt)
  local p = W.picker
  if p and p:IsShown() then
    if p:IsMouseOver() or W.react:IsMouseOver() then
      p.away = 0
    else
      p.away = p.away + dt
      if p.away > 0.6 then HideReactions() end
    end
    return
  end
  if W.react and W.react:IsShown() and W.react:IsMouseOver() then return end
  local rec, line
  if cfg.reactions and not W.idle and ns.ReactRoute then rec, line = MessageUnderMouse() end
  if not (rec and ns.ReactRoute(rec)) then
    if W.react then W.react:Hide() end
    return
  end
  local b = W.react
  if not b then
    b = IconButton(W.win, "add", 14)
    b:SetFrameLevel(W.smf:GetFrameLevel() + 10)
    -- the choices appear as soon as the mouse is on the icon (a click does the same)
    b:SetScript("OnEnter", OpenPicker)
    b:SetScript("OnClick", OpenPicker)
    W.react = b
  end
  local th = ns.Theme()
  b.bg:SetColorTexture(H(th.win))
  b.tex:SetVertexColor(H(th.text))
  b.rec = rec
  b:ClearAllPoints()
  b:SetPoint("TOPRIGHT", line, "TOPRIGHT", 0, 2)
  b:Show()
end

-- A reaction arrived or was clicked: redraw without losing your place.
function ns.OnReaction(rec)
  if not (W.smf and W.selected[rec.convKey]) then return end
  local scroll = W.smf:GetScrollOffset()
  ns.RenderAll()
  W.smf:SetScrollOffset(scroll or 0)
end

local function Tick(self, dt)
  AnimateAlpha(dt)
  local step = min(dt, 0.1)          -- a stutter (just after zoning) mustn't skip a slide
  if W.scaleTo then ns.Safe(ns.StepScale, step) end
  AnimateSlide(step)
  AnimateFold(step)
  if W.railAnim then AnimateRail(step) end
  if W.railDrag then DragRail() end
  AnimateDrawer(dt)
  if next(ns.glides) then ns.Safe(ns.GlideTick, step) end
  if ns.TopDrawerTick then ns.Safe(ns.TopDrawerTick, step) end
  if ns.SecondTick then ns.Safe(ns.SecondTick) end
  if #W.toasts > 0 then ToastTick() end
  ns.Safe(PlaceRules)

  ns.Safe(PlaceLook)
  ns.Safe(ns.KeepEditBoxesDown)
  W.acc = (W.acc or 0) + dt
  if W.acc < 0.1 then return end
  local d = W.acc
  W.acc = 0
  W.slow = (W.slow or 0) + d

  if W.railDirty then
    W.railDirty = false
    ns.RefreshRail()
    if W.membersShown then ns.RefreshMembers() end
  end
  if W.listChanged then
    W.listChanged = false
    if ns.FillFeed() then
      ns.RenderAll()
      ns.ApplySendTarget()
    end
    if ns.SettingsOpen and ns.SettingsOpen() then ns.RefreshSettings() end
  end
  IdleCheck(d)
  ns.Safe(SendTick)
  ns.Safe(ReactTick, d)

  if W.smf:IsShown() then
    local scrolled = (W.smf:GetScrollOffset() or 0) > 0
    local hover = ns.MouseOnChat(W.smf, W.jump, W.up)     -- the scroll pills show on mouseover only
    W.jump:SetShown(hover and scrolled and not W.idle and not W.slide)
    if W.jump:IsShown() then FrostPlace(W.jump, "all") end
    W.up:SetShown(hover and ns.CanScrollUp(W.smf) and not W.idle and not W.slide)
    if W.up:IsShown() then FrostPlace(W.up, "all") end
    local above = NewAbove() and not W.idle and not W.slide
    if above then
      local s = format("%d new", W.newCount)
      if W.newFs:GetText() ~= s then
        W.newFs:SetText(s)
        local wl = floor((W.newFs:GetStringWidth() or 0) + 0.5) + 32
        W.newGo:SetWidth(wl)
        W.newBtn:SetWidth(wl + W.newRead:GetWidth())
      end
      FrostPlace(W.newGo, "left")
      FrostPlace(W.newRead, "right")
    end
    W.newBtn:SetShown(above)
  end
  local typing, waiting, hasText = InputState()
  W.typeHere:SetShown(not typing and not waiting and not W.idle)
  -- no hint text in the line: an empty box is empty, and text left in it is all that shows
  W.placeholder:SetShown(false)

  if W.slow >= 1 then
    W.slow = 0
    StockReapply()
  end
end

-- ---------------------------------------------------------------------------
-- Theme / settings application
-- ---------------------------------------------------------------------------
-- The window's corner radius, from 0 (square) up; nil is the built in look.
function ns.SetCorners(radius)
  if type(radius) ~= "number" or radius == 12 then radius = nil end
  if radius == ROUND.radius then return end
  ROUND.radius = radius
  ROUND.stamp = ROUND.stamp + 1
  W.look = nil                                    -- PlaceLook lays the window out again
  for _, box in ipairs(ROUND.boxes) do box:Place() end
  if ns.PlaceTopDrawer then ns.PlaceTopDrawer() end
  if ns.SecondPlace then ns.SecondPlace() end
  if ns.ReflowToasts then ns.ReflowToasts() end
end
function ns.ApplyTheme()
  if not W.win then return end
  ns.SetCorners(ns.Theme().corners)
  ns.ClearIconCache()
  ns.PaintConvs()                                 -- before anything that writes their tags
  ApplyColors()
  local th = ns.Theme()
  ApplyFrost()
  W.gearTex:SetVertexColor(H(W.settingsShown and th.text or th.dim))
  W.lockTex:SetVertexColor(H(th.dim))
  ns.PaintIdleSwitch()
  W.copyTex:SetVertexColor(H(th.dim))
  if W.chatTex then W.chatTex:SetVertexColor(H(th.dim)) end
  if W.archTex then W.archTex:SetVertexColor(H(th.dim)) end
  W.railTab.arrow:SetVertexColor(H(th.dim))
  PlaceDrawer()                                   -- the side tabs' arrows
  if ns.PlaceTopDrawer then ns.PlaceTopDrawer() end
  ns.SearchRefresh()
  if ns.ArchiveView then ns.ArchiveView.Refresh() end
  if ns.RefreshSettings then ns.RefreshSettings() end
  for _, t in ipairs(W.toasts) do ToastColors(t) end
  W.placeholder:SetTextColor(H(th.faint))
  ns.RefreshRail()
  ns.UpdateHeader()
  ns.RenderAll()
  if W.membersShown then ns.RefreshMembers() end
end

function ns.ApplyFont()
  if not W.smf then return end
  local path = FontPath()
  for _, e in ipairs(fsTargets) do
    local _, size, flags = e.fs:GetFont()
    if size and not e.fs.keepFont then e.fs:SetFont(path, size, flags or "") end
  end
  W.smf:SetFont(path, cfg.fontSize, "")
  if ns.TopDrawerFont then ns.TopDrawerFont(path) end
  if ns.SecondFont then ns.SecondFont(path) end
  ns.SetupEditBoxes()
end

-- ---------------------------------------------------------------------------
-- Build
-- ---------------------------------------------------------------------------
local function SavePosition()
  local win = W.win
  local l, b = win:GetLeft(), win:GetBottom()
  if not (l and b) then return end
  win:ClearAllPoints()
  win:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
  ns.Set("x", floor(l * 10 + 0.5) / 10)
  ns.Set("y", floor(b * 10 + 0.5) / 10)
end

-- Window scale (Settings > Window). The window stays where it is by its bottom left corner.
-- Takes the window to `scale` at once, keeping its bottom left corner where it is.
local function ScaleNow(scale)
  local win = W.win
  local old = win:GetScale() or 1
  if math.abs(old - scale) < 0.0002 then return end
  local l, b = win:GetLeft(), win:GetBottom()
  win:SetScale(scale)
  if l and b then
    win:ClearAllPoints()
    win:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * old / scale, b * old / scale)
    SavePosition()
  end
  PlaceDrawer()
  if ns.PlaceTopDrawer then ns.PlaceTopDrawer() end
  if ns.SecondPlace then ns.SecondPlace() end
  W.look = nil
end

-- At once: login, /bc reset.
function ns.ApplyScale()
  local win = W.win
  if not win then return end
  W.scaleTo = nil
  ScaleNow(max(0.7, min(1.5, cfg.scale or 1)))
end

-- The slider: the window eases to the new size, a little each frame, so dragging the slider
-- grows and shrinks it smoothly instead of in jumps.
function ns.AnimateScale()
  if not W.win then return end
  W.scaleTo = max(0.7, min(1.5, cfg.scale or 1))
end

function ns.StepScale(dt)
  local win, to = W.win, W.scaleTo
  if not (win and to) then return end
  local cur = win:GetScale() or 1
  local d = to - cur
  if math.abs(d) < 0.004 then
    W.scaleTo = nil
    ScaleNow(to)
    PlaceDrawer()                                        -- the settings catch up once it has settled
  else
    ScaleNow(cur + d * min(1, (dt or 0.016) * 14))
  end
end

-- The input line (Settings > Look): a plain strip, or a taller rounded pill.
local function ApplyComposer()
  local win = W.win
  if not (win and W.comp and W.inbgFlat) then return end
  local pill = cfg.inputStyle == "pill"
  COMP_H = (pill and COMP_PILL or COMP_CLASSIC) + (W.compExtra or 0)
  W.inbgFlat:SetShown(not pill)
  W.placeholder:ClearAllPoints()
  W.placeholder:SetPoint("LEFT", pill and 22 or 14, 0)
  W.typeHere:ClearAllPoints()
  W.typeHere:SetPoint("TOPLEFT", pill and 10 or 6, pill and -6 or -3)
  W.typeHere:SetPoint("BOTTOMRIGHT", -(EMOJI_W + (pill and 14 or 8)), pill and 6 or 3)
  if W.emojiBtn then
    W.emojiBtn:ClearAllPoints()
    -- stays at the foot of the line as it grows; the plain strip keeps clear of the resize grip
    W.emojiBtn:SetPoint("BOTTOMRIGHT", W.comp, "BOTTOMRIGHT", pill and -14 or -18, pill and 9 or 2)
  end
  PlaceComp()
  if not W.slide then win:SetHeight(RestHeight()) end
  LayoutSMF()
  ns.SeatEditBoxes()
  W.look = nil
end

-- How much taller than one line the typed text has grown, measured by laying the same text
-- out in a hidden line of the same font and width. 0 for a box that doesn't wrap.
local function WrappedExtra(eb)
  if not (eb and eb:IsShown() and eb.IsMultiLine and eb:IsMultiLine()) then return 0 end
  local text = eb:GetText() or ""
  if text == "" then return 0 end
  local m = W.eruler
  if not m then
    m = W.comp:CreateFontString(nil, "OVERLAY")
    m:SetWordWrap(true)
    m:Hide()
    W.eruler = m
  end
  local font, size, flags = eb:GetFont()
  m:SetFont(font or FontPath(), size or cfg.fontSize, flags or "")
  local il, ir = 0, 0
  if eb.GetTextInsets then il, ir = eb:GetTextInsets() end
  local width = (eb:GetWidth() or 0) - (il or 0) - (ir or 0)
  if width < 40 then return 0 end
  m:SetWidth(width)
  m:SetText("Ay")
  local one = m:GetStringHeight() or 0
  m:SetText(text)
  local all = m:GetStringHeight() or 0
  if one <= 0 then return 0 end
  return max(0, floor(all - one + 0.5))
end

-- The input line grows upward as the text wraps onto more lines, so all of it can be
-- seen while it is typed, and shrinks back once it is sent. The chat gives up the room.
function ns.GrowComposer(eb)
  if not (W.comp and W.inbgFlat and eb) then return end
  local extra = WrappedExtra(eb)
  if extra == 0 and eb and W.compEB and eb ~= W.compEB then return end   -- another window's box
  local base = cfg.inputStyle == "pill" and COMP_PILL or COMP_CLASSIC
  extra = min(extra, max(0, cfg.height - HEAD_H - base - 60))            -- always leave some chat
  if extra > 0 then W.compEB = eb end
  if extra == (W.compExtra or 0) then return end
  W.compExtra = extra
  ApplyComposer()
end

-- Square or rounded window.
local function ApplyLook()
  if not W.win then return end
  local round = cfg.shape == "round"
  for _, t in ipairs(W.hard) do t:SetShown(not round) end
  for _, t in ipairs(W.square) do t:SetShown(not round) end
  W.railBg:SetShown(not round)
  W.sideTab.shapeKey, W.findTab.shapeKey, W.gearTab.shapeKey = nil, nil, nil
  PlaceDrawer()
  if ns.PlaceTopDrawer then ns.PlaceTopDrawer() end
  if ns.RefreshRail then ns.RefreshRail() end
  LayoutSMF()
  W.look = nil
end

-- The input line's look changed (plain strip or rounded pill).
function ns.ApplyInput()
  if W.smf then ApplyComposer() end
end

ns.ApplyLook = ApplyLook

-- ---------------------------------------------------------------------------
-- Chat that comes in at the top and flows down (Settings > Chat). The message frame does the
-- stacking itself (its insert mode); here the modes are set, the lines of one message are put
-- in the right order (RenderRec), and the little arrows that sit on the chat's edges are moved
-- to the opposite edge, pointing the other way. Every chat view registers itself here.
-- ---------------------------------------------------------------------------
ns.flowViews = {}

-- view = { smf = frame, jump = { f, point, rel, relPoint, x, y, tex, rot }, up = {...}, new = {...} }
function ns.FlowRegister(view) ns.flowViews[#ns.flowViews + 1] = view end

-- Does chat flow down in this frame? The activity panel and the second window can each be
-- left out of "Reverse chat flow" (smf.flowSkip names the setting that does it).
function ns.FlowDown(smf)
  return (cfg.flowDown and not (smf and smf.flowSkip and cfg[smf.flowSkip])) and true or false
end

-- The game's name for the mode has changed between versions (a word or a number, in any
-- case): try the likely ones and keep the one it takes. Returns what worked, for /blizzcord flow.
function ns.SetFlow(smf)
  if not (smf and smf.SetInsertMode) then return nil end
  local down = ns.FlowDown(smf)
  if not down and not smf.bzFlow then return "unchanged" end      -- never touched: the game's own way
  local tries = down and { _G.SCROLLING_MESSAGE_FRAME_INSERT_MODE_TOP, "TOP", "top" }
    or { _G.SCROLLING_MESSAGE_FRAME_INSERT_MODE_BOTTOM, "BOTTOM", "bottom" }
  for i = 1, 3 do
    local v = tries[i]
    if v ~= nil and pcall(smf.SetInsertMode, smf, v) then
      local got = smf.GetInsertMode and smf:GetInsertMode()
      if type(got) ~= "string" or got:lower() == (down and "top" or "bottom") then
        smf.bzFlow = true
        ns.flowUsed = tostring(v) .. (got ~= nil and (" -> " .. tostring(got)) or "")
        return ns.flowUsed
      end
    end
  end
  return "refused"
end

function ns.FlowFlip(pt)
  return (pt:gsub("TOP", "\1"):gsub("BOTTOM", "TOP"):gsub("\1", "BOTTOM"))
end

function ns.FlowMirror(spec, down)
  if not spec then return end
  local f = spec.f
  f:ClearAllPoints()
  if down then
    f:SetPoint(ns.FlowFlip(spec.point), spec.rel, ns.FlowFlip(spec.relPoint), spec.x, -spec.y)
  else
    f:SetPoint(spec.point, spec.rel, spec.relPoint, spec.x, spec.y)
  end
  if spec.tex then spec.tex:SetRotation(down and spec.rot + math.pi or spec.rot) end
end

function ns.ApplyFlow(quiet)
  for _, v in ipairs(ns.flowViews) do
    if not quiet then v.smf:Clear() end
    ns.SetFlow(v.smf)
    local down = ns.FlowDown(v.smf)
    ns.FlowMirror(v.jump, down)
    ns.FlowMirror(v.up, down)
    ns.FlowMirror(v.new, down)
  end
  if not quiet then ns.RenderAll() end
end

-- ---------------------------------------------------------------------------
-- Smooth chat. The message frame itself jumps when a line is added; to glide instead, it sits
-- in a clipping box (ns.ChatBox). A new message is added with the frame shifted back to where
-- the old lines were, and the shift then eases away, so the lines slide into place and the new
-- one slides in from below (or from above where chat flows down). The final place is always
-- the frame's own, so a wrong guess about the height only costs a few pixels at the start.
-- ---------------------------------------------------------------------------
ns.glides = {}

-- The frame and the box around it. Anchor the box where the frame used to go. The box
-- sits at the level the frame itself used to have (default: 5 above its parent): a clipping
-- box may be drawn as one piece at its own level, and it must be above the backgrounds.
function ns.ChatBox(name, parent, level)
  level = level or (parent:GetFrameLevel() + 5)
  local clip = CreateFrame("Frame", nil, parent)
  clip:SetClipsChildren(true)
  clip:SetFrameLevel(level)
  local smf = CreateFrame("ScrollingMessageFrame", name, clip)
  smf:SetFrameLevel(level)
  smf:SetAllPoints(clip)
  smf.clip, clip.smf = clip, smf
  smf.glideShift = 0
  local clear = smf.Clear                       -- a fresh drawing never glides
  smf.Clear = function(self, ...)
    ns.GlideSet(self, 0)
    return clear(self, ...)
  end
  return smf, clip
end

-- Shift the frame inside its box by `shift` (pixels, 0 at rest).
function ns.GlideSet(smf, shift)
  smf.glideShift = shift
  local clip = smf.clip
  if not clip then return end
  local y = ns.FlowDown(smf) and shift or -shift
  smf:SetPoint("TOPLEFT", clip, "TOPLEFT", 0, y)
  smf:SetPoint("BOTTOMRIGHT", clip, "BOTTOMRIGHT", 0, y)
  if shift == 0 then ns.glides[smf] = nil end
end

-- How tall `text` comes out when laid in the frame's width (a blank line is one line).
function ns.LineHeight(smf, text)
  local m = smf.ruler
  if not m then
    m = smf.clip:CreateFontString(nil, "OVERLAY")
    m:SetWordWrap(true)
    m:Hide()
    smf.ruler = m
  end
  local font, size, flags = smf:GetFont()
  m:SetFont(font or ns.FontPath(), size or cfg.fontSize, flags or "")
  m:SetWidth(max(40, (smf:GetWidth() or 0) - 2))
  m:SetText("Ay")
  local one = max(1, m:GetStringHeight() or 1)
  local space = smf.GetSpacing and smf:GetSpacing() or 1
  if text:find("^%s*$") then return one + space end
  m:SetText(text)
  local h = m:GetStringHeight() or one
  return h + floor(h / one + 0.5) * space
end

-- Run `add` (which adds lines to the frame); the lines glide in when that makes sense.
function ns.GlideAdd(smf, add, skip)
  if skip or cfg.smooth == false or not (smf and smf.clip and smf:IsVisible())
      or (smf:GetScrollOffset() or 0) > 0 or W.minimized or W.slide or W.idle then
    return add()
  end
  local grown = 0
  local plain = smf.AddMessage
  smf.AddMessage = function(self, text, ...)
    if type(text) == "string" and not ns.issecret(text) then
      local good, h = pcall(ns.LineHeight, self, text)       -- a wrong guess must never lose the line
      if good and type(h) == "number" then grown = grown + h end
    end
    return plain(self, text, ...)
  end
  local ok, a, b = pcall(add)
  smf.AddMessage = plain                          -- back to the frame's own (never nil: the game keeps
                                                  -- its methods on the frame itself)
  if not ok then error(a, 0) end
  if grown > 0 then
    local from = min(90, (smf.glideShift or 0) + grown)
    smf.glide = { from = from, t = 0 }
    ns.glides[smf] = true
    ns.GlideSet(smf, from)
  end
  return a, b
end

-- Slide the newest line of the main chat in once more (the Glide time slider lets go).
function ns.GlidePreview()
  local smf = W.smf
  if not (smf and smf.clip and smf:IsVisible()) or cfg.smooth == false then return end
  local from = 40
  smf.glide = { from = from, t = 0 }
  ns.glides[smf] = true
  ns.GlideSet(smf, from)
end

-- Called every frame: eases each shifted frame back to rest.
function ns.GlideTick(dt)
  for smf in pairs(ns.glides) do
    local g = smf.glide
    if not g then
      ns.GlideSet(smf, 0)
    else
      g.t = g.t + dt
      local p = min(1, g.t / ((cfg.smoothMs or 200) / 1000))
      local ease = 1 - (1 - p) * (1 - p) * (1 - p)
      ns.GlideSet(smf, p >= 1 and 0 or g.from * (1 - ease))
      if p >= 1 then smf.glide = nil end
    end
  end
end

-- The input line moved to the top or back to the bottom (Settings > Window).
function ns.ApplyInputPos()
  if not W.smf then return end
  PlaceComp()
  LayoutSMF()
  PlaceDrawer()
  if ns.PlaceTopDrawer then ns.PlaceTopDrawer() end
  ns.RefreshRail()
  ns.SeatEditBoxes()
  W.look = nil
end

function ns.BuildWindow()
  if W.win then return end
  W.rows, W.groupLabels, W.memberRows, W.toastPool = {}, {}, {}, {}

  local win = CreateFrame("Frame", "BlizzcordWindow", UIParent)
  W.win = win
  win:SetScale(max(0.7, min(1.5, cfg.scale or 1)))
  win:SetSize(cfg.width, cfg.height)
  win:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cfg.x, cfg.y)
  win:SetFrameStrata("MEDIUM")
  win:SetFrameLevel(20)
  win:SetMovable(true)
  win:SetResizable(true)
  win:SetClampedToScreen(true)
  if win.SetResizeBounds then
    win:SetResizeBounds(380, 150, 1000, 800)
  elseif win.SetMinResize then
    win:SetMinResize(380, 150)
  end
  win:EnableMouse(true)

  local chrome = CreateFrame("Frame", nil, win)
  W.chrome = chrome
  chrome:SetAllPoints(win)
  chrome:SetFrameLevel(win:GetFrameLevel() + 1)
  local bg = chrome:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  RegTex(bg, "win")
  local wt, wb = ns.AddWash(chrome, 1)
  W.square = { bg, wt, wb }                    -- the square pieces the rounded window replaces
  for _, e in ipairs(MakeBorder(chrome)) do W.square[#W.square + 1] = e end

  -- header -----------------------------------------------------------------
  local head = CreateFrame("Frame", nil, chrome)
  W.head = head
  head:SetPoint("TOPLEFT")
  head:SetPoint("TOPRIGHT")
  head:SetHeight(HEAD_H)
  local hbg = head:CreateTexture(nil, "BACKGROUND")
  hbg:SetAllPoints()
  RegTex(hbg, "head")
  W.square[#W.square + 1] = hbg
  local hsep = head:CreateTexture(nil, "BORDER")
  hsep:SetPoint("BOTTOMLEFT")
  hsep:SetPoint("BOTTOMRIGHT")
  hsep:SetHeight(1)
  RegTex(hsep, "sep")
  W.hsep = hsep
  W.hard = { hsep }                          -- the hard lines the rounded look drops
  head:EnableMouse(true)
  head:RegisterForDrag("LeftButton")
  head:SetScript("OnDragStart", function()
    if not cfg.locked then win:StartMoving() end
  end)
  head:SetScript("OnDragStop", function()
    win:StopMovingOrSizing()
    SavePosition()
    PlaceDrawer()
    if ns.PlaceTopDrawer then ns.PlaceTopDrawer() end
  end)

  W.btnMin = MiniButton(head, "_", 20, 18, function() ns.SetMinimized(not W.minimized, true) end, "Minimize")
  W.btnMin:SetPoint("RIGHT", -3, 0)
  -- icon buttons: our own baked icons, tinted to the theme
  local function IconButton(file, size, tip, onClick)
    local b = CreateFrame("Button", nil, head)
    b:SetSize(20, 18)
    b.hl = b:CreateTexture(nil, "BACKGROUND")
    b.hl:SetAllPoints()
    b.hl:Hide()
    local tex = b:CreateTexture(nil, "ARTWORK")
    tex:SetSize(size, size)
    tex:SetPoint("CENTER")
    tex:SetTexture("Interface\\AddOns\\Blizzcord\\media\\" .. file)
    b:SetScript("OnEnter", function(self)
      local th = ns.Theme()
      self.hl:SetColorTexture(unpack(th.hover))
      self.hl:Show()
      tex:SetVertexColor(H(th.text))
      TipAt(self)
      GameTooltip:SetText(tip)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
      self.hl:Hide()
      tex:SetVertexColor(H(ns.Theme().dim))
      GameTooltip:Hide()
    end)
    b:SetScript("OnClick", onClick)
    return b, tex
  end

  local copy
  copy, W.copyTex = IconButton("copy.tga", 12, "Copy chat text", function() ns.ToggleCopy() end)
  copy:SetPoint("RIGHT", W.btnMin, "LEFT", -2, 0)
  local before = copy
  if ns.IS_FOREVER then
    -- the Archive: chat older than a day lives in its own addon, opened from here
    local arch
    arch, W.archTex = IconButton("archive.tga", 14, "Archive: older chat by day, with search", function() ns.ToggleArchive() end)
    arch:SetPoint("RIGHT", copy, "LEFT", -2, 0)
    before = arch
  end
  do
    local function Tip(self)
      TipAt(self)
      GameTooltip:SetText(cfg.locked and "Position and size: locked" or "Position and size: unlocked")
      GameTooltip:AddLine(cfg.locked and "Click to move or resize again." or "Click to lock them.", 0.7, 0.7, 0.7)
      GameTooltip:Show()
    end
    W.btnLock, W.lockTex = IconButton("unlock.tga", 13, "Lock position and size", function(self)
      ns.Set("locked", not cfg.locked)
      ns.ApplyLock()
      Tip(self)
    end)
    W.btnLock:SetPoint("RIGHT", before, "LEFT", -2, 0)
    W.btnLock:HookScript("OnEnter", Tip)
  end

  -- the idle switch, just left of the lock: off means the Idle tab is ignored (and kept as it is)
  do
    local b = CreateFrame("Button", nil, head)
    W.btnIdle = b
    b:SetSize(26, 18)
    b:SetPoint("RIGHT", W.btnLock, "LEFT", -2, 0)
    local track = b:CreateTexture(nil, "ARTWORK")
    track:SetTexture("Interface\\AddOns\\Blizzcord\\media\\pill.tga")
    track:SetSize(22, 11)
    track:SetPoint("CENTER")
    local knob = b:CreateTexture(nil, "OVERLAY")
    knob:SetTexture("Interface\\AddOns\\Blizzcord\\media\\dot.tga")
    knob:SetSize(8, 8)
    W.idleTrack = track
    local function Tip(self)
      TipAt(self)
      GameTooltip:SetText(cfg.idleOn ~= false and "Idle: on" or "Idle: off")
      if cfg.idleOn == false then
        GameTooltip:AddLine("The Idle settings are ignored. Click to use them again.", 0.7, 0.7, 0.7, true)
      elseif cfg.fade or cfg.idleCollapse or cfg.idleMinimize then
        GameTooltip:AddLine("Click to stop the window going idle.", 0.7, 0.7, 0.7, true)
      else
        GameTooltip:AddLine("Nothing happens when idle yet: choose in Settings > Idle.", 0.7, 0.7, 0.7, true)
      end
      GameTooltip:Show()
    end
    b:SetScript("OnEnter", Tip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
      ns.Set("idleOn", cfg.idleOn == false)
      if cfg.idleOn == false then ns.Wake() end     -- undo whatever idle had done
      ns.PaintIdleSwitch()
      Tip(self)
    end)
    function ns.PaintIdleSwitch()
      local th, on = ns.Theme(), cfg.idleOn ~= false
      track:SetVertexColor(H(on and th.accent or th.faint))
      knob:SetVertexColor(H(on and th.onAccent or "FFFFFF"))
      knob:ClearAllPoints()
      knob:SetPoint("CENTER", track, on and "RIGHT" or "LEFT", on and -5.5 or 5.5, 0)
    end
    ns.PaintIdleSwitch()
  end

  -- the chat menu (slash commands, emotes, languages), left of the idle switch
  W.btnChat, W.chatTex = IconButton("chat.tga", 13, "Chat menu", function(self) ns.ToggleChatMenu(self) end)
  W.btnChat:SetPoint("RIGHT", W.btnIdle, "LEFT", -2, 0)
  W.btnChat:HookScript("OnHide", function() ns.CloseChatMenu() end)

  W.title = FS(head, 13, "text", "")
  W.title:SetPoint("LEFT", head, "LEFT", 10, 0)
  W.title:SetHeight(16)
  W.topic = FS(head, 11, "dim", "")
  W.topic:SetPoint("LEFT", W.title, "RIGHT", 8, 0)
  W.topic:SetPoint("RIGHT", W.btnChat, "LEFT", -6, 0)
  W.topic:SetHeight(14)
  W.topic:SetWordWrap(false)

  -- rail -------------------------------------------------------------------
  local rail = CreateFrame("Frame", nil, chrome)
  W.rail = rail
  rail:SetPoint("TOPLEFT", head, "BOTTOMLEFT")
  rail:SetPoint("BOTTOMLEFT", chrome, "BOTTOMLEFT", 0, 0)
  rail:SetWidth(RAIL_OPEN)
  local rbg = rail:CreateTexture(nil, "BACKGROUND")
  rbg:SetAllPoints()
  RegTex(rbg, "rail")
  W.railBg = rbg
  local rsep = rail:CreateTexture(nil, "BORDER")
  rsep:SetPoint("TOPRIGHT")
  rsep:SetPoint("BOTTOMRIGHT")
  rsep:SetWidth(1)
  RegTex(rsep, "sep")
  W.hard[#W.hard + 1] = rsep
  rail:EnableMouseWheel(true)
  rail:SetScript("OnMouseWheel", function(_, delta)
    W.railOffset = max(0, W.railOffset - (delta > 0 and 1 or -1))
    ns.RefreshRail()
  end)

  -- drag the line between the list and the chat; double-click to fit the names again
  local split = CreateFrame("Button", nil, rail)
  W.split = split
  split:SetWidth(6)
  split:SetPoint("TOP", rail, "TOPRIGHT", -1, 0)
  split:SetPoint("BOTTOM", rail, "BOTTOMRIGHT", -1, 0)
  split:SetFrameLevel(win:GetFrameLevel() + 9)
  local grab = split:CreateTexture(nil, "HIGHLIGHT")
  grab:SetPoint("TOP")
  grab:SetPoint("BOTTOM")
  grab:SetWidth(2)
  grab:SetColorTexture(1, 1, 1, 0.35)
  split:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" and not cfg.locked then W.railDrag = { x = CursorX(), w = W.railW } end
  end)
  split:SetScript("OnMouseUp", function() W.railDrag = nil end)
  split:SetScript("OnDoubleClick", function()
    W.railDrag, W.railUser = nil, nil
    ns.RefreshRail()
  end)
  split:SetScript("OnEnter", function(self)
    TipAt(self)
    GameTooltip:SetText("Drag to resize")
    GameTooltip:AddLine("Double-click to fit the names", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  split:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- composer slot ----------------------------------------------------------
  local comp = CreateFrame("Frame", nil, chrome)
  W.comp = comp
  PlaceComp()
  local cbg = comp:CreateTexture(nil, "BACKGROUND")
  cbg:SetAllPoints()
  RegTex(cbg, "comp")
  W.square[#W.square + 1] = cbg
  local csep = comp:CreateTexture(nil, "BORDER")
  csep:SetPoint("TOPLEFT")
  csep:SetPoint("TOPRIGHT")
  csep:SetHeight(1)
  RegTex(csep, "sep")
  W.csep = csep
  PlaceComp()
  W.hard[#W.hard + 1] = csep
  local inbg = comp:CreateTexture(nil, "BACKGROUND", nil, 1)
  inbg:SetPoint("TOPLEFT", 6, -3)
  inbg:SetPoint("BOTTOMRIGHT", -6, 3)
  RegTex(inbg, "inbg")
  W.inbgFlat = inbg
  W.pill = Rounded(comp, "BACKGROUND", 2, "inbg")       -- the rounded input line
  W.cardRail = Rounded(rail, "BACKGROUND", 3, "inbg", "panel")    -- the rounded look's panels
  W.cardChat = Rounded(chrome, "BACKGROUND", 3, "inbg", "panel")
  W.roundWin = Rounded(chrome, "BACKGROUND", 0, "win", "win")         -- the whole window, rounded
  W.roundHead = Rounded(W.head, "BACKGROUND", 0, "head", "win", "top")
  W.roundWashTop = Rounded(chrome, "BACKGROUND", 1, nil, "win", nil, "top")        -- the theme's fade, rounded
  W.roundWashBottom = Rounded(chrome, "BACKGROUND", 1, nil, "win", nil, "bottom")
  ns.AddWashSets(W.roundWashTop, W.roundWashBottom)
  if ns.BuildEmotes then ns.BuildEmotes(comp) end
  W.placeholder = FS(comp, 12, "faint", "")
  W.placeholder:SetPoint("LEFT", 14, 0)
  W.placeholder:SetWordWrap(false)
  W.placeholder:SetText("Click or press Enter to chat")
  local typeHere = CreateFrame("Button", nil, comp)
  W.typeHere = typeHere
  typeHere:SetPoint("TOPLEFT", 6, -3)
  typeHere:SetPoint("BOTTOMRIGHT", -6, 3)
  typeHere:SetScript("OnClick", function() ns.Safe(ns.OpenInput) end)

  -- members ----------------------------------------------------------------
  local mem = CreateFrame("Frame", nil, chrome)
  W.members = mem
  mem:SetClipsChildren(true)
  mem:EnableMouse(true)
  local mbg = mem:CreateTexture(nil, "BACKGROUND")
  mbg:SetAllPoints()
  RegTex(mbg, "win")
  local mshade = mem:CreateTexture(nil, "BACKGROUND", nil, 1)
  mshade:SetAllPoints()
  RegTex(mshade, "rail")
  ns.AddWash(mem, 2)
  MakeBorder(mem)
  W.membersTitle = FS(mem, 9, "faint", "")
  W.membersTitle:SetPoint("TOPLEFT", 8, -8)
  mem:Hide()

  local tab = CreateFrame("Button", nil, chrome)
  W.sideTab = tab
  tab:SetSize(TAB_W, 44)
  local tbg = tab:CreateTexture(nil, "BACKGROUND")
  tbg:SetAllPoints()
  RegTex(tbg, "panel")
  tab.flat = MakeBorder(tab)
  tab.flat[#tab.flat + 1] = tbg
  tab.shape = Soft(tab, "BACKGROUND", 0, 5)
  tab.arrow = tab:CreateTexture(nil, "ARTWORK")
  tab.arrow:SetTexture("Interface\\AddOns\\Blizzcord\\media\\chevron.tga")
  tab.arrow:SetSize(10, 10)
  tab.arrow:SetPoint("CENTER")
  tab.fs = FS(tab, 11, "dim")                     -- (kept empty: the arrow is a picture)
  tab:SetScript("OnClick", function() ns.SetMembersShown(not W.membersShown, true) end)
  tab:SetScript("OnEnter", function(self)
    TipAt(self)
    GameTooltip:SetText("Members / recent speakers")
    GameTooltip:Show()
  end)
  tab:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- search -----------------------------------------------------------------
  local pane = CreateFrame("Frame", nil, chrome)
  W.searchPane = pane
  pane:SetClipsChildren(true)
  pane:EnableMouse(true)
  -- always solid and on top: nothing behind or around it may wash the results out,
  -- whatever the window's transparency
  pane:SetFrameStrata("HIGH")
  if pane.SetIgnoreParentAlpha then pane:SetIgnoreParentAlpha(true) end
  local pbg = pane:CreateTexture(nil, "BACKGROUND")
  pbg:SetAllPoints()
  RegTex(pbg, "solid")
  ns.AddWash(pane, 2, 0.85)
  MakeBorder(pane)
  local body = CreateFrame("Frame", "BlizzcordSearch", pane)
  W.searchBody = body
  body:SetPoint("TOPLEFT")
  body:SetPoint("BOTTOMLEFT")
  body:SetWidth(SEARCH_W)
  ns.BuildSearchPane(body)
  pane:Hide()

  local findTab = CreateFrame("Button", nil, chrome)
  W.findTab = findTab
  findTab:SetSize(TAB_W, FIND_H)
  local fbg = findTab:CreateTexture(nil, "BACKGROUND")
  fbg:SetAllPoints()
  RegTex(fbg, "panel")
  findTab.flat = MakeBorder(findTab)
  findTab.flat[#findTab.flat + 1] = fbg
  findTab.shape = Soft(findTab, "BACKGROUND", 0, 5)
  W.findTex = findTab:CreateTexture(nil, "ARTWORK")
  W.findTex:SetSize(12, 12)
  W.findTex:SetPoint("CENTER")
  W.findTex:SetTexture("Interface\\AddOns\\Blizzcord\\media\\search.tga")
  findTab:SetScript("OnClick", function() ns.ToggleSearch() end)
  findTab:SetScript("OnEnter", function(self)
    TipAt(self)
    GameTooltip:SetText("Search history")
    GameTooltip:Show()
  end)
  findTab:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- settings ---------------------------------------------------------------
  local gear = CreateFrame("Button", nil, chrome)
  W.gearTab = gear
  gear:SetSize(TAB_W, FIND_H)
  local gbg = gear:CreateTexture(nil, "BACKGROUND")
  gbg:SetAllPoints()
  RegTex(gbg, "panel")
  gear.flat = MakeBorder(gear)
  gear.flat[#gear.flat + 1] = gbg
  gear.shape = Soft(gear, "BACKGROUND", 0, 5)
  W.gearTex = gear:CreateTexture(nil, "ARTWORK")
  W.gearTex:SetSize(11, 11)
  W.gearTex:SetPoint("CENTER")
  W.gearTex:SetTexture("Interface\\AddOns\\Blizzcord\\media\\gear.tga")
  gear:SetScript("OnClick", function() ns.ToggleSettings() end)
  gear:SetScript("OnEnter", function(self)
    TipAt(self)
    GameTooltip:SetText("Settings")
    GameTooltip:Show()
  end)
  gear:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- the settings are not a part of the window's frame: put them away with it
  win:HookScript("OnHide", function(self)
    if not self:IsShown() and ns.CloseSettings then ns.CloseSettings() end
  end)

  -- resize grip ------------------------------------------------------------
  local grip = CreateFrame("Button", nil, chrome)
  W.grip = grip
  grip:SetSize(14, 14)
  grip:SetPoint("BOTTOMRIGHT", -1, 1)
  grip:SetFrameLevel(chrome:GetFrameLevel() + 20)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetScript("OnMouseDown", function() win:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", function()
    win:StopMovingOrSizing()
    ns.Set("width", floor(win:GetWidth() + 0.5))
    ns.Set("height", floor(win:GetHeight() + 0.5))
    SavePosition()
    ns.RefreshRail()
    PlaceDrawer()
    if ns.PlaceTopDrawer then ns.PlaceTopDrawer() end
    if W.membersShown then ns.RefreshMembers() end
  end)

  -- the channel list's fold button: a small rounded tab on the line between the list and
  -- the chat, halfway down the list (PlaceLook keeps it there)
  local rt = CreateFrame("Button", nil, chrome)
  W.railTab = rt
  rt:SetSize(RAILTAB_W, RAILTAB_H)
  rt:SetFrameLevel(chrome:GetFrameLevel() + 12)
  rt.flat = {}
  rt.shape = Soft(rt, "BACKGROUND", 0, 5)
  rt.arrow = rt:CreateTexture(nil, "ARTWORK")
  rt.arrow:SetTexture("Interface\\AddOns\\Blizzcord\\media\\chevron.tga")
  rt.arrow:SetSize(10, 10)
  rt.arrow:SetPoint("CENTER")
  rt.arrow:SetRotation(math.pi / 2)
  rt:SetScript("OnClick", function() ns.ToggleRail() end)
  rt:SetScript("OnEnter", function(self)
    self.arrow:SetVertexColor(H(ns.Theme().text))
    TipAt(self)
    GameTooltip:SetText("Show / hide the channel list")
    GameTooltip:Show()
  end)
  rt:SetScript("OnLeave", function(self)
    self.arrow:SetVertexColor(H(ns.Theme().dim))
    GameTooltip:Hide()
  end)

  -- message frame ----------------------------------------------------------
  local smf, box = ns.ChatBox("BlizzcordMessages", win)
  W.smf, W.chatBox = smf, box
  smf:SetFrameLevel(win:GetFrameLevel() + 5)
  smf:SetFading(false)
  smf:SetMaxLines(700)
  smf:SetFont(FontPath(), cfg.fontSize, "")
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
    elseif IsControlKeyDown() then
      if delta > 0 then self:PageUp() else self:PageDown() end
    else
      for _ = 1, 3 do
        if delta > 0 then self:ScrollUp() else self:ScrollDown() end
      end
    end
  end)
  smf:SetScript("OnHyperlinkClick", function(_, link, text, button) LinkClick(link, text, button) end)
  smf:SetScript("OnHyperlinkEnter", function(self, link, text) LinkEnter(self, link, text) end)
  smf:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)

  -- "jump to present" ------------------------------------------------------
  local jump = CreateFrame("Button", nil, win)
  W.jump = jump
  jump:SetFrameLevel(smf:GetFrameLevel() + 12)  -- above the reaction button (+10)
  jump:SetHeight(PILL_H)
  jump:SetPoint("BOTTOM", smf, "BOTTOM", 0, 4)
  FrostMake(jump)                              -- a frosted pill in the accent color
  local jfs = FS(jump, 11, "onFrost", "")       -- readable on the frosted accent color
  jfs:SetPoint("LEFT", 11, 0)
  jfs:SetJustifyH("LEFT")
  jfs:SetText("Jump to present")
  W.jumpTex = jump:CreateTexture(nil, "ARTWORK")
  W.jumpTex:SetTexture("Interface\\AddOns\\Blizzcord\\media\\chevron.tga")
  W.jumpTex:SetSize(9, 9)
  W.jumpTex:SetRotation(math.pi)               -- pointing down
  W.jumpTex:SetPoint("RIGHT", -9, 0)
  local jw = jfs:GetStringWidth() or 0
  jump:SetWidth(floor((jw < 10 and 84 or jw) + 0.5) + 11 + 6 + 9 + 9)
  jump:SetScript("OnClick", function() smf:ScrollToBottom() end)
  jump:Hide()

  -- "scroll up": the same frosted pill, at the top right, only while there is older chat above
  local up = CreateFrame("Button", nil, win)
  W.up = up
  up:SetFrameLevel(smf:GetFrameLevel() + 12)    -- above the reaction button (+10)
  up:SetSize(22, 18)
  up:SetPoint("TOPRIGHT", smf, "TOPRIGHT", -1, -1)
  FrostMake(up)
  W.upTex = up:CreateTexture(nil, "ARTWORK")
  W.upTex:SetTexture("Interface\\AddOns\\Blizzcord\\media\\chevron.tga")
  W.upTex:SetSize(10, 10)                      -- pointing up
  W.upTex:SetPoint("CENTER")
  up:SetScript("OnClick", function() ns.ScrollUpClick(smf) end)
  up:SetScript("OnEnter", function(self)
    TipAt(self)
    GameTooltip:SetText("Scroll up")
    GameTooltip:AddLine("Shift-click: the oldest messages", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  up:SetScript("OnLeave", function() GameTooltip:Hide() end)
  up:Hide()

  -- "up to where you left off" ----------------------------------------------
  -- Two halves of one pill: the left goes up to the first new message, the right marks the new
  -- ones as read (a right-click on either half does that too).
  local bar = CreateFrame("Frame", nil, win)
  W.newBtn = bar
  bar:SetFrameLevel(smf:GetFrameLevel() + 12)   -- above the reaction button (+10)
  bar:SetHeight(PILL_H)
  bar:SetPoint("TOP", smf, "TOP", 0, -3)
  local go = CreateFrame("Button", nil, bar)
  W.newGo = go
  go:SetHeight(PILL_H)
  go:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
  FrostMake(go)
  W.newTex = go:CreateTexture(nil, "ARTWORK")
  W.newTex:SetTexture("Interface\\AddOns\\Blizzcord\\media\\chevron.tga")
  W.newTex:SetSize(9, 9)                       -- pointing up
  W.newTex:SetPoint("LEFT", 11, 0)
  W.newFs = FS(go, 11, "onFrost", "")
  W.newFs:SetPoint("LEFT", 25, 0)
  W.newFs:SetJustifyH("LEFT")
  go:SetWidth(80)
  local read = CreateFrame("Button", nil, bar)
  W.newRead = read
  read:SetHeight(PILL_H)
  read:SetPoint("TOPLEFT", go, "TOPRIGHT", 0, 0)
  FrostMake(read)
  local rfs = FS(read, 11, "text", "")
  rfs:SetPoint("CENTER")
  rfs:SetText("Mark read")
  local rw = rfs:GetStringWidth() or 0
  read:SetWidth(floor((rw < 10 and 52 or rw) + 0.5) + 20)
  bar:SetWidth(80 + read:GetWidth())
  local function NewDismiss()
    W.newSeen = W.newMark                      -- seen: no button until there is something newer
    bar:Hide()
  end
  for _, b in ipairs({ go, read }) do
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  end
  go:SetScript("OnClick", function(_, btn)
    if btn == "RightButton" then NewDismiss() else ShowNewLine() end
  end)
  read:SetScript("OnClick", function() NewDismiss() end)
  go:SetScript("OnEnter", function(self)
    TipAt(self)
    GameTooltip:SetText("Scroll up to the first new message")
    GameTooltip:AddLine("Right-click to mark them as read", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  read:SetScript("OnEnter", function(self)
    TipAt(self)
    GameTooltip:SetText("Mark the new messages as read")
    GameTooltip:Show()
  end)
  go:SetScript("OnLeave", function() GameTooltip:Hide() end)
  read:SetScript("OnLeave", function() GameTooltip:Hide() end)
  bar:Hide()
  ns.FlowRegister({ smf = smf,
    jump = { f = jump, point = "BOTTOM", rel = box, relPoint = "BOTTOM", x = 0, y = 4, tex = W.jumpTex, rot = math.pi },
    up = { f = up, point = "TOPRIGHT", rel = box, relPoint = "TOPRIGHT", x = -1, y = -1, tex = W.upTex, rot = 0 },
    new = { f = bar, point = "TOP", rel = box, relPoint = "TOP", x = 0, y = -3, tex = W.newTex, rot = 0 } })

  win:SetScript("OnUpdate", Tick)

  -- initial state ----------------------------------------------------------
  W.railOpen = cfg.rail
  W.membersShown = cfg.members
  if ns.BuildTopDrawer then ns.BuildTopDrawer() end
  if ns.BuildSecond then ns.BuildSecond() end
  ns.ApplyFlow(true)
  ApplyColors()
  ApplyRail()
  W.drawerCur = W.membersShown and MEMBERS_W or 0
  W.drawerWhich = W.membersShown and "members" or nil
  ApplyComposer()
  ApplyLook()
  LayoutSMF()
  ApplyFrost()
  W.placeholder:SetTextColor(H(ns.Theme().faint))
  W.lockTex:SetVertexColor(H(ns.Theme().dim))
  ns.PaintIdleSwitch()
  W.copyTex:SetVertexColor(H(ns.Theme().dim))
  W.chatTex:SetVertexColor(H(ns.Theme().dim))
  if W.archTex then W.archTex:SetVertexColor(H(ns.Theme().dim)) end
  if cfg.minimized then ns.SetMinimized(true, false) end
  ns.ApplyLock()
  PlaceDrawer()
end
