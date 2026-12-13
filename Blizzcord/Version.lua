-- Version check. An addon cannot look anything up on the internet, so Blizzcord does what other
-- addons do: copies of it tell each other their version over the addon channel (guild, group),
-- which is invisible in chat. When one of them is newer than yours, you get one line.
--
--   * at login (and when you join a group) your version is sent to your guild or group
--   * a copy that hears an older version answers with its own, after a short random wait and only
--     if nobody else already did, so a whole guild does not answer at once
--   * the newest version heard is saved, so the notice also comes at the next login, until you
--     update; nothing is shown when you are up to date
-- It is always on: there is no setting for it.
local _, ns = ...
local cfg = ns.cfg
local format = string.format

local PREFIX = "Blizzcord"             -- the same prefix as reactions; messages of this kind start with "V"
local told = false                      -- one notice per session
local lastSent, lastAnswer = {}, {}

-- "1.10.2" -> 1, 10, 2; compared one number at a time
local function Parts(v)
  local t = {}
  for n in tostring(v or ""):gmatch("%d+") do t[#t + 1] = tonumber(n) end
  return t
end

-- true when a is newer than b
function ns.VersionNewer(a, b)
  local x, y = Parts(a), Parts(b)
  if #x == 0 then return false end
  for i = 1, math.max(#x, #y) do
    local p, q = x[i] or 0, y[i] or 0
    if p ~= q then return p > q end
  end
  return false
end

-- one gold line after the addon name
local function Say(v)
  ns.Print("|cffffd100" .. format("A newer version (%s) is available on CurseForge. You are using %s.", v, ns.VERSION) .. "|r")
end

local function Notice(v)
  if told then return end
  told = true
  Say(v)
end

-- A version number came in, from someone else or from an earlier session.
local function Heard(v)
  if not ns.VersionNewer(v, ns.VERSION) then return end
  if ns.VersionNewer(v, cfg.latestSeen or "") then ns.Set("latestSeen", v) end
  Notice(cfg.latestSeen or v)
end

-- ---------------------------------------------------------------------------
-- Sending
-- ---------------------------------------------------------------------------
local function Send(route)
  local ci = _G.C_ChatInfo
  if ci and ci.InChatMessagingLockdown and ci.InChatMessagingLockdown() then return end
  local fn = (ci and ci.SendAddonMessage) or _G.SendAddonMessage
  if fn then pcall(fn, PREFIX, "V\t" .. ns.VERSION, route) end
end

-- The channels that have people in them right now.
local function Routes()
  local list = {}
  if _G.IsInGuild and IsInGuild() then list[#list + 1] = "GUILD" end
  if _G.IsInGroup and IsInGroup(2) then
    list[#list + 1] = "INSTANCE_CHAT"
  elseif _G.IsInRaid and IsInRaid() then
    list[#list + 1] = "RAID"
  elseif _G.IsInGroup and IsInGroup() then
    list[#list + 1] = "PARTY"
  end
  return list
end

local function Announce(routes, gap)
  local now = time()
  for _, route in ipairs(routes or Routes()) do
    if not lastSent[route] or now - lastSent[route] >= (gap or 60) then
      lastSent[route] = now
      Send(route)
    end
  end
end

-- ---------------------------------------------------------------------------
-- Receiving
-- ---------------------------------------------------------------------------
local function OnAddonMessage(prefix, text, channel, sender)
  if prefix ~= PREFIX or type(text) ~= "string" or type(channel) ~= "string" then return end
  if ns.issecret and (ns.issecret(text) or ns.issecret(channel)) then return end
  local v = text:match("^V\t(%d+[%.%d]*)$")
  if not v or #v > 15 then return end
  Heard(v)
  if channel ~= "GUILD" and channel ~= "PARTY" and channel ~= "RAID" and channel ~= "INSTANCE_CHAT" then return end
  if ns.VersionNewer(ns.VERSION, v) then
    -- they are behind: answer once in a while, unless someone else gets there first
    local now = time()
    if lastAnswer[channel] and now - lastAnswer[channel] < 600 then return end
    lastAnswer[channel] = now
    local mark = lastSent[channel]
    if _G.C_Timer and C_Timer.After then
      C_Timer.After(1 + math.random() * 7, function()
        if lastSent[channel] == mark then ns.Safe(Announce, { channel }, 0) end
      end)
    end
  elseif ns.VersionNewer(v, ns.VERSION) or v == ns.VERSION then
    lastSent[channel] = time()          -- someone already told this channel; stay quiet
  end
end

local ear = CreateFrame("Frame")
pcall(ear.RegisterEvent, ear, "CHAT_MSG_ADDON")
pcall(ear.RegisterEvent, ear, "PLAYER_LOGIN")
pcall(ear.RegisterEvent, ear, "GROUP_ROSTER_UPDATE")
local size = 0
ear:SetScript("OnEvent", function(_, event, ...)
  if event == "CHAT_MSG_ADDON" then
    ns.Safe(OnAddonMessage, ...)
  elseif event == "GROUP_ROSTER_UPDATE" then
    local n = _G.GetNumGroupMembers and GetNumGroupMembers() or 0
    if n > size and n > 1 and _G.C_Timer and C_Timer.After then
      C_Timer.After(3, function() ns.Safe(Announce, nil, 120) end)
    end
    size = n
  elseif event == "PLAYER_LOGIN" then
    do
      local register = (_G.C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or _G.RegisterAddonMessagePrefix
      if register then pcall(register, PREFIX) end
    end
    -- what was heard in earlier sessions counts straight away
    if cfg.latestSeen then
      if ns.VersionNewer(cfg.latestSeen, ns.VERSION) then
        if _G.C_Timer and C_Timer.After then
          C_Timer.After(3, function() ns.Safe(Heard, cfg.latestSeen) end)
        end
      else
        ns.Set("latestSeen", nil)        -- updated since: forget it
      end
    end
    if _G.C_Timer and C_Timer.After then
      C_Timer.After(12, function() ns.Safe(Announce) end)
    end
  end
end)

-- /blizzcord version
function ns.PrintVersion()
  local latest = cfg.latestSeen
  if latest and ns.VersionNewer(latest, ns.VERSION) then
    Say(latest)
  else
    ns.Print(format("you have %s, the newest this character has heard of.", ns.VERSION))
  end
end
