-- Blizzcord / CustomFeeds
-- Feeds you name and fill yourself. One is a saved view over several chats: it holds no
-- messages of its own, so making, renaming or deleting one never loses anything. It is
-- listed like a conversation (key "f:<id>"), and opening it puts its chats on screen.
-- Whispers and Battle.net messages can be shown in one too (a copy: they always keep their
-- own chats as well).

local _, ns = ...
local cfg = ns.cfg

local MARK = "="                        -- its tag in the list
local COLOR = { 0.72, 0.78, 1 }

-- What a feed can hold, besides your chat channels.
ns.FEED_CHATS = { { "say", "Say" }, { "guild", "Guild" }, { "officer", "Officers" }, { "party", "Party" },
  { "raid", "Raid" }, { "instance", "Instance" } }
ns.FEED_WHISPERS = { { "whispers", "Whispers & Battle.net messages" } }
ns.FEED_READY = { { "loot", "Loot" }, { "system", "System" }, { "mentions", "Mentions" }, { "watch", "Watch" },
  { "boss", "Boss" }, { "quests", "Quests" }, { "rolls", "Loot rolls" }, { "auction", "Auction" } }

local used, clock = {}, 0               -- which feed you opened last (this session)

local function Valid(def)
  return type(def) == "table" and type(def.id) == "number" and type(def.keys) == "table"
    and type(def.name) == "string"
end

local function Def(key)
  local id = type(key) == "string" and tonumber(key:match("^f:(%d+)$"))
  if not id then return nil end
  for _, def in ipairs(cfg.customFeeds) do
    if Valid(def) and def.id == id then return def end
  end
end
ns.CustomFeed = Def

-- Does this feed show this chat? A whisper (or Battle.net message) counts when the feed
-- has "whispers".
local function Holds(def, key)
  if def.keys[key] then return true end
  if not def.keys.whispers then return false end
  local c = ns.convs[key]
  return key == "whisperx" or (c ~= nil and c.isWhisper == true)
end

local function ChannelName(key)
  local c = ns.convs[key]
  if c then return c.label end
  local name = key:sub(4):gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end)
  return ns.ChannelLabel(name)
end

-- What is in it, in a few words: "Guild, Party, Loot +2"
function ns.FeedSummary(def)
  local names, channels = {}, {}
  for _, p in ipairs(ns.FEED_CHATS) do
    if def.keys[p[1]] then names[#names + 1] = p[2] end
  end
  if def.keys.whispers then names[#names + 1] = "Whispers" end
  for key in pairs(def.keys) do
    if key:find("^ch:") then channels[#channels + 1] = key end
  end
  table.sort(channels)
  for _, key in ipairs(channels) do names[#names + 1] = ChannelName(key) end
  for _, p in ipairs(ns.FEED_READY) do
    if def.keys[p[1]] then names[#names + 1] = p[2] end
  end
  if #names == 0 then return "Nothing in it yet" end
  local text = table.concat(names, ", ", 1, math.min(3, #names))
  if #names > 3 then text = text .. " +" .. (#names - 3) end
  return text
end

-- ---------------------------------------------------------------------------
-- In the list
-- ---------------------------------------------------------------------------
function ns.SyncCustomFeeds()
  local keep, changed = {}, false
  for i, def in ipairs(cfg.customFeeds) do
    if Valid(def) then
      local key = "f:" .. def.id
      keep[key] = true
      local c = ns.convs[key]
      if not c then
        c = { key = key, group = "Feeds", tag = MARK, unread = 0, mention = 0, history = {},
          feed = true, custom = true, base = COLOR, color = COLOR }
        ns.convs[key] = c
        changed = true
      end
      if c.label ~= def.name then changed = true end
      c.label, c.order, c.topic = def.name, i / 100, "Your own feed"     -- before the ready-made ones
    end
  end
  local gone = {}
  for key, c in pairs(ns.convs) do
    if c.custom and not keep[key] then gone[#gone + 1] = key end
  end
  for _, key in ipairs(gone) do
    ns.convs[key] = nil
    changed = true
    if ns.OnConvClosed then ns.OnConvClosed(key) end
  end
  if changed and ns.OnConvListChanged then ns.OnConvListChanged() end
end

-- ---------------------------------------------------------------------------
-- On screen
-- ---------------------------------------------------------------------------
-- The feed you are reading, or nil.
function ns.OpenFeed()
  local W = ns.W
  local c = W and W.active and ns.convs[W.active]
  return c and c.custom and c or nil
end

-- Is this row of the list the one being read? (A feed's chats are on screen with it, but
-- it is the feed's row that is picked.)
function ns.Picked(key)
  local feed = ns.OpenFeed()
  if feed then return key == feed.key end
  return ns.W.selected[key] and true or false
end

-- Put the open feed's chats on screen with it. true when that changed anything.
function ns.FillFeed()
  local feed = ns.OpenFeed()
  local def = feed and Def(feed.key)
  if not def then return false end
  local shown, changed = ns.W.selected, false
  for key in pairs(shown) do
    if key ~= feed.key and not (Holds(def, key) and ns.convs[key]) then
      shown[key] = nil
      changed = true
    end
  end
  for key, c in pairs(ns.convs) do
    if key ~= feed.key and not shown[key] and Holds(def, key) then
      shown[key] = true
      if not c.isWhisper then ns.MarkSeen(c) end       -- a whisper stays unread until you answer or open it
      changed = true
    end
  end
  return changed
end

-- A line has come for a chat the open feed holds but didn't have yet (its first).
function ns.FeedTake(conv)
  local feed = ns.OpenFeed()
  local def = feed and Def(feed.key)
  if not def or ns.W.selected[conv.key] or not Holds(def, conv.key) then return false end
  ns.W.selected[conv.key] = true
  return true
end

function ns.FeedUsed(key)
  clock = clock + 1
  used[key] = clock
end

-- A feed in the list that holds this chat: the one you read last.
function ns.FeedFor(key)
  local best, at
  for _, def in ipairs(cfg.customFeeds) do
    if Valid(def) and Holds(def, key) then
      local feed = "f:" .. def.id
      if ns.convs[feed] and not cfg.hidden[feed] and (not best or (used[feed] or 0) > at) then
        best, at = ns.convs[feed], used[feed] or 0
      end
    end
  end
  return best
end

function ns.FeedHolds(feed, key)
  local def = feed and Def(feed.key)
  return def ~= nil and Holds(def, key)
end

-- Bring a chat on screen: stay if it is there; else a feed that holds it (when asked for,
-- or when the chat isn't listed on its own); else the chat itself.
function ns.GoTo(key, preferFeed)
  if ns.W.selected[key] or not ns.convs[key] then return false end
  local feed = (preferFeed or cfg.hidden[key]) and ns.FeedFor(key)
  ns.SetActive(feed and feed.key or key)
  return true
end

-- You sent a message: make sure you can see it land.
function ns.FollowSent(conv, rec)
  local target = (rec.etype == "YELL" and "YELL") or ns.TargetFor(conv)
  ns.lastSent = { key = conv.key, target = target }
  if ns.W.selected[conv.key] then return false end
  -- the feed you are reading holds that chat: it is in view there
  local open = ns.OpenFeed()
  if open and ns.FeedHolds(open, conv.key) then return false end
  -- the activity panel or the second window has it on screen: this one stays put, still
  -- aimed where you spoke (only a chat nowhere in view brings its own view up)
  if ns.TopDrawerShows and ns.TopDrawerShows(conv) then return false end
  if ns.SecondShows and ns.SecondShows(conv) then return false end
  ns.SendForget()                  -- the view you are leaving goes back to where it usually sends
  if not ns.GoTo(conv.key, true) then return false end
  ns.SendRemember(target)          -- and the new one keeps aiming where you just spoke
  return true
end

-- ---------------------------------------------------------------------------
-- Making, changing, deleting
-- ---------------------------------------------------------------------------
-- id = nil makes a new one. Returns its key.
function ns.SaveFeed(id, name, keys)
  name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local list, seq = {}, cfg.feedSeq
  for _, def in ipairs(cfg.customFeeds) do
    if Valid(def) then
      list[#list + 1] = def
      seq = math.max(seq, def.id)
    end
  end
  if not id then
    id = seq + 1
    ns.Set("feedSeq", id)
  end
  local mine = { id = id, name = name ~= "" and name or ("Feed " .. id), keys = keys }
  local found = false
  for i, def in ipairs(list) do
    if def.id == id then list[i], found = mine, true end
  end
  if not found then list[#list + 1] = mine end
  ns.Set("customFeeds", list)
  -- Mentions and Watch must be collecting for a feed to show them (their rows stay away)
  for key, setting in pairs({ mentions = "mentionFeed", watch = "watchFeed" }) do
    if keys[key] and not cfg[setting] then
      ns.SetEntry("hidden", key, true)
      ns.Set(setting, true)
    end
  end
  ns.SyncFeeds()
  local key = "f:" .. id
  if ns.W.active == key then ns.SetActive(key) end
  ns.RefreshRail()
  return key
end

function ns.DeleteFeed(id)
  local list = {}
  for _, def in ipairs(cfg.customFeeds) do
    if Valid(def) and def.id ~= id then list[#list + 1] = def end
  end
  ns.Set("customFeeds", list)
  local key = "f:" .. id
  for _, setting in ipairs({ "hidden", "order", "muted" }) do ns.SetEntry(setting, key, nil) end
  ns.SendSet(key, nil)
  ns.SyncCustomFeeds()
  ns.RefreshRail()
end

-- A channel you left comes out of everything that had picked it: your own feeds, the
-- activity panel, instance mode and the second window.
function ns.DropFromFeeds(key)
  for _, setting in ipairs({ "topFeeds", "instFeeds", "secondFeeds" }) do
    if cfg[setting] and cfg[setting][key] then ns.SetEntry(setting, key, nil) end
  end
  local list, changed = {}, false
  for i, def in ipairs(cfg.customFeeds) do
    list[i] = def
    if Valid(def) and def.keys[key] then
      local copy, keys = {}, {}
      for k, v in pairs(def) do copy[k] = v end
      for k, v in pairs(def.keys) do
        if k ~= key then keys[k] = v end
      end
      copy.keys = keys
      list[i], changed = copy, true
    end
  end
  if changed then ns.Set("customFeeds", list) end
  if ns.DropDraftKey then ns.DropDraftKey(key) end       -- a feed being edited just now
end

-- ---------------------------------------------------------------------------
-- The ready-made feeds
-- ---------------------------------------------------------------------------
local SORTED = { boss = true, rolls = true, quests = true, auction = true }   -- have a Sorting choice

-- nil when it collects its own messages; else where Sorting sends them instead.
function ns.ReadyElsewhere(key)
  if SORTED[key] and ns.FeedTarget(key) ~= key then return ns.FeedTarget(key) end
end

function ns.ReadyListed(key)
  if cfg.hidden[key] or ns.ReadyElsewhere(key) then return false end
  if key == "mentions" then return cfg.mentionFeed end
  if key == "watch" then return cfg.watchFeed end
  return true
end

function ns.SetReadyListed(key, on)
  if not on then return ns.SetHidden(key, true) end
  if key == "mentions" then ns.Set("mentionFeed", true) end
  if key == "watch" then ns.Set("watchFeed", true) end
  if ns.ReadyElsewhere(key) then ns.SetEntry("feeds", key, key) end
  ns.SyncFeeds()
  ns.SetHidden(key, false)
end

-- ---------------------------------------------------------------------------
-- Saying where the input line is aimed
-- ---------------------------------------------------------------------------
local NAMES = { SAY = "Say", YELL = "Yell", EMOTE = "Emote", PARTY = "Party", RAID = "Raid",
  INSTANCE_CHAT = "Instance", GUILD = "Guild", OFFICER = "Officers" }

local function Aim(target)
  if type(target) ~= "string" or ns.issecret(target) then return nil end
  local typ, arg = target:match("^([^:]+):?(.*)$")
  local name, info = NAMES[typ], typ
  if typ == "CHANNEL" then
    local ok, _, full = pcall(GetChannelName, tonumber(arg) or 0)
    if ok and type(full) == "string" and not ns.issecret(full) and full ~= "" then
      name = ns.ShortChannelName(ns.ChannelLabel(full))
      info = "CHANNEL" .. arg
    end
  elseif (typ == "WHISPER" or typ == "BN_WHISPER") and arg ~= "" then
    name = arg
  end
  if not name then return nil end
  local c = _G.ChatTypeInfo and _G.ChatTypeInfo[info]
  local hex = c and c.r and ns.RGB2Hex(c.r, c.g, c.b) or "ffffff"
  return "|cff" .. hex .. name .. "|r"
end

function ns.ShowTarget(target)
  local W = ns.W
  if not W.placeholder or W.shownTarget == target then return end
  W.shownTarget = target
  local aim = Aim(target)
  W.placeholder:SetText(aim and ("To " .. aim .. ": click or press Enter to chat") or "Click or press Enter to chat")
end
