-- Blizzcord / Reactions
-- Reactions travel as hidden addon messages, so nothing appears in chat and only
-- people running Blizzcord see them. The game carries those in guild, officer,
-- party, raid, instance, whisper, Battle.net and custom channels, but not in the
-- public channels, so reactions are only offered where they can arrive.
--
-- No two clients number a chat line the same way, so a message is named by who
-- wrote it, a fingerprint of its text and how long ago it arrived.

local _, ns = ...
local cfg = ns.cfg
local issecret = ns.issecret
local format, lower, concat = string.format, string.lower, table.concat

local PREFIX = "Blizzcord"
local MEDIA = "Interface\\AddOns\\Blizzcord\\media\\reactions"
local ME, THEM = "@", "&"          -- how you and a whisper partner are saved
local NEAR = 120                   -- seconds two clients' arrival times may differ
local MAX_NAMES = 40               -- per reaction on one message

-- Cell in media\reactions.tga (4 x 2 cells), and the name shown in tooltips.
local ICONS = {
  like = { 0, 0, "Thumbs up" }, dislike = { 1, 0, "Thumbs down" }, heart = { 2, 0, "Heart" },
  laugh = { 3, 0, "Laugh" }, wow = { 0, 1, "Wow" }, sad = { 1, 1, "Sad" }, add = { 2, 1, "React" },
}
ns.REACTIONS = { "like", "dislike", "heart", "laugh", "wow", "sad" }

local session = tostring(math.random(100000, 999999))    -- to know our own echo

-- Which chat a message came through, from its chat event.
local ROUTE = {
  GUILD = "GUILD", OFFICER = "OFFICER",
  PARTY = "PARTY", PARTY_LEADER = "PARTY", PARTY_GUIDE = "PARTY",
  RAID = "RAID", RAID_LEADER = "RAID", RAID_WARNING = "RAID",
  INSTANCE_CHAT = "INSTANCE_CHAT", INSTANCE_CHAT_LEADER = "INSTANCE_CHAT",
  WHISPER = "WHISPER", WHISPER_INFORM = "WHISPER",
  BN_WHISPER = "BN", BN_WHISPER_INFORM = "BN",
  CHANNEL = "CHANNEL",
}

function ns.ReactionName(id)
  return ICONS[id] and ICONS[id][3]
end

function ns.ReactionCoords(id)
  local c = ICONS[id]
  return MEDIA, c[1] * 0.25, (c[1] + 1) * 0.25, c[2] * 0.5, (c[2] + 1) * 0.5
end

function ns.ReactionIcon(id, size)
  local c = ICONS[id]
  return format("|T%s:%d:%d:0:0:256:128:%d:%d:%d:%d|t", MEDIA, size, size,
    c[1] * 64, (c[1] + 1) * 64, c[2] * 64, (c[2] + 1) * 64)
end

-- ---------------------------------------------------------------------------
-- Naming a message
-- ---------------------------------------------------------------------------
local function Fingerprint(body)
  local s = body:gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|A.-|a", "")
    :gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn.-:", ""):gsub("|r", ""):gsub("{.-}", "")
    :gsub("[%[%]%s]", "")
  s = lower(s)
  local h = 5381
  for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
  return format("%x", h)
end

local function Print(rec)
  if not rec.finger then rec.finger = Fingerprint(rec.body) end
  return rec.finger
end

-- A name as both sides can compare it.
local function Plain(name)
  if ns.IS_FOREVER then
    if ns.SEP ~= " " and ns.SEP ~= "" then name = name:gsub((ns.SEP:gsub("%W", "%%%0")), " ") end
    return lower((name:gsub("%-", " ")))
  end
  return lower(name:match("^([^-]+)") or name)
end

-- Forever may hand out only a first name on one side.
local function SameName(a, b)
  if type(a) ~= "string" or type(b) ~= "string" then return false end
  a, b = Plain(a), Plain(b)
  if a == b then return true end
  local fa, fb = a:match("^[^ ]+"), b:match("^[^ ]+")
  return fa == fb and (a == fa or b == fb)
end

-- ---------------------------------------------------------------------------
-- Saved reactions: BlizzcordHistory.reactions[chat][message] = "like:Ann,@;heart:Bo"
-- ---------------------------------------------------------------------------
local function MessageKey(rec, route)
  local who = ME
  if not rec.mine then
    who = (route == "WHISPER" or route == "BN") and THEM or Plain(rec.author)
  end
  return who .. ":" .. Print(rec) .. ":" .. tostring(rec.ts)
end

local function Parse(s)
  local t = {}
  for id, names in (s or ""):gmatch("(%a+):([^;]*)") do
    if ICONS[id] then
      t[id] = {}
      for name in names:gmatch("[^,]+") do t[id][#t[id] + 1] = name end
    end
  end
  return t
end

local function Pack(t)
  local out = {}
  for _, id in ipairs(ns.REACTIONS) do
    if t[id] and #t[id] > 0 then out[#out + 1] = id .. ":" .. concat(t[id], ",") end
  end
  return #out > 0 and concat(out, ";") or nil
end

local function Saved(convKey, create)
  local a = ns.Arch()
  if type(a.reactions) ~= "table" then a.reactions = {} end
  local t = a.reactions[convKey]
  if type(t) ~= "table" and create then t = {}; a.reactions[convKey] = t end
  return t
end

local function Change(rec, route, id, name, on)
  local store = Saved(rec.convKey, true)
  local key = MessageKey(rec, route)
  local t = Parse(store[key])
  local names = t[id] or {}
  local at
  for i, n in ipairs(names) do if n == name then at = i end end
  if on and not at and #names < MAX_NAMES then
    names[#names + 1] = name
  elseif not on and at then
    table.remove(names, at)
  else
    return false
  end
  t[id] = names
  store[key] = Pack(t)
  return true
end

local function Reactable(rec)
  return cfg.reactions and rec and rec.kind == "speech" and not rec.secret and not rec.from
    and type(rec.body) == "string" and not issecret(rec.body)
    and type(rec.author) == "string" and ROUTE[rec.etype] ~= nil
end

-- What to draw under a message: { { id, count, mine, names = {..} }, ... } or nil.
function ns.ReactionsOf(rec)
  if not Reactable(rec) then return nil end
  local store = Saved(rec.convKey)
  if not store or not next(store) then return nil end
  local s = store[MessageKey(rec, ROUTE[rec.etype])]
  if not s then return nil end
  local t, out = Parse(s), {}
  local conv = ns.convs[rec.convKey]
  for _, id in ipairs(ns.REACTIONS) do
    if t[id] and #t[id] > 0 then
      local mine, names = false, {}
      for _, n in ipairs(t[id]) do
        if n == ME then mine = true; names[#names + 1] = "You"
        elseif n == THEM then names[#names + 1] = conv and conv.label or "Them"
        else names[#names + 1] = n end
      end
      out[#out + 1] = { id = id, count = #names, mine = mine, names = names }
    end
  end
  return #out > 0 and out or nil
end

-- ---------------------------------------------------------------------------
-- Where a reaction can go
-- ---------------------------------------------------------------------------
local PUBLIC = {
  ["general"] = true, ["trade"] = true, ["localdefense"] = true, ["worlddefense"] = true,
  ["lookingforgroup"] = true, ["trade (services)"] = true, ["trade (local)"] = true,
  ["services"] = true, ["tradelocal"] = true, ["guildrecruitment"] = true, ["newcomerchat"] = true,
}

local function CustomChannel(conv)
  local name = conv.key:match("^ch:(.+)$")
  if not name or name:find("^community:") or PUBLIC[name] then return false end
  if _G.EnumerateServerChannels then
    for _, server in ipairs({ EnumerateServerChannels() }) do
      if type(server) == "string" and lower(server) == name then return false end
    end
  end
  return true
end

-- The friend's current WoW character connection, or the BattleTag behind one.
local function Friend(match)
  local api = _G.C_BattleNet
  if not (api and api.GetFriendAccountInfo and _G.BNGetNumFriends) then return end
  for i = 1, (BNGetNumFriends() or 0) do
    local info = api.GetFriendAccountInfo(i)
    local game = info and info.gameAccountInfo
    if game and type(info.battleTag) == "string" and match(info.battleTag, game) then return info.battleTag, game end
  end
end

local function GameAccount(tag)
  local _, game = Friend(function(t, g)
    return lower(t) == lower(tag) and g.isOnline and g.clientProgram == "WoW" and g.gameAccountID ~= nil
  end)
  return game and game.gameAccountID
end

-- route, target for sending a reaction to this message, or nil.
function ns.ReactRoute(rec)
  if not Reactable(rec) then return nil end
  local conv = ns.convs[rec.convKey]
  if not conv then return nil end
  local route = ROUTE[rec.etype]
  if route == "GUILD" or route == "OFFICER" then
    if IsInGuild and IsInGuild() then return route end
  elseif route == "PARTY" then
    if IsInGroup and IsInGroup(1) then return route end
  elseif route == "RAID" then
    if IsInRaid and IsInRaid(1) then return route end
  elseif route == "INSTANCE_CHAT" then
    if IsInGroup and IsInGroup(2) then return route end
  elseif route == "WHISPER" then
    if conv.isWhisper and conv.who and not conv.battleNet then return route, conv.who end
  elseif route == "BN" then
    local id = conv.battleTag and GameAccount(conv.battleTag)
    if id then return route, id end
  elseif route == "CHANNEL" then
    if conv.chIndex and not conv.unavailable and CustomChannel(conv) then return route, conv.chIndex end
  end
  return nil
end

-- ---------------------------------------------------------------------------
-- Sending
-- ---------------------------------------------------------------------------
local function Send(route, target, text)
  local ci = _G.C_ChatInfo
  if ci and ci.InChatMessagingLockdown and ci.InChatMessagingLockdown() then return false end
  local result
  if route == "BN" then
    local fn = (_G.C_BattleNet and C_BattleNet.SendGameData) or _G.BNSendGameData
    if not fn then return false end
    result = fn(target, PREFIX, text)
  else
    local fn = (ci and ci.SendAddonMessage) or _G.SendAddonMessage
    if not fn then return false end
    result = fn(PREFIX, text, route, target)
  end
  return result == nil or result == true or result == 0
end

local function Redraw(rec)
  if ns.OnReaction then ns.OnReaction(rec) end
end

-- Add your reaction, or take it back.
function ns.ToggleReaction(rec, id)
  local route, target = ns.ReactRoute(rec)
  if not route or not ICONS[id] then
    ns.Print("a reaction can't be sent for that message right now.")
    return
  end
  local on = true
  for _, r in ipairs(ns.ReactionsOf(rec) or {}) do
    if r.id == id and r.mine then on = false end
  end
  local whisper = route == "WHISPER" or route == "BN"
  local text = concat({
    "1", on and "+" or "-", id, tostring(math.max(0, time() - rec.ts)), Print(rec),
    rec.mine and "m" or "y", session, whisper and "" or rec.author,
  }, "\t")
  if not Send(route, target, text) then
    ns.Print("the game refused to send that reaction (it blocks them in some fights, and on trial or lapsed accounts).")
    return
  end
  if Change(rec, route, id, ME, on) then Redraw(rec) end
end

-- ---------------------------------------------------------------------------
-- Receiving
-- ---------------------------------------------------------------------------
-- The message a reaction is about: right chat, writer and text, closest in time.
local function Find(route, hash, when, chatOK, writerOK)
  local best, gap
  for _, conv in pairs(ns.convs) do
    if chatOK(conv) then
      local h = conv.history
      for i = #h, math.max(1, #h - 300), -1 do
        local rec = h[i]
        if rec.kind == "speech" and not rec.secret and ROUTE[rec.etype] == route and type(rec.body) == "string" then
          local d = math.abs(rec.ts - when)
          if d <= NEAR and (not gap or d < gap) and writerOK(rec) and Print(rec) == hash then best, gap = rec, d end
        end
      end
    end
  end
  return best
end

local function Receive(text, route, sender, chatOK)
  if not cfg.reactions then return end
  if type(text) ~= "string" or issecret(text) then return end
  local op, id, age, hash, whose, from, author = text:match("^1\t([%+%-])\t(%a+)\t(%d+)\t(%x+)\t([my])\t(%d+)\t(.*)$")
  if not op or not ICONS[id] or id == "add" or from == session then return end
  local whisper = route == "WHISPER" or route == "BN"
  local rec = Find(route, hash, time() - tonumber(age), chatOK, function(r)
    if whisper then
      if whose == "m" then return not r.mine end      -- their message
      return r.mine and true or false                  -- yours
    end
    if SameName(author, ns.myName) then return r.mine and true or false end
    return not r.mine and SameName(author, r.author)
  end)
  if not rec then return end
  local name = THEM
  if not whisper then
    name = sender
    if not ns.IS_FOREVER then name = name:match("^([^-]+)") or name end
    name = name:gsub("[,;:]", "")
  end
  if Change(rec, route, id, name, op == "+") then Redraw(rec) end
end

local function OnAddonMessage(prefix, text, channel, sender, _, _, localID)
  if prefix ~= PREFIX or issecret(channel) or issecret(sender) or type(sender) ~= "string" then return end
  if channel == "WHISPER" then
    Receive(text, channel, sender, function(c) return c.isWhisper and not c.battleNet and SameName(c.who, sender) end)
  elseif channel == "CHANNEL" then
    Receive(text, channel, sender, function(c) return c.chIndex == localID and not c.unavailable end)
  else
    Receive(text, channel, sender, function() return true end)
  end
end

local function OnBattleNet(prefix, text, _, gameAccountID)
  if prefix ~= PREFIX or issecret(gameAccountID) then return end
  local tag = Friend(function(_, g) return g.gameAccountID == gameAccountID end)
  if tag then
    Receive(text, "BN", "", function(c) return c.battleTag ~= nil and lower(c.battleTag) == lower(tag) end)
  end
end

local ear = CreateFrame("Frame")
pcall(ear.RegisterEvent, ear, "CHAT_MSG_ADDON")
pcall(ear.RegisterEvent, ear, "BN_CHAT_MSG_ADDON")
ear:SetScript("OnEvent", function(_, event, ...)
  if event == "CHAT_MSG_ADDON" then ns.Safe(OnAddonMessage, ...) else ns.Safe(OnBattleNet, ...) end
end)

do
  local register = (_G.C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or _G.RegisterAddonMessagePrefix
  if register then pcall(register, PREFIX) end
end
