-- Blizzcord / Emotes
-- A smiley button at the end of the input line opens a small picker with three tabs:
-- faces, raid markers, and the game's chat emotes. Clicking one puts it in the input line
-- (it is not sent); a face goes in as its text version, like :) . Window.lua builds the
-- button through ns.BuildEmotes.

local _, ns = ...
local cfg = ns.cfg
local W = ns.W

local MEDIA = "Interface\\AddOns\\Blizzcord\\media\\"
local MARKERS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"

-- The pictures are one sheet, media\faces.tga: four across, four down (see Icons.lua).
local FACES = ns.FACES
local PICK_W = 4 * 55 + 14

local EMOTES = {
  { "Wave", "/wave" }, { "Cheer", "/cheer" }, { "Dance", "/dance" }, { "Laugh", "/laugh" },
  { "Clap", "/clap" }, { "Thank", "/thank" }, { "Bow", "/bow" }, { "Hello", "/hello" },
  { "Flex", "/flex" }, { "Kiss", "/kiss" }, { "Roar", "/roar" }, { "Salute", "/salute" },
  { "Point", "/point" }, { "Shrug", "/shrug" }, { "Cry", "/cry" }, { "Sleep", "/sleep" },
}

-- Each tab: how many to a row, the size of one, and what to put in the input line.
local TABS = {
  { name = "Faces", cols = 4, cw = 55, ch = 36 },
  { name = "Markers", cols = 4, cw = 55, ch = 34 },
  { name = "Emotes", cols = 4, cw = 55, ch = 24 },
}

local function Items(tab)
  local list = {}
  if tab == 1 then
    for i, f in ipairs(FACES) do
      local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
      list[#list + 1] = { face = { col * 0.25, col * 0.25 + 0.25, row * 0.25, row * 0.25 + 0.25 }, text = f .. " " }
    end
  elseif tab == 2 then
    for i = 1, 8 do
      local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
      list[#list + 1] = { icon = { col * 0.25, col * 0.25 + 0.25, row * 0.25, row * 0.25 + 0.25 }, text = "{rt" .. i .. "} " }
    end
  else
    for _, e in ipairs(EMOTES) do list[#list + 1] = { label = e[1], text = e[2] } end
  end
  return list
end

local P = { tab = 1, cells = {} }

local function Paint()
  local th = ns.Theme()
  for i, b in ipairs(P.tabs) do
    b.fs:SetTextColor(ns.H(i == P.tab and th.text or th.dim))
    b.under:SetShown(i == P.tab)
  end
  local def = TABS[P.tab]
  local items = Items(P.tab)
  local rows = math.ceil(#items / def.cols)
  for i, item in ipairs(items) do
    local b = P.cells[i]
    if not b then
      b = CreateFrame("Button", nil, P.grid)
      b.hl = b:CreateTexture(nil, "BACKGROUND")
      b.hl:SetAllPoints()
      b.hl:Hide()
      b.fs = ns.FS(b, 12, "text", "")
      b.fs:SetPoint("CENTER")
      b.fs:SetJustifyH("CENTER")
      b.icon = b:CreateTexture(nil, "ARTWORK")
      b.icon:SetSize(22, 22)
      b.icon:SetPoint("CENTER")
      b:SetScript("OnEnter", function(self)
        self.hl:SetColorTexture(unpack(ns.Theme().hover))
        self.hl:Show()
        if self.tip then
          ns.TipAt(self)
          GameTooltip:SetText(self.tip)
          GameTooltip:Show()
        end
      end)
      b:SetScript("OnLeave", function(self)
        self.hl:Hide()
        GameTooltip:Hide()
      end)
      b:SetScript("OnClick", function(self)
        if self.insert then ns.InsertText(self.insert) end
        P.frame:Hide()
      end)
      P.cells[i] = b
    end
    b:SetSize(def.cw, def.ch)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", P.grid, "TOPLEFT", ((i - 1) % def.cols) * def.cw, -math.floor((i - 1) / def.cols) * def.ch)
    b.insert, b.tip = item.text, item.text:gsub("%s+$", "")
    if item.icon or item.face then
      b.fs:SetText("")
      b.icon:SetTexture(item.face and (MEDIA .. "faces.tga") or MARKERS)
      b.icon:SetSize(item.face and 28 or 22, item.face and 28 or 22)
      b.icon:SetTexCoord(unpack(item.icon or item.face))
      b.icon:Show()
    else
      b.fs:SetText(item.label)
      b.icon:Hide()
    end
    b:Show()
  end
  for i = #items + 1, #P.cells do P.cells[i]:Hide() end
  P.grid:SetSize(def.cw * def.cols, rows * def.ch)
  -- the window keeps the size of the tallest tab, so it does not jump as you switch
  local tallest = 0
  for i, d in ipairs(TABS) do
    tallest = math.max(tallest, math.ceil(#Items(i) / d.cols) * d.ch)
  end
  P.frame:SetSize(PICK_W, 28 + tallest + 10)
end

local function Show(tab)
  P.tab = tab
  Paint()
end

function ns.OpenEmotes()
  if not P.frame then return end
  P.away = 0
  if not P.frame:IsShown() then
    Paint()
    P.frame:Show()
  end
end

function ns.ToggleEmotes()
  if not P.frame then return end
  if P.frame:IsShown() then
    P.frame:Hide()
  else
    ns.OpenEmotes()
  end
end

function ns.BuildEmotes(comp)
  if P.frame then return end
  local btn = CreateFrame("Button", nil, comp)
  W.emojiBtn = btn
  btn:SetSize(22, 22)
  btn:SetPoint("RIGHT", comp, "RIGHT", -8, 0)
  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints()
  icon:SetTexture(MEDIA .. "smile.tga")
  icon:SetAlpha(0.8)
  -- the picker opens as soon as the mouse is on the icon (a click does the same) and closes
  -- a moment after the mouse has left both the icon and the picker
  btn:SetScript("OnEnter", function() icon:SetAlpha(1); ns.OpenEmotes() end)
  btn:SetScript("OnLeave", function() icon:SetAlpha(0.8) end)
  btn:SetScript("OnClick", function() ns.OpenEmotes() end)

  -- the picker rises from the input line's right end
  local f = CreateFrame("Frame", "BlizzcordEmotes", W.win)
  P.frame = f
  f:SetFrameStrata("HIGH")
  f:SetPoint("BOTTOMRIGHT", comp, "TOPRIGHT", -6, 2)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  ns.RegTex(bg, "solid")
  ns.AddWash(f, 2, 0.85)
  for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
      { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local t = f:CreateTexture(nil, "BORDER")
    t:SetPoint(e[1])
    t:SetPoint(e[2])
    if e[3] then t:SetHeight(1) else t:SetWidth(1) end
    ns.RegTex(t, "border")
  end

  P.tabs = {}
  for i, def in ipairs(TABS) do
    local b = ns.MiniButton(f, def.name, 62, 20, function() Show(i) end)
    b:SetPoint("TOPLEFT", 5 + (i - 1) * 64, -4)
    b.under = b:CreateTexture(nil, "ARTWORK")
    b.under:SetPoint("BOTTOMLEFT", 6, 0)
    b.under:SetPoint("BOTTOMRIGHT", -6, 0)
    b.under:SetHeight(2)
    ns.RegTex(b.under, "accentfill")
    P.tabs[i] = b
  end
  P.grid = CreateFrame("Frame", nil, f)
  P.grid:SetPoint("TOPLEFT", 7, -28)
  f:SetScript("OnUpdate", function(_, dt)
    if f:IsMouseOver() or btn:IsMouseOver() then
      P.away = 0
    else
      P.away = (P.away or 0) + (dt or 0)
      if P.away > 0.6 then f:Hide() end
    end
  end)
  f:Hide()
end
