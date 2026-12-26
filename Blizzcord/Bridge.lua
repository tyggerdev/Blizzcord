-- Blizzcord / Bridge
-- Blizzard's chat frames stay alive (hidden) and keep formatting every message.
-- We post-hook their AddMessage (hooksecurefunc, never a replacement: the hook
-- wrapper reads as secure, so Blizzard's own tail code keeps running untainted)
-- and copy each finished line into our own conversation history.
--
-- Rules this file follows (learned from the EllesmereUIChat engine, which hit
-- the same taint problems on this client):
--   * no hooks on FCF_* functions, no fields written onto Blizzard frames
--   * only permanent, open chat frames are hooked (temporary whisper windows
--     are seeded inside Blizzard's own copy loop; hooking them taints it)
--   * secret strings (encounters / M+ / PvP lockdown) pass through whole: no
--     concatenation, gsub, find, or comparison on them; they render as one line
--   * every comparison on a possibly-secret value is gated by issecretvalue

local _, ns = ...
local issecret = ns.issecret
local format, lower = string.format, string.lower

ns.convs = {}
ns.myName = nil
ns.myNameLower = nil
ns.myClass = nil

local MAX_HISTORY = 300
local TRIM_SLACK = 20
local whisperSeq = 0

-- ---------------------------------------------------------------------------
-- Conversations
-- ---------------------------------------------------------------------------
ns.GROUP_ORDER = { "Channels", "Social", "Whispers", "Feeds" }

-- Group chats can be closed, like whispers.
ns.GROUP_CHATS = { party = true, raid = true, instance = true }

local TEMPLATES = {
  say     = { label = "Say",            tag = "S", group = "Social",   order = 9,  topic = "Nearby players",           ctype = "SAY" },
  guild   = { label = "Guild",          tag = "G", group = "Social",   order = 10, topic = "Guild chat",               ctype = "GUILD" },
  officer = { label = "Officers",       tag = "O", group = "Social",   order = 11, topic = "Officer chat",             ctype = "OFFICER" },
  party   = { label = "Party",          tag = "P", group = "Social",   order = 12, topic = "Party chat",               ctype = "PARTY" },
  raid    = { label = "Raid",           tag = "R", group = "Social",   order = 13, topic = "Raid chat",                ctype = "RAID" },
  instance = { label = "Instance",      tag = "I", group = "Social",   order = 14, topic = "Instance group chat",      ctype = "INSTANCE_CHAT" },
  chx     = { label = "Channels",       tag = "#", group = "Channels", order = 90, topic = "Chat channels",            ctype = "CHANNEL" },
  whisperx = { label = "Whispers",      tag = "@", group = "Whispers", order = 1,  topic = "Whispers",                 ctype = "WHISPER" },
  loot    = { label = "Loot & rewards", tag = "$", group = "Feeds",    order = 10, topic = "Loot, money, XP and reputation", ctype = "LOOT", feed = true },
  system  = { label = "System",         tag = "!", group = "Feeds",    order = 12, topic = "System messages",          ctype = "SYSTEM", feed = true },
  -- mentions and watch hold copies (the message stays where it was said too)
  mentions = { label = "Mentions",      tag = "*", group = "Feeds",    order = 5,  topic = "Messages with your name",  ctype = "SYSTEM", color = { 1, 0.82, 0.3 }, feed = true },
  watch   = { label = "Watch",          tag = "?", group = "Feeds",    order = 6,  topic = "Your alert words, from public chat", ctype = "SYSTEM", color = { 0.45, 0.8, 1 }, feed = true },
  boss    = { label = "Boss & warnings", tag = "B", group = "Feeds",   order = 7,  topic = "Boss messages and raid warnings", ctype = "RAID_WARNING", feed = true },
  rolls   = { label = "Loot rolls",     tag = "%", group = "Feeds",    order = 11, topic = "Need, greed and pass rolls, and who won", ctype = "LOOT", feed = true },
  quests  = { label = "Quests",         tag = "Q", group = "Feeds",    order = 9,  topic = "Quests accepted, progress and completed", ctype = "SYSTEM", color = { 0.55, 0.85, 0.35 }, feed = true },
  auction = { label = "Auction house",  tag = "A", group = "Feeds",    order = 13, topic = "Auction house notices",    ctype = "SYSTEM", color = { 0.95, 0.75, 0.3 }, feed = true },
  -- Messages switched to "Hide" land here: never listed, but still saved to the history.
  hidden  = { label = "Hidden",         tag = "-", group = "Hidden",   order = 99, topic = "Hidden messages",          ctype = "SYSTEM", feed = true },
}

-- ---------------------------------------------------------------------------
-- Feed rules: where the noisier message types go (Settings > Feeds).
-- The first option of each rule is its default.
-- ---------------------------------------------------------------------------
local SAY, SYS, HIDE = { "Say", "say" }, { "System", "system" }, { "Hide", "hidden" }
local LOOT = { "Loot", "loot" }

ns.FEED_RULES = {
  { id = "npc", label = "NPC chatter", options = { SAY, SYS, HIDE },
    tip = "What NPCs say, yell, emote and whisper.",
    events = { "MONSTER_SAY", "MONSTER_YELL", "MONSTER_EMOTE", "MONSTER_WHISPER", "MONSTER_PARTY" } },
  { id = "xp", label = "XP, honor, rep", options = { LOOT, SYS, HIDE },
    tip = "Experience, honor and reputation gains.",
    events = { "COMBAT_XP_GAIN", "COMBAT_HONOR_GAIN", "COMBAT_FACTION_CHANGE" } },
  { id = "achieve", label = "Achievements", options = { SYS, LOOT, HIDE },
    tip = "Achievements other players earn. Guild achievements stay in Guild.",
    events = { "ACHIEVEMENT" } },
  { id = "guildloot", label = "Guild loot", options = { { "Guild", "guild" }, SYS, HIDE },
    tip = "Announcements of items looted by guild members.",
    events = { "GUILD_ITEM_LOOTED" } },
  { id = "afk", label = "AFK replies", options = { { "Whisper", "whisper" }, SYS },
    tip = "Away / busy auto-replies when you whisper someone.",
    events = { "AFK", "DND" } },
  { id = "online", label = "Online / offline", options = { SYS, HIDE },
    tip = "Friends and guild members coming online or going offline.",
    events = { "BN_INLINE_TOAST_ALERT", "BN_INLINE_TOAST_BROADCAST", "BN_INLINE_TOAST_BROADCAST_INFORM" } },
  { id = "notices", label = "Channel notices", options = { SYS, HIDE },
    tip = "Joining, leaving and moderation notices for chat channels.",
    events = { "CHANNEL_NOTICE", "CHANNEL_NOTICE_USER", "CHANNEL_JOIN", "CHANNEL_LEAVE" } },
  { id = "boss", label = "Boss / battle", options = { { "Boss", "boss" }, SYS, HIDE },
    tip = "Boss emotes and whispers, battleground announcements. Boss also gets a copy of raid warnings.",
    events = { "RAID_BOSS_EMOTE", "RAID_BOSS_WHISPER", "BG_SYSTEM_NEUTRAL", "BG_SYSTEM_ALLIANCE", "BG_SYSTEM_HORDE" } },
  { id = "rolls", label = "Loot rolls", options = { { "Rolls", "rolls" }, LOOT, SYS, HIDE },
    tip = "Need, greed and pass rolls, and who won the item.", events = {} },
  { id = "quests", label = "Quests", options = { { "Quests", "quests" }, SYS, HIDE },
    tip = "Quests you accept, make progress on, finish or fail.", events = {} },
  { id = "auction", label = "Auction house", options = { { "Auction", "auction" }, SYS, HIDE },
    tip = "Auctions created, sold, won or outbid, and bids placed.", events = {} },
  { id = "addons", label = "Addon text", options = { SYS, HIDE },
    tip = "Text printed by addons and by commands such as /played.", events = {} },
}

local ruleByEvent, ruleByID = {}, {}
for _, rule in ipairs(ns.FEED_RULES) do
  ruleByID[rule.id] = rule
  for _, e in ipairs(rule.events) do ruleByEvent[e] = rule end
end

function ns.FeedTarget(id)
  local rule = ruleByID[id]
  local chosen = ns.cfg.feeds[id]
  for _, opt in ipairs(rule.options) do
    if opt[2] == chosen then return chosen end
  end
  return rule.options[1][2]
end

-- The game's own wording for a kind of notice (a list of global strings, e.g. "%s won: %s"),
-- turned into patterns, so it still matches in every language.
local function Patterns(names)
  local out = {}
  for _, name in ipairs(names) do
    local tpl = _G[name]
    if type(tpl) == "string" then
      local p = tpl:gsub("%%%d?%$?[sd]", "\001"):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("\001", ".-")
      out[#out + 1] = "^" .. p .. "$"
    end
  end
  return out
end

local function Matches(list, msg)
  for _, p in ipairs(list) do
    if msg:find(p) then return true end
  end
  return false
end

local rollPatterns, auctionPatterns
local function IsRollNotice(msg)
  rollPatterns = rollPatterns or Patterns({
    "LOOT_ROLL_ROLLED_NEED", "LOOT_ROLL_ROLLED_NEED_ROLE_BONUS", "LOOT_ROLL_ROLLED_GREED", "LOOT_ROLL_ROLLED_DE",
    "LOOT_ROLL_ROLLED_TRANSMOG", "LOOT_ROLL_NEED", "LOOT_ROLL_NEED_SELF", "LOOT_ROLL_GREED", "LOOT_ROLL_GREED_SELF",
    "LOOT_ROLL_DISENCHANT", "LOOT_ROLL_DISENCHANT_SELF", "LOOT_ROLL_TRANSMOG", "LOOT_ROLL_TRANSMOG_SELF",
    "LOOT_ROLL_PASSED", "LOOT_ROLL_PASSED_AUTO", "LOOT_ROLL_PASSED_AUTO_FEMALE", "LOOT_ROLL_PASSED_SELF",
    "LOOT_ROLL_PASSED_SELF_AUTO", "LOOT_ROLL_WON", "LOOT_ROLL_YOU_WON", "LOOT_ROLL_ALL_PASSED" })
  return Matches(rollPatterns, msg)
end

-- Quests accepted, progressed, completed or failed, in the game's own wording.
local questPatterns
local function IsQuestNotice(msg)
  questPatterns = questPatterns or Patterns({
    "ERR_QUEST_ACCEPTED_S", "ERR_QUEST_COMPLETE_S", "ERR_QUEST_FAILED_S", "ERR_QUEST_FAILED_TIMER_S",
    "ERR_QUEST_OBJECTIVE_COMPLETE_S", "ERR_QUEST_ADD_KILL_SUB_S", "ERR_QUEST_ADD_ITEM_SUB_S",
    "ERR_QUEST_ADD_FOUND_SUB_S", "ERR_QUEST_ADD_PLAYER_KILL_SUB_S" })
  return Matches(questPatterns, msg)
end

local function IsAuctionNotice(msg)
  auctionPatterns = auctionPatterns or Patterns({
    "ERR_AUCTION_STARTED", "ERR_AUCTION_REMOVED", "ERR_AUCTION_BID_PLACED", "ERR_AUCTION_WON_S",
    "ERR_AUCTION_SOLD_S", "ERR_AUCTION_OUTBID_S", "ERR_AUCTION_EXPIRED_S", "ERR_AUCTION_REMOVED_S" })
  return Matches(auctionPatterns, msg)
end

-- "X has come online." / "X has gone offline." arrive as plain system messages.
local onlinePatterns
local function IsOnlineNotice(msg)
  if not onlinePatterns then
    onlinePatterns = {}
    for _, name in ipairs({ "ERR_FRIEND_ONLINE_SS", "ERR_FRIEND_OFFLINE_S" }) do
      local tpl = _G[name]
      if type(tpl) == "string" then
        local p = tpl:gsub("%%%d?%$?s", "\001"):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("\001", ".-")
        onlinePatterns[#onlinePatterns + 1] = "^" .. p .. "$"
      end
    end
  end
  for _, p in ipairs(onlinePatterns) do
    if msg:find(p) then return true end
  end
  return false
end

-- With the game's chat timestamps on, Blizzard puts the time at the front of each line.
-- We draw our own time, so take theirs off.
local function StripStamp(msg)
  local cv = GetCVar and GetCVar("showTimestamps")
  if not cv or cv == "none" then return msg end
  local rest = msg:match("^%d%d?:%d%d(.*)$")
  if not rest then return msg end
  rest = rest:gsub("^:%d%d", ""):gsub("^%s*[AP]M", "")
  return (rest:gsub("^%s+", ""))
end

local function TypeColor(ctype)
  local info = _G.ChatTypeInfo and _G.ChatTypeInfo[ctype]
  if info then return { info.r or 1, info.g or 1, info.b or 1 } end
  return { 1, 1, 1 }
end

-- A chat's color in the list and on its tags, when it isn't the game's: one picked for that
-- chat (right-click it in the list), else a custom theme's guild color. nil otherwise.
local function Chosen(key)
  local hex = ns.cfg.chatColors[key] or (key == "guild" and ns.Theme().guild)
  if hex then return { ns.Hex2RGB(hex) } end
end

-- `base` is the game's color, kept so a picked one can be taken off again.
local function PaintConv(c)
  c.color = Chosen(c.key) or c.base
end

-- for a change of theme or of a chat's color
function ns.PaintConvs()
  for _, c in pairs(ns.convs) do PaintConv(c) end
  if ns.TopDrawerDirty then ns.TopDrawerDirty() end
  if ns.SecondDirty then ns.SecondDirty() end
end

local function NewConv(key, def)
  local c = {
    key = key, label = def.label, tag = def.tag, group = def.group, order = def.order or 50,
    topic = def.topic, feed = def.feed, base = def.color or TypeColor(def.ctype or "SAY"),
    unread = 0, mention = 0, history = {}, ctype = def.ctype,
    isWhisper = def.isWhisper, who = def.who, battleNet = def.battleNet, battleTag = def.battleTag,
  }
  PaintConv(c)
  ns.convs[key] = c
  if ns.GROUP_CHATS[key] and ns.SetShut then ns.SetShut(key, false) end    -- someone spoke: open again
  if ns.ArchiveLoad then ns.ArchiveLoad(c) end     -- saved history comes back with the conversation
  if ns.OnConvListChanged then ns.OnConvListChanged() end
  return c
end

function ns.EnsureConv(key)
  local c = ns.convs[key]
  if c then return c end
  local t = TEMPLATES[key]
  if not t then return nil end
  return NewConv(key, t)
end

-- Numbered world / custom channel ("1. General", "2. Trade", ...)
-- "Trade - City" / "General - Stormwind" -> "Trade" / "General". The full name goes in the tooltip.
function ns.ShortChannelName(name)
  if type(name) ~= "string" then return name end
  return name:match("^(.-) %- ") or name
end

-- The game's channel list and its chat events spell two channels differently ("Services" /
-- "Trade (Services)", "TradeLocal" / "Trade (Local)"). Each pair is one channel, keyed by the
-- long form (which is what the saved history already uses).
local ALIAS = { services = "Trade (Services)", tradelocal = "Trade (Local)" }
local LABEL = { ["trade (services)"] = "Services", ["trade (local)"] = "TradeLocal" }

-- What the list shows. Only the label changes, never the key.
function ns.ChannelLabel(name)
  return LABEL[lower(name)] or name
end

function ns.CanonKey(key)
  local name = key:match("^ch:(.+)$")
  local long = name and ALIAS[name]
  return long and ("ch:" .. lower(long)) or key
end

-- Keyed by the channel's name without the zone ("ch:trade"), not its number, so a channel that
-- drops out (Trade outside a city) keeps its entry, its history and its selection.
function ns.ChannelConv(index, baseName, r, g, b)
  local key, short, full
  if type(baseName) == "string" and baseName:find("^Community:") then
    -- a community stream: the game's name for it is an ID, ask for the readable one
    local resolve = (_G.ChatFrameUtil and _G.ChatFrameUtil.ResolveChannelName) or _G.ChatFrame_ResolveChannelName
    local ok, readable = false, nil
    if resolve then ok, readable = pcall(resolve, baseName) end
    key = "ch:" .. lower(baseName)
    short = (ok and type(readable) == "string" and readable ~= "" and readable) or "Community"
    full = short
  else
    local name = ns.ShortChannelName(baseName) or ("Channel " .. index)
    local long = ALIAS[lower(name)]
    name = long or name
    key = "ch:" .. lower(name)
    short = ns.ChannelLabel(name)
    full = long or baseName or name
  end
  local c = ns.convs[key]
  local topic = index .. ". " .. full
  if c then
    local changed = c.unavailable or c.chIndex ~= index or c.label ~= short
    c.unavailable = nil
    c.chIndex = index
    c.tag = tostring(index)
    c.order = 20 + index
    c.label = short
    c.topic = topic
    c.ctype = "CHANNEL" .. index
    if r then c.base = { r, g, b }; PaintConv(c) end
    if changed and ns.OnConvListChanged then ns.OnConvListChanged() end
    return c
  end
  c = NewConv(key, {
    label = short, tag = tostring(index), group = "Channels", order = 20 + index,
    topic = topic,
    color = (r and { r, g, b }) or TypeColor("CHANNEL" .. index),
    ctype = "CHANNEL" .. index,
  })
  c.chIndex = index
  return c
end

-- A channel we remember but are not in right now (greyed out, still selectable/selected).
function ns.ChannelPlaceholder(key, label, idx)
  local c = ns.convs[key]
  if c then return c end
  if not label then
    label = (key:match("^ch:(.+)$") or key):gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end)
  end
  c = NewConv(key, {
    label = ns.ChannelLabel(label), tag = idx and tostring(idx) or "#", group = "Channels", order = 20 + (idx or 70),
    topic = label .. " (not joined)", color = TypeColor("CHANNEL"), ctype = "CHANNEL",
  })
  c.unavailable = true
  return c
end

-- ---------------------------------------------------------------------------
-- Leaving a channel
-- ---------------------------------------------------------------------------
-- /leave, the game's Channels window and our own menu all call LeaveChannelByName. What
-- was asked for is noted, and goes once it has left the game's channel list. A channel
-- that only drops out (Trade outside a city) was never asked for, so it stays, greyed.
local leaving = {}                  -- [conversation key] = when you asked
local ASK_LASTS = 10                -- seconds for the game to act on it

-- Take a channel out of the list, the open view and every feed. Its saved text is kept.
function ns.ForgetChannel(key)
  leaving[key] = nil
  local c = ns.convs[key]
  if not c then return end
  -- its number goes to another channel sooner or later: forget that you were aiming there
  if c.chIndex and not c.unavailable and ns.SendDropTarget then ns.SendDropTarget("CHANNEL:" .. c.chIndex) end
  if ns.lastSent and ns.lastSent.key == key then ns.lastSent = nil end
  local pending = ns.W.pendingSel
  for i = pending and #pending.keys or 0, 1, -1 do
    if ns.CanonKey(pending.keys[i]) == key then table.remove(pending.keys, i) end
  end
  if ns.DropFromFeeds then ns.DropFromFeeds(key) end
  ns.convs[key] = nil
  if ns.OnConvListChanged then ns.OnConvListChanged() end
  if ns.OnConvClosed then ns.OnConvClosed(key) end
  if ns.RefreshSettings then ns.RefreshSettings() end
end

-- `joined` = the keys of the channels the game lists now
local function ForgetLeft(joined)
  local now, gone = GetTime(), {}
  for key, at in pairs(leaving) do
    if now - at > ASK_LASTS then
      leaving[key] = nil
    elseif not joined[key] then
      gone[#gone + 1] = key
    end
  end
  for _, key in ipairs(gone) do ns.ForgetChannel(key) end
end

-- `what` is whatever the game was given: a channel's number or its name.
function ns.LeaveAsked(what)
  if issecret(what) or (type(what) ~= "string" and type(what) ~= "number") then return end
  local n = tonumber(what)
  local name = not n and lower(ns.ShortChannelName(what)) or nil
  local long = name and ALIAS[name] and lower(ALIAS[name]) or name
  local found = false
  for key, c in pairs(ns.convs) do
    local own = key:match("^ch:(.+)$")
    local match
    if own and n then
      match = c.chIndex == n and not c.unavailable
    elseif own then
      match = own == long or own == lower(what) or lower(c.label) == name
    end
    if match then leaving[key], found = GetTime(), true end
  end
  -- the channel events normally bring this about; look again in case none arrives
  if found then
    for _, wait in ipairs({ 1, 3 }) do C_Timer.After(wait, function() ns.Safe(ns.EnsureBaseline) end) end
  end
end

-- From our own right-click menu: the same request /leave makes.
function ns.CanLeave(key)
  local c = ns.convs[key]
  if not (c and c.chIndex and not c.unavailable and _G.LeaveChannelByName and GetChannelName) then return false end
  return key:find("^ch:") ~= nil and not key:find("^ch:community:")
end

function ns.LeaveChannel(key)
  if not ns.CanLeave(key) then return end
  local id, name = GetChannelName(ns.convs[key].chIndex)
  if type(id) == "number" and id > 0 and type(name) == "string" and not issecret(name) then
    LeaveChannelByName(ns.ShortChannelName(name))
  end
end

if hooksecurefunc and _G.LeaveChannelByName then
  hooksecurefunc("LeaveChannelByName", function(what) ns.Safe(ns.LeaveAsked, what) end)
end

function ns.WhisperConv(who)
  local key = "w:" .. lower(who)
  local c = ns.convs[key]
  if c then return c end
  whisperSeq = whisperSeq + 1
  local short = ns.IS_FOREVER and who or (who:match("^([^-]+)") or who)
  return NewConv(key, {
    label = short, tag = "@", group = "Whispers", order = 100 + whisperSeq,
    topic = "Whisper with " .. who, ctype = "WHISPER", isWhisper = true, who = who,
  })
end

-- ---------------------------------------------------------------------------
-- Battle.net friends. The game shows their names as codes ("|Ks5|k") that mean
-- someone else after the next login, so a chat is remembered by BattleTag and the
-- current code is looked up whenever it is needed.
-- ---------------------------------------------------------------------------
local function Text(v)
  return type(v) == "string" and not issecret(v) and v ~= "" and v or nil
end

local function ShortTag(tag)
  return tag:match("^[^#]+") or tag
end

local function EachFriend(fn)
  local api = _G.C_BattleNet
  if not (api and api.GetFriendAccountInfo and _G.BNGetNumFriends) then return end
  for i = 1, (BNGetNumFriends() or 0) do
    local info = api.GetFriendAccountInfo(i)
    if info then
      local tag, name = Text(info.battleTag), Text(info.accountName)
      if tag and name and fn(tag, name) then return end
    end
  end
end

-- This session's name for a BattleTag, or nil.
function ns.BNetName(tag)
  local found
  if tag then
    EachFriend(function(t, name) if lower(t) == lower(tag) then found = name return true end end)
  end
  return found
end

-- The BattleTag behind one of this session's names, or nil.
function ns.BNetTag(name)
  local found
  if name then
    EachFriend(function(t, n) if n == name then found = t return true end end)
  end
  return found
end

-- BattleTag and current name of the other side of a Battle.net chat event.
local function BNetByID(id)
  local api = _G.C_BattleNet
  if not (id and api and api.GetAccountInfoByID) then return nil end
  local ok, info = pcall(api.GetAccountInfoByID, id)
  if not ok or not info then return nil end
  return Text(info.battleTag), Text(info.accountName)
end

-- A line as it can safely be saved: name codes become the BattleTag's name, and
-- Battle.net links (they point at this session only) become plain text.
function ns.StableText(s)
  if type(s) ~= "string" or not (s:find("|K", 1, true) or s:find("|HBNplayer", 1, true)) then return s end
  s = s:gsub("|HBNplayer.-|h(.-)|h", "%1")
  local names
  return (s:gsub("|K%a+%d+|k", function(code)
    if not names then
      names = {}
      EachFriend(function(tag, name) names[name] = ShortTag(tag) end)
    end
    return names[code] or "Battle.net friend"
  end))
end

function ns.BNetConv(tag, name)
  local key = "w:bn:" .. lower(tag)
  local c = ns.convs[key]
  name = name or ns.BNetName(tag)
  if c then
    if name and name ~= c.who then
      c.who, c.label, c.topic = name, name, "Battle.net chat with " .. name
      for _, r in ipairs(c.history) do
        if r.kind == "speech" and not r.mine then r.author = name end
      end
      if ns.OnConvListChanged then ns.OnConvListChanged() end
      if ns.Retarget then ns.Retarget(key) end
    end
    return c
  end
  whisperSeq = whisperSeq + 1
  local shown = name or ShortTag(tag)
  c = NewConv(key, {
    label = shown, tag = "@", group = "Whispers", order = 100 + whisperSeq, topic = "Battle.net chat with " .. shown,
    ctype = "BN_WHISPER", isWhisper = true, who = name, battleNet = true, battleTag = tag,
  })
  return c
end

-- The friends list arrives a moment after login, and names can change.
function ns.RefreshBNet()
  for _, c in pairs(ns.convs) do
    if c.battleTag then ns.BNetConv(c.battleTag) end
  end
end

do
  local friends = CreateFrame("Frame")
  for _, name in ipairs({ "BN_CONNECTED", "BN_FRIEND_LIST_SIZE_CHANGED", "BN_FRIEND_INFO_CHANGED", "PLAYER_ENTERING_WORLD" }) do
    pcall(friends.RegisterEvent, friends, name)
  end
  friends:SetScript("OnEvent", function() ns.Safe(ns.RefreshBNet) end)
end

-- Nothing in this conversation is waiting any more.
function ns.MarkSeen(c)
  c.unread, c.mention, c.since = 0, 0, nil
  if ns.BarSeen then ns.BarSeen(c.key) end
end

-- Whispers and group chats can be closed; the rest are hidden or muted instead.
function ns.CanClose(key)
  return (ns.GROUP_CHATS[key] or key:find("^w:")) and true or false
end

function ns.CloseConv(key)
  local c = ns.convs[key]
  if not c or not ns.CanClose(key) then return end
  if ns.ArchiveClose then ns.ArchiveClose(c) end   -- hidden only; the saved text is kept
  -- a group chat stays closed while you are still in the group, until someone speaks there
  if ns.GROUP_CHATS[key] and ns.SetShut then ns.SetShut(key, true) end
  ns.convs[key] = nil
  if ns.OnConvListChanged then ns.OnConvListChanged() end
  if ns.OnConvClosed then ns.OnConvClosed(key) end
end

-- Where a copied line came from (that conversation may be gone by now): tag, label, color.
function ns.SourceInfo(key)
  local c = ns.convs[key]
  if c then return c.tag, c.label, c.color end
  local t = TEMPLATES[key]
  if t then return t.tag, t.label, Chosen(key) or t.color or TypeColor(t.ctype) end
  return "#", key:match("^ch:(.+)$") or key, Chosen(key) or TypeColor("CHANNEL")
end

-- The feeds you can switch off in Settings > Feeds.
local OPTIONAL = {
  { "mentions", function() return ns.cfg.mentionFeed end },
  { "watch",    function() return ns.cfg.watchFeed end },
  { "boss",     function() return ns.FeedTarget("boss") == "boss" end },
  { "rolls",    function() return ns.FeedTarget("rolls") == "rolls" end },
  { "quests",   function() return ns.FeedTarget("quests") == "quests" end },
  { "auction",  function() return ns.FeedTarget("auction") == "auction" end },
}

-- List the ones that are on (their saved lines come back); drop the others from the list.
function ns.SyncFeeds()
  for _, feed in ipairs(OPTIONAL) do
    local key = feed[1]
    if feed[2]() then
      ns.EnsureConv(key)
    elseif ns.convs[key] then
      ns.convs[key] = nil
      if ns.OnConvListChanged then ns.OnConvListChanged() end
      if ns.OnConvClosed then ns.OnConvClosed(key) end
    end
  end
  if ns.SyncCustomFeeds then ns.SyncCustomFeeds() end
end

local function Public(key)
  return key == "say" or key == "chx" or key:find("^ch:") ~= nil
end

local function Copy(rec, from, key)
  local copy = {}
  for k, v in pairs(rec) do copy[k] = v end
  copy.from, copy.orig, copy.convKey = from, rec, key
  ns.AddRecord(ns.EnsureConv(key), copy)
end

-- A line that has just been filed under `conv` may belong in a feed as well.
local function CopyToFeeds(conv, rec)
  local key = conv.key
  if key == "hidden" then return end
  if rec.etype == "RAID_WARNING" and ns.FeedTarget("boss") == "boss" then Copy(rec, key, "boss") end
  if rec.mine then return end
  if rec.byName and ns.cfg.mentionFeed then Copy(rec, key, "mentions") end
  if rec.byWord and ns.cfg.watchFeed and Public(key) then Copy(rec, key, "watch") end
end

local function Same(rec, from)
  if rec.secret then return rec.orig or rec end      -- protected text can't be compared
  return from .. "\1" .. tostring(rec.ts) .. "\1" .. tostring(rec.kind == "speech" and rec.body or rec.text)
end

-- For a view of several conversations: leave out copies of lines it already has.
function ns.WithoutCopies(list)
  local have, out = {}, {}
  for _, rec in ipairs(list) do
    if not rec.from then have[Same(rec, rec.convKey)] = true end
  end
  for _, rec in ipairs(list) do
    if not rec.from then
      out[#out + 1] = rec
    else
      local id = Same(rec, rec.from)
      if not have[id] then
        have[id] = true
        out[#out + 1] = rec
      end
    end
  end
  return out
end

-- The same question for one line as it arrives; shows(key) = that conversation is on screen.
function ns.IsRepeat(rec, shows)
  if not rec.from then return false end
  if shows(rec.from) then return true end
  return rec.convKey == "watch" and rec.byName and ns.cfg.mentionFeed and shows("mentions") and true or false
end

-- Baseline entries so the list is not empty before the first line arrives.
function ns.EnsureBaseline()
  ns.EnsureConv("say")
  ns.EnsureConv("loot")
  ns.EnsureConv("system")
  ns.SyncFeeds()
  if IsInGuild and IsInGuild() then ns.EnsureConv("guild") end
  if IsInRaid and IsInRaid() then
    if not (ns.IsShut and ns.IsShut("raid")) then ns.EnsureConv("raid") end
  elseif IsInGroup and IsInGroup() then
    if not (ns.IsShut and ns.IsShut("party")) then ns.EnsureConv("party") end
  end
  if GetChannelList then
    local list = { GetChannelList() }
    local joined, any = {}, false
    for i = 1, #list, 3 do
      local id, name = list[i], list[i + 1]
      if type(id) == "number" and type(name) == "string" and not issecret(name) then
        local c = ns.ChannelConv(id, name)
        joined[c.key] = true
        any = true
      end
    end
    ForgetLeft(joined)                        -- the ones you asked to leave
    -- Channels we know but are no longer in: grey them out, keep them (and their selection).
    if any then
      local changed = false
      for k, c in pairs(ns.convs) do
        if k:find("^ch:") and not joined[k] and not c.unavailable then
          c.unavailable = true
          changed = true
        end
      end
      if changed and ns.OnConvListChanged then ns.OnConvListChanged() end
    end
  end
end

-- ---------------------------------------------------------------------------
-- Classification of one Blizzard line
-- ---------------------------------------------------------------------------
local CAT = {
  SAY = "say", YELL = "say", EMOTE = "say", TEXT_EMOTE = "say",
  MONSTER_SAY = "say", MONSTER_YELL = "say", MONSTER_EMOTE = "say", MONSTER_WHISPER = "say",
  PARTY = "party", PARTY_LEADER = "party", PARTY_GUIDE = "party", MONSTER_PARTY = "party",
  INSTANCE_CHAT = "instance", INSTANCE_CHAT_LEADER = "instance",
  RAID = "raid", RAID_LEADER = "raid", RAID_WARNING = "raid",
  GUILD = "guild", GUILD_ACHIEVEMENT = "guild", OFFICER = "officer",
  LOOT = "loot", MONEY = "loot", SKILL = "loot", COMBAT_XP_GAIN = "loot", COMBAT_HONOR_GAIN = "loot",
  COMBAT_FACTION_CHANGE = "loot", CURRENCY = "loot", TRADESKILLS = "loot", PET_INFO = "loot",
  OPENING = "loot", COLLECTED_APPEARANCE = "loot",
  WHISPER = "whisper", WHISPER_INFORM = "whisper", BN_WHISPER = "whisper", BN_WHISPER_INFORM = "whisper",
  CHANNEL = "channel", COMMUNITIES_CHANNEL = "channel",
}

-- Events whose formatted text is "<player link><verb>: <body>" and can be split
-- into a Discord-style author + body.
local SPEECH = {
  SAY = true, YELL = true, PARTY = true, PARTY_LEADER = true, PARTY_GUIDE = true,
  INSTANCE_CHAT = true, INSTANCE_CHAT_LEADER = true, RAID = true, RAID_LEADER = true, RAID_WARNING = true,
  GUILD = true, OFFICER = true, CHANNEL = true, COMMUNITIES_CHANNEL = true,
  WHISPER = true, WHISPER_INFORM = true, BN_WHISPER = true, BN_WHISPER_INFORM = true,
}

local classByName = {}
ns.classByName = classByName

local ArgString, ArgNumber   -- defined below, used by ResolveName

local function ParseSpeech(msg)
  local s, e, target, label = msg:find("|H(player:[^|]+)|h(.-)|h")
  if not s then s, e, target, label = msg:find("|H(BNplayer:.-)|h(.-)|h") end   -- holds a "|Ks5|k" code
  if not s then s, e, target, label = msg:find("|H(playerCommunity:[^|]+)|h(.-)|h") end
  if not s then return nil end
  local name = label:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%[", ""):gsub("%]$", "")
  if name == "" then return nil end
  local rest = msg:sub(e + 1)
  rest = rest:gsub("^|r", "")
  -- some names are followed by a badge icon, ahead of " whispers:" or ":"
  local icons
  repeat
    rest, icons = rest:gsub("^%s*|A.-|a", "")
    if icons == 0 then rest, icons = rest:gsub("^%s*|T.-|t", "") end
  until icons == 0
  local body = rest:match("^[^:|]-:%s*(.*)$")
  if body and (#rest - #body) > 70 then body = nil end
  return target, name, body
end

-- A message saved unsplit by an earlier version (names with a badge icon were) is
-- split as it is loaded. The saved file itself is left as it is.
function ns.Resplit(rec)
  if rec.kind ~= "line" or not SPEECH[rec.etype] then return false end
  local target, name, body = ParseSpeech(rec.text)
  if not (target and body and target:find("^player")) then return false end
  if not ns.IS_FOREVER then name = name:match("^([^-]+)") or name end
  local mine = rec.etype == "WHISPER_INFORM" or name == ns.myName
  if mine and not ns.myName then return false end
  rec.kind, rec.body, rec.text = "speech", body, body
  if mine then
    rec.mine, rec.author, rec.class = true, ns.myName, ns.myClass
  else
    rec.author, rec.link = name, target
  end
  return true
end

-- Words in a name, split at spaces and at the surname separator (never at "-").
local function WordCount(s)
  local n = 0
  for _ in s:gmatch("[^ ]+") do n = n + 1 end
  if ns.SEP ~= " " and ns.SEP ~= "" then
    local _, extra = s:gsub((ns.SEP:gsub("%W", "%%%0")), "")
    n = n + extra
  end
  return n
end

-- The last few player lines as they were read, for /blizzcord names. Six tables reused in a
-- ring: nothing is built or formatted for a line until someone asks to see them.
local RAW = 6
local rawRing, rawAt, rawCount = {}, 0, 0
for i = 1, RAW do rawRing[i] = {} end

function ns.RawLines()
  local out = {}
  for i = rawCount, 1, -1 do
    local e = rawRing[(rawAt - i) % RAW + 1]
    out[#out + 1] = format("%s | target=%s | label=%s | arg2=%s | guid=%s/%s | chosen=%s", e[1],
      tostring(e[2]), tostring(e[3]), tostring(e[4]), tostring(e[5]), tostring(e[6]), tostring(e[7]))
  end
  return out
end

-- The best full display name for the sender of a line.
-- WoW Forever: "First Last" (no realms). The player link's label, the link target,
-- the event's author argument and the GUID may each carry only part of it, so we
-- gather them and keep the one with the most words. Retail: the label minus "-Realm".
-- Returns display name, classFile (from the GUID) .
local function ResolveName(target, label, args, guid, etype)
  local guidName, guidRealm, classFile, guidFull
  if guid and GetPlayerInfoByGUID then
    local ok, _, cf, _, _, _, gname, grealm = pcall(GetPlayerInfoByGUID, guid)
    if ok then
      if type(cf) == "string" and not issecret(cf) then classFile = cf end
      if type(gname) == "string" and not issecret(gname) and gname ~= "" then
        guidName, guidRealm = gname, grealm
        guidFull = ns.WithSurname(gname, grealm)
      end
    end
  end
  local best
  if ns.IS_FOREVER then
    local field = target:match("^player:([^:]+)") or target:match("^playerCommunity:([^:]+)")
    local a2 = ArgString(args, 2)
    local cands = { guidFull, field, label, a2 }
    for i = 1, 4 do
      local c = cands[i]
      if type(c) == "string" and c ~= "" and (not best or WordCount(c) > WordCount(best)
          or (WordCount(c) == WordCount(best) and #c > #best)) then
        best = c
      end
    end
    best = best or label
  else
    best = label:match("^([^-]+)") or label
  end
  if etype then
    rawAt = rawAt % RAW + 1
    local e = rawRing[rawAt]
    e[1], e[2], e[3], e[4], e[5], e[6], e[7] = etype, target, label, ArgString(args, 2), guidName, guidRealm, best
    if rawCount < RAW then rawCount = rawCount + 1 end
  end
  return best, classFile
end

ArgString = function(args, i)
  local v = args and args[i]
  if type(v) == "string" and not issecret(v) and v ~= "" then return v end
  return nil
end

ArgNumber = function(args, i)
  local v = args and args[i]
  if type(v) == "number" and not issecret(v) then return v end
  return nil
end

-- ---------------------------------------------------------------------------
-- Levels. Chat lines carry no level, so remember what we have seen: ourselves,
-- the guild roster, group members, the target / mouse-over, and the unit behind
-- a chat GUID when that player is nearby. Shown as "(60)" only when known.
-- ---------------------------------------------------------------------------
local levelByName = {}

function ns.NoteLevel(name, level)
  if type(name) ~= "string" or issecret(name) or name == "" then return end
  if type(level) ~= "number" or issecret(level) or level < 1 then return end
  levelByName[lower(name)] = level
end

function ns.LevelOf(name)
  if type(name) ~= "string" then return nil end
  return levelByName[lower(name)]
end

-- The mouse passing over the same player again (it fires several times a second) is not
-- worth building their name for each time.
local lastGuid, lastLevel
function ns.NoteUnit(unit)
  if not (UnitExists and UnitExists(unit) and UnitIsPlayer and UnitIsPlayer(unit)) then return end
  local level = UnitLevel and UnitLevel(unit)
  local guid = UnitGUID and UnitGUID(unit)
  if type(guid) ~= "string" or issecret(guid) then guid = nil end
  if type(level) ~= "number" or issecret(level) then level = nil end
  if guid and level and guid == lastGuid and level == lastLevel then return end
  lastGuid, lastLevel = guid, level
  ns.NoteLevel(ns.UnitFull(unit), level)
end

local function LevelFromGUID(guid)
  if type(guid) ~= "string" or not _G.UnitTokenFromGUID then return nil end
  local ok, unit = pcall(UnitTokenFromGUID, guid)
  if not ok or type(unit) ~= "string" or issecret(unit) then return nil end
  local ok2, level = pcall(UnitLevel, unit)
  if ok2 and type(level) == "number" and not issecret(level) and level > 0 then return level end
  return nil
end

function ns.ScanGroup()
  if IsInRaid and IsInRaid() then
    for i = 1, 40 do ns.NoteUnit("raid" .. i) end
  elseif IsInGroup and IsInGroup() then
    for i = 1, 4 do ns.NoteUnit("party" .. i) end
  end
end

local lastGuildScan = 0
function ns.ScanGuild()
  if not (GetNumGuildMembers and GetGuildRosterInfo) then return end
  local now = GetTime()
  if now - lastGuildScan < 5 then return end
  lastGuildScan = now
  for i = 1, GetNumGuildMembers() do
    local name, _, _, level = GetGuildRosterInfo(i)
    if type(name) == "string" and not issecret(name) then
      ns.NoteLevel(ns.IS_FOREVER and name or (name:match("^([^-]+)") or name), level)
    end
  end
end

local lastRosterAsk = 0
function ns.RequestRoster()
  if not (IsInGuild and IsInGuild()) then return end
  local now = GetTime()
  if now - lastRosterAsk < 30 then return end
  lastRosterAsk = now
  if _G.C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster)
  elseif _G.GuildRoster then pcall(GuildRoster) end
end

-- "Guild Message of the Day: ..." arrives as a system-style line without chat event data.
local motdPrefix
local function IsGuildMotd(msg)
  if not motdPrefix then
    local tpl = _G.GUILD_MOTD_TEMPLATE or "Guild Message of the Day: %s"
    motdPrefix = tpl:match("^(.-)%%s") or "Guild Message of the Day: "
  end
  if motdPrefix == "" then return false end
  local s = msg:find(motdPrefix, 1, true)
  return s ~= nil and s < 12
end

-- ---------------------------------------------------------------------------
-- Alert words (Settings > Alerts): whole words, any capitals, plurals count.
-- ---------------------------------------------------------------------------
local wordSource, wordList = nil, {}
function ns.AlertWords()
  local source = ns.cfg.alertWords
  if source ~= wordSource then
    wordSource, wordList = source, {}
    for part in source:gmatch("[^,]+") do
      local w = lower((part:gsub("^%s+", ""):gsub("%s+$", "")))
      if #w >= 2 then wordList[#wordList + 1] = w end
    end
  end
  return wordList
end

function ns.IsWholeWord(low, s, e)
  if low:sub(s - 1, s - 1):match("%w") and s > 1 then return false end
  local after = low:sub(e + 1, e + 1)
  if after == "s" then after = low:sub(e + 2, e + 2) end
  return not after:match("%w")
end

local function HasAlertWord(body)
  local words = ns.AlertWords()
  if #words == 0 then return false end
  -- look at what is readable: link names count, link data and color codes don't
  local low = lower((body:gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")))
  for _, w in ipairs(words) do
    local s, e = low:find(w, 1, true)
    while s do
      if ns.IsWholeWord(low, s, e) then return true end
      s, e = low:find(w, e + 1, true)
    end
  end
  return false
end

-- Blizzard adds loot, money, XP, system and notice lines with no event name.
-- But the game also fires a chat event carrying exactly that text, so we listen for
-- those and look the line up (Tail gives the event one frame to arrive).
local heard, heardOld, heardCount = {}, {}, 0
local ear = CreateFrame("Frame")
for _, name in ipairs({ "LOOT", "MONEY", "CURRENCY", "SKILL", "TRADESKILLS", "OPENING", "PET_INFO",
    "COMBAT_XP_GAIN", "COMBAT_HONOR_GAIN", "COMBAT_FACTION_CHANGE", "SYSTEM" }) do
  pcall(ear.RegisterEvent, ear, "CHAT_MSG_" .. name)
end
ear:SetScript("OnEvent", function(_, event, text)
  if type(text) ~= "string" or issecret(text) then return end
  heard[text] = event:sub(10)               -- "CHAT_MSG_LOOT" -> "LOOT"
  heardCount = heardCount + 1
  if heardCount > 200 then heardOld, heard, heardCount = heard, {}, 0 end
end)

-- Quest progress ("Wolves slain: 3/8") is shown on screen by the game, not in chat. Those
-- are brought in here, unless the same text also came through chat.
local infoEar = CreateFrame("Frame")
pcall(infoEar.RegisterEvent, infoEar, "UI_INFO_MESSAGE")
local lastInfo, lastInfoAt = nil, 0
infoEar:SetScript("OnEvent", function(_, _, _, text)
  if type(text) ~= "string" or issecret(text) or not IsQuestNotice(text) then return end
  local now = GetTime and GetTime() or 0
  if text == lastInfo and now - lastInfoAt < 1 then return end
  lastInfo, lastInfoAt = text, now
  local info = _G.ChatTypeInfo and _G.ChatTypeInfo.SYSTEM
  -- a moment later, once the chat copy (if there is one) has been heard
  local function Bring()
    if heard[text] or heardOld[text] then return end
    ns.Safe(ns.Ingest, text, info and info.r or 1, info and info.g or 1, info and info.b or 0, nil, "CHAT_MSG_SYSTEM")
  end
  if C_Timer and C_Timer.After then C_Timer.After(0.2, Bring) else Bring() end
end)

-- Second clue: the chat type's number (AddMessage's 5th argument). Each type is looked
-- up by name; walking the whole ChatTypeInfo table did not find them in game.
local typeByID
local function TypeOfLine(id)
  if type(id) ~= "number" or issecret(id) then return nil end
  if not (typeByID and typeByID[id]) then
    typeByID = {}
    local all = _G.ChatTypeInfo or {}
    local function note(name)
      local info = all[name]
      if type(info) == "table" and type(info.id) == "number" then typeByID[info.id] = name end
    end
    for name in pairs(CAT) do note(name) end
    for name in pairs(ruleByEvent) do note(name) end
    note("SYSTEM")
    for i = 1, 20 do note("CHANNEL" .. i) end
  end
  local t = typeByID[id]
  if not t then return nil end
  if t:find("^CHANNEL%d*$") then return "CHANNEL_NOTICE" end     -- "joined / left channel"
  if SPEECH[t] or t == "AFK" or t == "DND" then return nil end   -- player chat names its event
  return t
end

local seenA, seenB, seenCount = {}, {}, 0

-- Lines with no lineID (loot, money, XP, system, notices...) reach us once from every chat
-- window that shows them. Text alone can't tell a copy from a real repeat (the same loot
-- twice), so count it per window: a line is new only when one window has now shown it more
-- often than it has been kept. The count is forgotten a moment after the last copy.
local CountCopy
do
  local TALLY_SECS = 2
  local tally, size = {}, 0
  function CountCopy(source, key)
    local now = GetTime and GetTime() or 0
    local t = tally[key]
    if not t or now - t.at > TALLY_SECS then
      if not t then
        size = size + 1
        if size > 300 then                                  -- drop the ones that have run out
          size = 1
          for k, v in pairs(tally) do
            if now - v.at > TALLY_SECS then tally[k] = nil else size = size + 1 end
          end
        end
      end
      t = { seen = {}, kept = 0 }
      tally[key] = t
    end
    t.at = now
    local n = (t.seen[source] or 0) + 1
    t.seen[source] = n
    if n <= t.kept then return true end                     -- another window's copy
    t.kept = n
    return false
  end
end

-- `source` is the chat window a line was read from (nil: it did not come from one).
function ns.Ingest(msg, r, g, b, chatTypeID, event, eventArgs, backfill, source)
  if type(msg) ~= "string" then return end
  local args = type(eventArgs) == "table" and eventArgs or nil

  -- The same message arrives once per Blizzard frame that shows it: drop repeats by lineID.
  local lineID = args and args[11]
  local hasID = type(lineID) == "number" and not issecret(lineID) and lineID ~= 0
  if hasID then
    if seenA[lineID] or seenB[lineID] then
      ns.stats.dupes = ns.stats.dupes + 1
      return
    end
    seenA[lineID] = true
    seenCount = seenCount + 1
    if seenCount > 400 then seenB = seenA; seenA = {}; seenCount = 0 end
  end

  local ev = event
  if type(ev) ~= "string" or issecret(ev) then ev = nil end
  local etype = ev and ev:match("^CHAT_MSG_(.+)$") or nil
  local plain = not issecret(msg)
  if plain then msg = StripStamp(msg) end
  if not etype then
    etype = (plain and (heard[msg] or heardOld[msg])) or TypeOfLine(chatTypeID)
  end
  -- "Changed Channel: [2. Trade]" and friends: a channel link with no player in it.
  if not ev and not etype and plain and msg:find("|Hchannel:", 1, true) and not msg:find("|Hplayer:", 1, true) then
    etype = "CHANNEL_NOTICE"
  end
  -- (text the game hides from addons can't be compared, so it passes as it is)
  if source and plain and not hasID and CountCopy(source, tostring(etype) .. "\0" .. msg) then
    ns.stats.dupes = ns.stats.dupes + 1
    return
  end
  ns.stats.lines = ns.stats.lines + 1
  local cat = (etype and CAT[etype]) or "system"

  -- The guild message of the day belongs to Guild, not System.
  local motd = false
  if cat == "system" and plain and IsGuildMotd(msg) then
    cat = "guild"
    motd = true
  end

  -- The user's feed choices (Settings > Feeds).
  if not motd then
    local rule = etype and ruleByEvent[etype]
    if not rule and plain then
      if etype == "LOOT" and IsRollNotice(msg) then
        rule = ruleByID.rolls
      elseif (etype == "SYSTEM" or not etype) and IsQuestNotice(msg) then
        rule = ruleByID.quests
      elseif (etype == "SYSTEM" or not etype) and IsAuctionNotice(msg) then
        rule = ruleByID.auction
      elseif etype == "SYSTEM" and IsOnlineNotice(msg) then
        rule = ruleByID.online
      elseif not ev and not etype and not msg:find("Blizzcord", 1, true) then
        rule = ruleByID.addons
      end
    end
    if rule then cat = ns.FeedTarget(rule.id) end
  end

  -- Split the sender from the text first: whisper conversations are keyed by the
  -- other player's full name, which comes out of the player link.
  local target, label, body, sender, senderClass
  if plain and etype and SPEECH[etype] then
    target, label, body = ParseSpeech(msg)
    if target and target:find("^BNplayer") then
      sender = label                  -- a Battle.net name is shown as the game gives it
    elseif target then
      sender, senderClass = ResolveName(target, label, args, ArgString(args, 12), etype)
    end
  end

  local conv
  if cat == "channel" then
    local idx = ArgNumber(args, 8)
    if idx and idx > 0 then
      conv = ns.ChannelConv(idx, ArgString(args, 9), r, g, b)
    else
      conv = ns.EnsureConv("chx")
    end
  elseif cat == "whisper" then
    local who = ns.LinkName(target) or sender or ArgString(args, 2)
    local battleNet = etype == "BN_WHISPER" or etype == "BN_WHISPER_INFORM"
    local tag, name
    if battleNet then tag, name = BNetByID(ArgNumber(args, 13)) end
    if battleNet and not tag then tag, name = ns.BNetTag(who), who end
    if tag then
      conv = ns.BNetConv(tag, name)
    elseif who then
      conv = ns.WhisperConv(who)
      if battleNet and not conv.battleNet then
        conv.battleNet = true
        if ns.Retarget then ns.Retarget(conv.key) end
      end
    else
      conv = ns.EnsureConv("whisperx")
    end
  else
    conv = ns.EnsureConv(cat)
  end
  if not conv then return end

  -- The same MOTD can reach several of Blizzard's frames without a line ID: keep one.
  if motd then
    local h, now = conv.history, time()
    for i = #h, math.max(1, #h - 4), -1 do
      if h[i].text == msg and now - (h[i].ts or 0) < 30 then return end
    end
  end

  -- A record is a table of up to 16 fields, which is what one allocation holds. A player's
  -- message names every field it can have up front, so it never grows; it carries no color
  -- of its own (it is drawn in its chat type's color). Anything else keeps the line's.
  local rec
  if target and body and sender then
    rec = { ts = time(), text = msg, etype = etype, old = backfill or nil, convKey = conv.key,
      kind = "speech", body = body, author = sender, link = target,
      class = nil, level = nil, mine = nil, mention = nil, byName = nil, byWord = nil }
  else
    rec = { ts = time(), r = r or 1, g = g or 1, b = b or 1, text = msg, etype = etype, old = backfill or nil,
      convKey = conv.key, kind = "line", secret = (not plain) or nil }
  end

  if rec.kind == "speech" then
    if etype == "WHISPER_INFORM" or etype == "BN_WHISPER_INFORM" then
      rec.mine = true
      rec.author = ns.myName or sender
      rec.link = nil
      rec.class = ns.myClass
    else
      local class = senderClass or classByName[sender]
      if senderClass then classByName[sender] = senderClass end
      rec.class = class
      local full = ns.LinkName(target)
      local realm = full and full:match("%-(.+)$")     -- a namesake on another realm is not us
      local mine = _G.GetNormalizedRealmName and GetNormalizedRealmName()
      if ns.myName and (sender == ns.myName or sender == ns.myFirst) and not (realm and mine and realm ~= mine) then
        rec.mine = true
        rec.link = nil
        rec.author = ns.myName
        rec.class = rec.class or ns.myClass
      end
    end
    local seenLevel = LevelFromGUID(ArgString(args, 12))
    if seenLevel then ns.NoteLevel(rec.author, seenLevel) end
    rec.level = ns.LevelOf(rec.author)
    -- mention detection (first name or full name; not for our own lines or old backfilled ones)
    if not rec.mine and not backfill and cat ~= "whisper" then
      if ns.myNameLower and #ns.myNameLower >= 3 and lower(body):find(ns.myNameLower, 1, true) then
        rec.mention, rec.byName = true, true
      end
      if HasAlertWord(body) then
        rec.mention, rec.byWord = true, true
      end
    end
  end

  -- After /reload, Blizzard's frames can still hold lines that are already saved.
  if backfill and ns.ArchiveIsDup and ns.ArchiveIsDup(conv, rec) then return end

  if not backfill and (etype == "WHISPER" or etype == "BN_WHISPER") then
    conv.heardAt, conv.notFound = GetTime(), nil       -- they are clearly online
  end

  ns.AddRecord(conv, rec)
  if not backfill then CopyToFeeds(conv, rec) end

  if conv.key == "guild" then
    if not backfill then ns.RequestRoster() end        -- levels come from the guild roster
    if ns.MaybeDefaultGuild then ns.MaybeDefaultGuild() end
  end
end

ns.seq = 0

function ns.AddRecord(conv, rec)
  ns.seq = ns.seq + 1
  rec.seq = ns.seq
  local h = conv.history
  h[#h + 1] = rec
  if ns.ArchiveAdd then ns.ArchiveAdd(conv, rec) end   -- permanent copy (never trimmed)
  -- Only the in-memory window is trimmed; the archive keeps everything. A little slack means
  -- the shift is done once per TRIM_SLACK lines, not for every one.
  local old = #h
  if old > MAX_HISTORY + TRIM_SLACK then
    local drop = old - MAX_HISTORY
    local new = old - drop
    for i = 1, new do h[i] = h[i + drop] end
    for i = new + 1, old do h[i] = nil end
  end
  if ns.OnRecord then ns.OnRecord(conv, rec) end
end

-- ---------------------------------------------------------------------------
-- Hooking Blizzard's frames
-- ---------------------------------------------------------------------------
local bridged = {}

local function Take(cf, msg, r, g, b, chatTypeID, event, eventArgs)
  local ok, err = pcall(ns.Ingest, msg, r, g, b, chatTypeID, event, eventArgs, false, cf)
  if not ok then
    ns.stats.errors = ns.stats.errors + 1
    if err ~= ns.lastError then
      ns.lastError = err
      print("|cffff5555Blizzcord bridge error:|r " .. tostring(err))
    end
  end
end

local function Tail(cf, msg, r, g, b, chatTypeID, accessID, typeID, event, eventArgs)
  -- A line without an event name waits one frame, in case its chat event fires after this.
  if type(event) ~= "string" and C_Timer then
    C_Timer.After(0, function() Take(cf, msg, r, g, b, chatTypeID, event, eventArgs) end)
  else
    Take(cf, msg, r, g, b, chatTypeID, event, eventArgs)
  end
end

local function IsOpenPermanent(cf, index)
  if cf.isTemporary then return false end
  if cf == _G.COMBATLOG then return false end
  if _G.FCF_IsChatWindowIndexActive then
    local ok, active = pcall(_G.FCF_IsChatWindowIndexActive, index)
    if ok then return active and true or false end
  end
  return true
end

local function Backfill(cf)
  local ok, n = pcall(cf.GetNumMessages, cf)
  if not ok or type(n) ~= "number" then return end
  for i = math.max(1, n - 150), n do
    local ok2, msg, r, g, b, chatTypeID, accessID, typeID, event, eventArgs = pcall(cf.GetMessageInfo, cf, i)
    if ok2 and msg ~= nil then
      pcall(ns.Ingest, msg, r, g, b, chatTypeID, event, eventArgs, true, cf)
    end
  end
end

function ns.InstallBridges()
  local count = _G.NUM_CHAT_WINDOWS or 10
  for i = 1, count do
    local cf = _G["ChatFrame" .. i]
    if cf and not bridged[cf] and IsOpenPermanent(cf, i) then
      bridged[cf] = true
      ns.stats.bridged = ns.stats.bridged + 1
      hooksecurefunc(cf, "AddMessage", Tail)
      Backfill(cf)
    end
  end
end

function ns.BridgedCount()
  local n = 0
  for _ in pairs(bridged) do n = n + 1 end
  return n
end

function ns.RefreshIdentity()
  local full, first = ns.UnitFull("player")
  if type(first) == "string" and not issecret(first) and first ~= "" then
    ns.myFirst = first
    ns.myNameLower = lower(first)          -- mentions match the first name (the full name contains it)
    ns.myName = (type(full) == "string" and not issecret(full)) and full or first
    if UnitLevel then ns.NoteLevel(ns.myName, UnitLevel("player")) end
  end
  local class
  if UnitClass then class = select(2, UnitClass("player")) end
  if type(class) == "string" and not issecret(class) then
    ns.myClass = class
    if ns.myName then classByName[ns.myName] = class end
  end
end
