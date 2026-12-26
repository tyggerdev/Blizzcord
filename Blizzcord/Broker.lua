-- Blizzcord / Bar
-- "Unread: whispers | guild | channels" for bar addons (Titan Panel, EllesmereUI's data
-- bars and others that read LibDataBroker), with a clickable list on mouse-over. The
-- library comes with Blizzcord (Libs\); without a bar that shows its items, nothing
-- appears. It counts what Blizzcord has already received, keeps nothing over /reload,
-- and sends nothing.

local _, ns = ...
local cfg = ns.cfg
local H = ns.Hex2RGB

local ipairs, pairs = ipairs, pairs

local ICON = "Interface\\AddOns\\Blizzcord\\media\\icon.tga"
local LIST_W, ROW_H, HEAD_H, MAX_ROWS = 240, 18, 28, 15
local LEAVE_AFTER = 0.3          -- seconds off the entry and its list before the list closes
local SEP = " |cff8d929a|||r "   -- a gray "|" ("||" is how the game writes one)

-- The three numbers, in order, with the setting that colors each.
local GROUPS = {
  { "Whispers", "barWhisper" },
  { "Guild", "barGuild" },
  { "Channels", "barChannel" },
}
ns.BAR_COLORS = GROUPS

local unread = {}        -- [conversation key] = { n =, last =, group =, pick =, away =, named = }
local seq = 0
local data               -- our entry on the bar, once a bar library is there
local list               -- the mouse-over list
local ticker = CreateFrame("Frame")
ticker:Hide()

-- ---------------------------------------------------------------------------
-- What counts
-- ---------------------------------------------------------------------------
local OFF_AT_FIRST = { party = true, raid = true, instance = true, say = true }

-- Which number a chat adds to, and the name it is ticked under in "What counts".
local function Sort(key)
  if key:find("^w:bn:") then return 1, "bnet" end
  if key:find("^w:") or key == "whisperx" then return 1, "whisper" end
  if key == "guild" or key == "officer" then return 2, key end
  if key:find("^ch:") or key == "chx" or OFF_AT_FIRST[key] then return 3, key end
  return nil
end

function ns.BarPicked(pick)
  local v = cfg.barPicks[pick]
  if v == nil then return not OFF_AT_FIRST[pick] end
  return v and true or false
end

-- Out of your sight although it is the open chat: minimized, or faded.
local function Away()
  local W = ns.W
  return (W.minimized or (W.idle and cfg.fade and (cfg.idleAlpha or 0) < 1)) and true or false
end

local function OnScreen(conv)
  if ns.TopDrawerShows and ns.TopDrawerShows(conv) then return true end
  if ns.SecondShows and ns.SecondShows(conv) then return true end
  local W = ns.W
  if not (W.selected[conv.key] and W.win and W.win:IsVisible()) or Away() then return false end
  -- a whisper that only rides along in an open feed waits until you answer or open it
  if Sort(conv.key) == 1 and ns.OpenFeed() then return false end
  return true
end

-- You are there: the mouse is on the window, or you are typing.
local function Looking()
  local win = ns.W.win
  if win and win:IsMouseOver() then return true end
  local get = (_G.ChatFrameUtil and _G.ChatFrameUtil.GetActiveWindow) or _G.ChatEdit_GetActiveWindow
  local box = get and get()
  return (box and box.HasFocus and box:HasFocus()) and true or false
end

-- ---------------------------------------------------------------------------
-- The text on the bar
-- ---------------------------------------------------------------------------
local function Totals()
  local t = { 0, 0, 0 }
  for _, u in pairs(unread) do t[u.group] = t[u.group] + u.n end
  return t
end

local function Numbers()
  local t, out = Totals(), {}
  for i, g in ipairs(GROUPS) do out[i] = "|cff" .. cfg[g[2]] .. t[i] .. "|r" end
  return table.concat(out, SEP)
end

local FillList      -- defined with the list

local function Changed()
  if not data then return end
  local text = "Unread: " .. Numbers()
  if data.text ~= text then data.text = text end
  if list and list:IsShown() then FillList() end
  if next(unread) or (list and list:IsShown()) then ticker:Show() else ticker:Hide() end
end
ns.BarChanged = Changed          -- settings: a color or a tick changed

-- ---------------------------------------------------------------------------
-- Counting
-- ---------------------------------------------------------------------------
-- Every line Blizzcord takes in passes here (Window.lua, ns.OnRecord).
function ns.BarRecord(conv, rec)
  if not data or rec.old or rec.from then return end     -- history, or a feed's copy
  local key = conv.key
  local group, pick = Sort(key)
  if not group then return end
  if rec.mine then return ns.BarSeen(key) end            -- you answered
  if not ns.BarPicked(pick) then return end
  local selected = ns.W.selected[key] and true or false
  if cfg.hidden[key] and not selected then return end
  local muted = cfg.muted[key]
  if muted and not (rec.byName and group ~= 1) then return end
  local u = unread[key]
  -- on screen is read, unless older lines there are still waiting for you to look
  if OnScreen(conv) and not (u and u.away) then return end
  if not u then
    u = { n = 0, group = group, pick = pick }
    unread[key] = u
  end
  seq = seq + 1
  u.n, u.last = u.n + 1, seq
  u.away = u.away or (selected and Away())
  u.named = muted and true or nil
  Changed()
end

-- The chat has been read (Bridge.lua, ns.MarkSeen) or answered.
function ns.BarSeen(key)
  if unread[key] then
    unread[key] = nil
    Changed()
  end
end

-- Drop what no longer counts, and what has come into view.
local function Sweep()
  local changed
  for key, u in pairs(unread) do
    local conv = ns.convs[key]
    if not conv or not ns.BarPicked(u.pick) or (cfg.muted[key] and not u.named)
        or (OnScreen(conv) and (not u.away or Looking())) then
      unread[key] = nil
      changed = true
    end
  end
  if changed then Changed() end
end

-- ---------------------------------------------------------------------------
-- Going there
-- ---------------------------------------------------------------------------
local function HideList()
  if list then list:Hide() end
end

-- Bring Blizzcord up, on `key` when given.
local function Open(key)
  local W = ns.W
  if not W.win then return end
  HideList()
  if W.minimized then ns.SetMinimized(false, true) end
  if key and ns.convs[key] then
    ns.SetActive(key)
    ns.BarSeen(key)
  else
    -- you asked to see the window: what was waiting in the open chat is in front of you now
    for k, u in pairs(unread) do
      if W.selected[k] then u.away = false end
    end
  end
  ns.Wake()
  Changed()
end

local function NewestWhisper()
  local best, at
  for key, u in pairs(unread) do
    if u.group == 1 and ns.convs[key] and (not best or u.last > at) then best, at = key, u.last end
  end
  return best
end

-- The same choices as right-clicking the chat in Blizzcord's own list.
local function Menu(owner, key)
  local conv, api = ns.convs[key], _G.MenuUtil
  if not (conv and api and api.CreateContextMenu) then return end
  local person = { conv = key, label = conv.label, who = conv.who,
                   battleNet = conv.battleNet, battleTag = conv.battleTag }
  local actions = ns.NameActions(person)
  if #actions == 0 then return end
  GameTooltip:Hide()
  api.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(conv.label)
    for _, a in ipairs(actions) do
      if not a.run then
        root:CreateDivider()
      else
        root:CreateButton(a.text, function()
          -- typing to them needs the window up
          if a.text == "Whisper" and ns.W.minimized then ns.SetMinimized(false, true) end
          ns.Safe(a.run)
        end)
      end
    end
  end)
end

-- ---------------------------------------------------------------------------
-- The mouse-over list (drawn here: the game's tooltip can't be clicked)
-- ---------------------------------------------------------------------------
local function Text(parent, size)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFont(ns.FontPath(), size, "")
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

local function Row(i)
  local r = list.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, list)
  r:SetSize(LIST_W - 2, ROW_H)
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  r.hl = r:CreateTexture(nil, "HIGHLIGHT")
  r.hl:SetAllPoints()
  r.name = Text(r, 12)
  r.name:SetPoint("LEFT", 11, 0)
  r.name:SetSize(LIST_W - 70, 14)
  r.count = Text(r, 12)
  r.count:SetPoint("RIGHT", -11, 0)
  r.count:SetJustifyH("RIGHT")
  r:SetScript("OnClick", function(self, button)
    if not self.key then return end
    if button == "RightButton" then ns.Safe(Menu, self, self.key) else ns.Safe(Open, self.key) end
  end)
  list.rows[i] = r
  return r
end

-- Newest first within each group, whispers first, MAX_ROWS in all.
local function Entries()
  local groups, total = { {}, {}, {} }, 0
  for key, u in pairs(unread) do
    local conv = ns.convs[key]
    if conv then
      local g = groups[u.group]
      g[#g + 1] = { key = key, conv = conv, n = u.n, last = u.last }
      total = total + 1
    end
  end
  for _, g in ipairs(groups) do table.sort(g, function(a, b) return a.last > b.last end) end
  return groups, total
end

function FillList()
  local th = ns.Theme()
  local font = ns.FontPath()
  list.title:SetFont(font, 13, "")
  list.title:SetTextColor(H(th.text))
  list.totals:SetFont(font, 13, "")
  list.totals:SetText(Numbers())
  list.sep:SetColorTexture(unpack(th.sep))

  local groups, total = Entries()
  local used, heads, shown, y = 0, 0, 0, HEAD_H + 2
  local function line(text, color, size)
    heads = heads + 1
    local fs = list.heads[heads]
    if not fs then
      fs = Text(list, 10)
      list.heads[heads] = fs
    end
    fs:SetFont(font, size or 10, "")
    fs:SetTextColor(H(color or th.dim))
    fs:SetText(text)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", 12, -(y + 4))
    fs:Show()
    y = y + 18
  end

  for gi, g in ipairs(groups) do
    local head = false
    for _, e in ipairs(g) do
      if shown == MAX_ROWS then break end
      if not head then
        line(GROUPS[gi][1]:upper())
        head = true
      end
      shown, used = shown + 1, used + 1
      local r = Row(used)
      local cr, cg, cb = H(cfg[GROUPS[gi][2]])
      r.key = e.key
      r.name:SetFont(font, 12, "")
      r.name:SetText(e.conv.label)
      r.name:SetTextColor(cr, cg, cb)
      r.count:SetFont(font, 12, "")
      r.count:SetText(tostring(e.n))
      r.count:SetTextColor(cr, cg, cb)
      r.hl:SetColorTexture(unpack(th.activebg))
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 1, -y)
      r:Show()
      y = y + ROW_H
    end
  end
  if total == 0 then line("Nothing unread", th.dim, 11) end
  if total > shown then line("and " .. (total - shown) .. " more", th.dim, 11) end

  for i = used + 1, #list.rows do
    list.rows[i].key = nil
    list.rows[i]:Hide()
  end
  for i = heads + 1, #list.heads do list.heads[i]:Hide() end
  list:SetHeight(y + 6)
  list.box:Place()
end

local function BuildList()
  if list then return end
  list = CreateFrame("Frame", "BlizzcordBarList", UIParent)
  list:SetFrameStrata("FULLSCREEN")          -- over the bars, under right-click menus
  list:SetSize(LIST_W, 60)
  list:SetClampedToScreen(true)
  list:EnableMouse(true)
  list:Hide()
  list.box = ns.RoundBox(list, "win", "panel", "border")
  list.box:Wash(0.85)
  list.rows, list.heads = {}, {}
  list.title = Text(list, 13)
  list.title:SetPoint("TOPLEFT", 12, -8)
  list.title:SetText("Blizzcord")
  list.totals = Text(list, 13)
  list.totals:SetPoint("TOPRIGHT", -12, -8)
  list.totals:SetJustifyH("RIGHT")
  list.sep = list:CreateTexture(nil, "BORDER")
  list.sep:SetPoint("TOPLEFT", 1, -HEAD_H)
  list.sep:SetPoint("TOPRIGHT", -1, -HEAD_H)
  list.sep:SetHeight(1)
end

local function MenuShowing()
  local api = _G.Menu
  local mgr = api and api.GetManager and api.GetManager()
  return mgr and mgr.IsAnyMenuOpen and mgr:IsAnyMenuOpen() and true or false
end

local function ShowList(anchor)
  if not ns.W.win then return end
  BuildList()
  list.anchor, list.gone = anchor, 0
  list:ClearAllPoints()
  -- below a bar at the top of the screen, above one at the bottom
  local _, y = anchor:GetCenter()
  local high = y and y * anchor:GetEffectiveScale() > UIParent:GetHeight() * UIParent:GetEffectiveScale() / 2
  if high then
    list:SetPoint("TOP", anchor, "BOTTOM", 0, 0)
  else
    list:SetPoint("BOTTOM", anchor, "TOP", 0, 0)
  end
  GameTooltip:Hide()
  list:Show()
  FillList()
  ticker:Show()
end

local since = 0
ticker:SetScript("OnUpdate", function(_, dt)
  if list and list:IsShown() then
    if list.anchor and list.anchor.isMoving then     -- the entry is being dragged along its bar
      list:Hide()
    elseif list:IsMouseOver() or (list.anchor and list.anchor:IsMouseOver()) or MenuShowing() then
      list.gone = 0
    else
      list.gone = list.gone + dt
      if list.gone > LEAVE_AFTER then
        list:Hide()
        if not next(unread) then ticker:Hide() end
      end
    end
  end
  since = since + dt
  if since >= 0.2 then
    since = 0
    ns.Safe(Sweep)
  end
end)

-- ---------------------------------------------------------------------------
-- The entry itself
-- ---------------------------------------------------------------------------
local function Library()
  return _G.LibStub and LibStub("LibDataBroker-1.1", true)
end

-- Is there something to show the entry on? The library alone says little: many addons
-- carry it for their minimap buttons.
local BARS = { "Titan", "EllesmereUIDataBars", "ChocolateBar", "Bazooka" }
function ns.BarPresent()
  local lib = Library()
  if not (lib and data) then return false end
  local loaded = (_G.C_AddOns and C_AddOns.IsAddOnLoaded) or _G.IsAddOnLoaded
  if loaded then
    for _, name in ipairs(BARS) do
      if loaded(name) then return true end
    end
  end
  -- any other display asks to hear about new entries
  local events = lib.callbacks and rawget(lib.callbacks, "events")
  local who = events and rawget(events, "LibDataBroker_DataObjectCreated")
  return who ~= nil and next(who) ~= nil
end

local function Register()
  local lib = Library()
  if data or not lib then return end
  -- no `label`: some bars would put it in front of the text, which already says "Unread:"
  data = lib:NewDataObject("Blizzcord", {
    type = "data source",
    text = "Unread: " .. Numbers(),
    icon = ICON,
    OnClick = function(_, button)
      if button == "LeftButton" then ns.Safe(Open, NewestWhisper()) end
    end,
    OnEnter = function(anchor) ns.Safe(ShowList, anchor) end,
    OnLeave = function() end,          -- the list closes itself once the mouse is off both
  })
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")       -- every addon, and so every bar library, is loaded by now
ev:SetScript("OnEvent", function() ns.Safe(Register) end)
