-- Blizzcord / Presence
-- Is the person in a whisper chat online? The game only says for some people:
-- Battle.net friends, friends, guild members and group members. Beyond those, a
-- message just received means online, and "no player named ..." means offline.
-- Anyone else is unknown, and gets no dot rather than a guess.

local _, ns = ...
local issecret = ns.issecret
local lower = string.lower

local JUST_NOW, RECENT = 60, 300   -- seconds a received whisper counts

local listed, stale = {}, true     -- [name] = true / false, from the game's lists

-- A character name in one comparable form.
local function Key(name)
  if ns.IS_FOREVER then
    if ns.SEP ~= " " and ns.SEP ~= "" then name = name:gsub((ns.SEP:gsub("%W", "%%%0")), " ") end
    return lower((name:gsub("%-", " ")))
  end
  if not name:find("-", 1, true) then
    local realm = _G.GetNormalizedRealmName and GetNormalizedRealmName()
    if realm then name = name .. "-" .. realm end
  end
  return lower((name:gsub("%s", "")))
end

ns.NameKey = Key

local function Note(name, online)
  if type(name) ~= "string" or issecret(name) or name == "" or issecret(online) then return end
  local k = Key(name)
  listed[k] = listed[k] or (online and true or false)     -- any list saying online wins
end

local function EachBNetFriend(fn)
  local api = _G.C_BattleNet
  if not (api and api.GetFriendAccountInfo and _G.BNGetNumFriends) then return end
  for i = 1, (BNGetNumFriends() or 0) do
    local info = api.GetFriendAccountInfo(i)
    if info then fn(info, info.gameAccountInfo) end
  end
end

local function Rebuild()
  listed, stale = {}, false
  if GetNumGuildMembers and GetGuildRosterInfo then
    for i = 1, (GetNumGuildMembers() or 0) do
      local name, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
      Note(name, online)
    end
  end
  local friends = _G.C_FriendList
  if friends and friends.GetNumFriends and friends.GetFriendInfoByIndex then
    for i = 1, (friends.GetNumFriends() or 0) do
      local info = friends.GetFriendInfoByIndex(i)
      if info then Note(info.name, info.connected) end
    end
  end
  EachBNetFriend(function(_, game)
    if game and game.isOnline and game.clientProgram == "WoW" and type(game.characterName) == "string" then
      local realm = not ns.IS_FOREVER and type(game.realmName) == "string" and game.realmName:gsub("[%s%-]", "")
      Note(realm and realm ~= "" and (game.characterName .. "-" .. realm) or game.characterName, true)
    end
  end)
  if UnitExists and UnitIsConnected then
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do
      local unit = (raid and "raid" or "party") .. i
      if UnitExists(unit) then Note(ns.RealmName(unit) or (ns.UnitFull(unit)), UnitIsConnected(unit)) end
    end
  end
end

-- true = online, false = offline, nil = the game doesn't say.
function ns.Presence(conv)
  if not conv.isWhisper then return nil end
  if conv.battleNet then
    local online
    if conv.battleTag then
      EachBNetFriend(function(info, game)
        if type(info.battleTag) == "string" and lower(info.battleTag) == lower(conv.battleTag) then
          online = (game and game.isOnline) and true or false
        end
      end)
    end
    return online
  end
  if not conv.who then return nil end
  local age = conv.heardAt and (GetTime() - conv.heardAt)
  if age and age < JUST_NOW then return true end
  if stale then Rebuild() end
  local online = listed[Key(conv.who)]
  if online ~= nil then return online end
  if conv.notFound then return false end
  if age and age < RECENT then return true end
  return nil
end

local function HasWhispers()
  for _, c in pairs(ns.convs) do
    if c.isWhisper then return true end
  end
  return false
end

local function Changed()
  stale = true
  if HasWhispers() and ns.MarkRailDirty then ns.MarkRailDirty() end
end

-- "No player named 'X' is currently playing."
local notFound
local function OnSystem(text)
  if type(text) ~= "string" or issecret(text) then return end
  if not notFound then
    local template = _G.ERR_CHAT_PLAYER_NOT_FOUND_S or "No player named '%s' is currently playing."
    notFound = "^" .. template:gsub("%p", "%%%0"):gsub("%%%%s", "(.+)") .. "$"
  end
  local name = text:match(notFound)
  if not name then return end
  for _, c in pairs(ns.convs) do
    if c.isWhisper and not c.battleNet and c.who and Key(c.who) == Key(name) then
      c.notFound, c.heardAt = true, nil
      Changed()
    end
  end
end

local ear = CreateFrame("Frame")
for _, event in ipairs({ "GUILD_ROSTER_UPDATE", "FRIENDLIST_UPDATE", "GROUP_ROSTER_UPDATE", "UNIT_CONNECTION",
    "BN_CONNECTED", "BN_DISCONNECTED", "BN_FRIEND_INFO_CHANGED", "BN_FRIEND_ACCOUNT_ONLINE",
    "BN_FRIEND_ACCOUNT_OFFLINE", "CHAT_MSG_SYSTEM" }) do
  pcall(ear.RegisterEvent, ear, event)
end
ear:SetScript("OnEvent", function(_, event, text)
  if event == "CHAT_MSG_SYSTEM" then ns.Safe(OnSystem, text) else ns.Safe(Changed) end
end)

-- Recent messages age out, and the guild roster only updates when asked.
local waited = 0
ear:SetScript("OnUpdate", function(_, dt)
  waited = waited + dt
  if waited < 15 then return end
  waited = 0
  if HasWhispers() then
    if ns.RequestRoster then ns.Safe(ns.RequestRoster) end
    ns.Safe(Changed)
  end
end)
