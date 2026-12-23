-- Blizzcord / Broker
-- Unread whispers for LibDataBroker (LDB) displays such as Titan Panel, ChocolateBar or Bazooka.
-- The library isn't bundled: those addons bring it along. Without it, nothing here runs.

local _, ns = ...
local W = ns.W
local format = string.format

local MAX_NAMES = 15          -- how many people the tooltip lists

-- A whisper chat's `mention` counts what the other person wrote and you haven't seen (`unread`
-- also counts lines of your own). Muted and hidden whispers keep it at 0, as in the list.
local function Unread(c)
  return (c.isWhisper or c.key == "whisperx") and c.mention or 0
end

-- When they last wrote: a number that grows with every message.
local function LastFrom(c)
  for i = #c.history, 1, -1 do
    if not c.history[i].mine then return c.history[i].seq or 0 end
  end
  return 0
end

-- The whispers that are waiting, newest first.
local function Waiting()
  local list = {}
  for _, c in pairs(ns.convs) do
    if Unread(c) > 0 then list[#list + 1] = { conv = c, last = LastFrom(c) } end
  end
  table.sort(list, function(a, b)
    if a.last ~= b.last then return a.last > b.last end
    return a.conv.key < b.conv.key
  end)
  return list
end

local function Total()
  local n = 0
  for _, c in pairs(ns.convs) do n = n + Unread(c) end
  return n
end

local function Text(n)
  if n == 0 then return "No whispers" end
  return format("|cffffd100%d %s|r", n, n == 1 and "whisper" or "whispers")
end

local function Click(_, button)
  if button == "RightButton" then return ns.ToggleSettings() end
  if not W.win then return end
  local first = Waiting()[1]
  if W.minimized then ns.SetMinimized(false, true) end
  -- its own chat, not a feed that holds it: a whisper stays unread while it is read in a feed
  if first then ns.SetActive(first.conv.key) end
  ns.Wake()
end

local function Tooltip(tip)
  tip:AddLine("Blizzcord")
  local list = Waiting()
  if #list == 0 then tip:AddLine("No unread whispers", 0.7, 0.7, 0.7) end
  for i = 1, math.min(#list, MAX_NAMES) do
    local c = list[i].conv
    tip:AddDoubleLine(c.label, Unread(c), 1, 1, 1, 1, 0.82, 0.3)
  end
  if #list > MAX_NAMES then tip:AddLine(format("and %d more", #list - MAX_NAMES), 0.7, 0.7, 0.7) end
  tip:AddLine(" ")
  tip:AddLine(#list > 0 and "Click: open the newest" or "Click: show the window", 0.5, 0.8, 1)
  tip:AddLine("Right-click: settings", 0.5, 0.8, 1)
end

local ear = CreateFrame("Frame")
ear:RegisterEvent("PLAYER_LOGIN")          -- by now every addon that brings the library has loaded
ear:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_LOGIN")
  local ldb = _G.LibStub and _G.LibStub("LibDataBroker-1.1", true)
  if not ldb then return end
  local shown = 0
  local obj = ldb:NewDataObject("Blizzcord", {
    type = "data source",
    label = "Blizzcord",
    text = Text(shown),
    icon = "Interface\\AddOns\\Blizzcord\\media\\icon.tga",
    OnClick = function(...) ns.Safe(Click, ...) end,
    OnTooltipShow = function(tip) if tip and tip.AddLine then ns.Safe(Tooltip, tip) end end,
  })
  if not obj then return end               -- the name is taken

  -- Whispers are read, muted and closed in many places, so the count is looked at twice a
  -- second. The display hears about it only when it changes.
  local wait = 0
  self:SetScript("OnUpdate", function(_, dt)
    wait = wait + dt
    if wait < 0.5 then return end
    wait = 0
    local n = Total()
    if n ~= shown then
      shown = n
      obj.text = Text(n)
    end
  end)
end)
