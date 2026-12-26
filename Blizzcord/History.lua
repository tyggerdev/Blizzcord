-- Blizzcord / History
-- Permanent chat archive. Every message is appended, as one compact text line,
-- to the per-character saved variable BlizzcordHistory. Nothing in this addon
-- ever deletes or trims it ("/blizzcord clear" only clears the window).
--
-- A WoW addon cannot write files itself: the game writes saved variables when you
-- log out or /reload, into WTF\Account\<account>\...\SavedVariables\Blizzcord.lua.
-- To back up your history, copy that file somewhere safe.
--
--
-- Record line (tab separated, tabs/newlines in the text become spaces):
--   ts  kind(s|l)  flags(m|n)  class  author  link  color  event  level  text
--
-- Storage: this session's lines sit one per entry in conv.log. At logout / reload
-- they are joined, up to 200 to a string, into conv.blocks. The game reads the saved
-- file as one piece of Lua, which allows only about 260,000 different strings and
-- numbers in it; a longer history would stop loading. Blocks keep far below that.

local _, ns = ...
local lower, concat, format = string.lower, table.concat, string.format

local LOAD_MAX = 300      -- records per conversation brought back into the window at login
local BLOCK = 200         -- lines joined into one saved string
local SEP = "\t"

local function Arch()
  if type(BlizzcordHistory) ~= "table" then BlizzcordHistory = {} end
  local a = BlizzcordHistory
  if type(a.convs) ~= "table" then a.convs = {} end
  if type(a.send) ~= "table" then a.send = {} end
  a.version = 1
  return a
end
ns.Arch = Arch

-- Archive key of a conversation. Numbered channels are keyed by name, because the
-- number ("2.") can point at a different channel in another session.
function ns.ArchiveKey(conv)
  return conv.key     -- numbered channels are already keyed "ch:<short name>"
end

local function Clean(s)
  if type(s) ~= "string" then return "" end
  return (s:gsub("[\t\r\n]", " "))
end

local function Serialize(rec)
  local speech = rec.kind == "speech"
  return concat({
    tostring(rec.ts or 0),
    speech and "s" or "l",
    (rec.mine and "m" or "") .. (rec.mention and "n" or ""),
    type(rec.class) == "string" and rec.class or "",
    Clean(ns.StableText(rec.author)),
    (type(rec.link) == "string" and rec.link:find("^BNplayer")) and "" or Clean(rec.link),
    speech and "" or ns.RGB2Hex(rec.r, rec.g, rec.b),     -- a message is drawn in its chat type's color
    -- a copy in a feed also records where it came from: "EVENT>conversation"
    (type(rec.etype) == "string" and rec.etype or "") .. (rec.from and (">" .. Clean(rec.from)) or ""),
    rec.level and tostring(rec.level) or "",
    Clean(ns.StableText(speech and rec.body or rec.text)),
  }, SEP)
end

local function Deserialize(s)
  if type(s) ~= "string" then return nil end
  -- All ten fields in one match: no table and no throw-away pieces for the fields not kept
  -- (this runs for every saved line, for every conversation, at every login).
  local f1, f2, flags, class, author, link, color, event, level, text =
    s:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
  if not text then return nil end
  -- Name codes saved by older versions belong to a past login and would now name someone else.
  if s:find("|K", 1, true) or s:find("|HBNplayer", 1, true) then
    author = author:gsub("|HBNplayer.-|h(.-)|h", "%1"):gsub("|K%a+%d+|k", "Battle.net friend")
    text = text:gsub("|HBNplayer.-|h(.-)|h", "%1"):gsub("|K%a+%d+|k", "Battle.net friend")
    if link:find("^BNplayer") then link = "" end
  end
  local ts = tonumber(f1)
  if not ts then return nil end
  local etype, from = event:match("^(.-)>(.+)$")
  if from then event = etype end
  -- Built whole, in one go: at most 16 fields (with the number and conversation added later),
  -- which is all one table allocation holds. old = "saved" says it came from the archive.
  if f2 == "s" then
    return {
      ts = ts, old = "saved", kind = "speech", from = from,
      mine = flags:find("m", 1, true) and true or nil,
      mention = flags:find("n", 1, true) and true or nil,
      etype = event ~= "" and event or nil,
      level = tonumber(level),
      class = class ~= "" and class or nil,
      author = author,
      link = link ~= "" and link or nil,
      body = text, text = text,
    }
  end
  local r, g, b = ns.Hex2RGB(color ~= "" and color or "ffffff")
  return {
    ts = ts, old = "saved", kind = "line", from = from, r = r, g = g, b = b,
    -- the flags and level are kept as well: an old save holds some messages as lines (see Resplit)
    mine = flags:find("m", 1, true) and true or nil,
    mention = flags:find("n", 1, true) and true or nil,
    etype = event ~= "" and event or nil,
    level = tonumber(level),
    text = text,
  }
end

local function LinesIn(block)
  local _, breaks = block:gsub("\n", "\n")
  return breaks + 1
end

-- Move a conversation's loose lines into blocks. The loose lines are only let go
-- after the blocks are built and hold exactly as many lines.
local function PackConv(c)
  local log = c.log
  if type(log) ~= "table" or #log == 0 then return end
  local blocks = type(c.blocks) == "table" and c.blocks or {}
  local keep = #blocks              -- blocks that stay as they are
  local pending, count, expected = {}, 0, #log
  if keep > 0 then
    local have = LinesIn(blocks[keep])
    if have < BLOCK then            -- top up the last, part-filled block
      pending[1], count, expected = blocks[keep], have, expected + have
      keep = keep - 1
    end
  end

  local built = {}
  for i = 1, #log do
    pending[#pending + 1] = log[i]
    count = count + 1
    if count >= BLOCK then
      built[#built + 1] = concat(pending, "\n")
      pending, count = {}, 0
    end
  end
  if count > 0 then built[#built + 1] = concat(pending, "\n") end

  local got = 0
  for i = 1, #built do got = got + LinesIn(built[i]) end
  if got ~= expected then return end        -- leave everything as it was

  for i = 1, #built do blocks[keep + i] = built[i] end
  c.blocks = blocks
  c.log = {}
end

-- Called at logout and /reload, just before the game writes the saved file.
function ns.ArchivePack()
  for _, c in pairs(Arch().convs) do
    ns.Safe(PackConv, c)            -- one bad entry must not stop the others
  end
end

-- The newest `n` saved lines of a conversation, oldest first.
local cutFrom, cutTo = {}, {}          -- kept between calls
local function Tail(c, n)
  local newest = {}
  local log = type(c.log) == "table" and c.log or {}
  for i = #log, 1, -1 do
    if #newest >= n then break end
    newest[#newest + 1] = log[i]
  end
  local blocks = type(c.blocks) == "table" and c.blocks or {}
  for b = #blocks, 1, -1 do
    if #newest >= n then break end
    -- where each line starts and ends, as numbers: only the lines wanted become strings
    local block, count = tostring(blocks[b]), 0
    for from, to in block:gmatch("()[^\n]+()") do
      count = count + 1
      cutFrom[count], cutTo[count] = from, to
    end
    for i = count, 1, -1 do
      if #newest >= n then break end
      newest[#newest + 1] = block:sub(cutFrom[i], cutTo[i] - 1)
    end
  end
  local out = {}
  for i = #newest, 1, -1 do out[#out + 1] = newest[i] end
  return out
end

local function HasLines(c)
  return (type(c.log) == "table" and #c.log > 0) or (type(c.blocks) == "table" and #c.blocks > 0)
end

-- Called for every record that enters a conversation (live or backfilled).
function ns.ArchiveAdd(conv, rec)
  if rec.secret or ns.noArchive then return end
  if type(rec.ts) ~= "number" then return end
  local a = Arch()
  local key = ns.ArchiveKey(conv)
  local c = a.convs[key]
  if not c then
    c = { label = conv.label, log = {} }
    a.convs[key] = c
  end
  if type(c.log) ~= "table" then c.log = {} end
  c.label = conv.label
  if conv.battleTag then
    c.battleTag, c.label, c.who = conv.battleTag, conv.battleTag:match("^[^#]+") or conv.battleTag, nil
  elseif conv.who then
    c.who = conv.who
  end
  if conv.chIndex then c.idx = conv.chIndex end
  c.closed = nil
  c.log[#c.log + 1] = Serialize(rec)
end

-- A conversation was (re)created: bring its saved tail back into memory.
function ns.ArchiveLoad(conv)
  local convs = Arch().convs
  local key = ns.ArchiveKey(conv)
  if key:find("^w:|k") then return end     -- keyed by a name code: whoever that was, it may not be them
  local c = convs[key]
  local log = c and Tail(c, LOAD_MAX) or {}
  -- Channels used to be saved under their full name ("ch:trade - city"); pick those lines up
  -- too, merged by time. They stay where they are (nothing is moved or deleted).
  if key:find("^ch:") then
    local prefix = key .. " - "
    local mixed
    for k, other in pairs(convs) do
      if k:sub(1, #prefix) == prefix and HasLines(other) then
        for _, line in ipairs(Tail(other, LOAD_MAX)) do log[#log + 1] = line end
        mixed = true
        other.closed = nil
      end
    end
    if mixed then
      -- by time; lines from the same second keep the order they were collected in
      local at, when = {}, {}
      for i = 1, #log do at[i], when[i] = i, tonumber(log[i]:match("^(%d+)")) or 0 end
      table.sort(at, function(a, b)
        if when[a] ~= when[b] then return when[a] < when[b] end
        return a < b
      end)
      local ordered = {}
      for i = 1, #at do ordered[i] = log[at[i]] end
      log = ordered
    end
  end
  if c then c.closed = nil end
  local n = #log
  local h = conv.history
  local resplit, class, level = {}, {}, {}
  for i = math.max(1, n - LOAD_MAX + 1), n do
    local rec = Deserialize(log[i])
    if rec then
      ns.seq = ns.seq + 1
      rec.seq = ns.seq
      rec.convKey = conv.key
      if conv.battleTag and rec.kind == "speech" and not rec.mine then rec.author = conv.label end
      if ns.Resplit(rec) then resplit[#resplit + 1] = rec end
      if rec.kind == "speech" then
        class[rec.author] = rec.class or class[rec.author]
        level[rec.author] = rec.level or level[rec.author]
      end
      h[#h + 1] = rec
    end
  end
  -- an unsplit line carried no class or level: take them from the same person's other messages
  for _, rec in ipairs(resplit) do
    rec.class = rec.class or class[rec.author]
    rec.level = rec.level or level[rec.author]
  end
end

-- ---------------------------------------------------------------------------
-- Searching everything saved
-- ---------------------------------------------------------------------------
-- A conversation's saved lines in pieces, newest first: the loose lines, then each block.
local function Pieces(c)
  local out = {}
  if type(c.log) == "table" and #c.log > 0 then out[1] = c.log end
  local blocks = type(c.blocks) == "table" and c.blocks or {}
  for b = #blocks, 1, -1 do out[#out + 1] = blocks[b] end
  return out
end

local function LinesOf(piece)
  if type(piece) == "table" then return piece end
  local lines = {}
  for line in tostring(piece):gmatch("[^\n]+") do lines[#lines + 1] = line end
  return lines
end

local function Saved(c, line)
  local rec = Deserialize(line)
  if not rec then return nil end
  if c.battleTag and rec.kind == "speech" and not rec.mine then rec.author = c.label end
  ns.Resplit(rec)
  return rec
end

-- Look for lines holding every word of `query`. `only` limits it to those conversations.
-- Call Step(pieces) until it says it is done, then Results(): the newest `limit` matches,
-- oldest first, and whether there were more.
function ns.SearchStart(query, only, limit)
  local words = {}
  for w in lower(query or ""):gmatch("%S+") do words[#words + 1] = w end
  if #words == 0 then return nil end
  local first = words[1]                     -- the longest word rules most lines out
  for _, w in ipairs(words) do if #w > #first then first = w end end

  local todo = {}
  for saved, c in pairs(Arch().convs) do
    -- channels once saved under their full name belong to the channel
    local key = saved:find("^ch:") and saved:match("^(.-) %- ") or saved
    if not only or only[key] then
      local found = { n = 0 }
      for _, piece in ipairs(Pieces(c)) do
        todo[#todo + 1] = { saved = saved, key = key, c = c, piece = piece, found = found }
      end
    end
  end

  local hits, at, more = {}, 0, false

  local function Matches(rec)
    local text = rec.kind == "speech" and ((rec.author or "") .. ": " .. rec.text) or rec.text
    text = lower(ns.StripEscapes(text))
    for _, w in ipairs(words) do
      if not text:find(w, 1, true) then return false end
    end
    return true
  end

  local job = { words = words }

  function job.Step(budget)
    while budget > 0 and at < #todo do
      at, budget = at + 1, budget - 1
      local t = todo[at]
      if type(t.piece) == "table" or lower(t.piece):find(first, 1, true) then
        local lines = LinesOf(t.piece)
        for i = #lines, 1, -1 do
          if lower(lines[i]):find(first, 1, true) then
            local rec = Saved(t.c, lines[i])
            -- feed copies would list a message twice, unless that feed is what you search
            if rec and (only or not rec.from) and Matches(rec) then
              if t.found.n >= limit then
                more = true
                break
              end
              t.found.n = t.found.n + 1
              hits[#hits + 1] = { rec = rec, key = t.key, saved = t.saved, line = lines[i], n = #hits }
            end
          end
        end
      end
    end
    return at >= #todo
  end

  function job.Results()
    table.sort(hits, function(a, b)
      if a.rec.ts ~= b.rec.ts then return a.rec.ts < b.rec.ts end
      return a.n > b.n                       -- found newest first
    end)
    local out = {}
    for i = math.max(1, #hits - limit + 1), #hits do out[#out + 1] = hits[i] end
    return out, more or #hits > limit
  end

  return job
end

-- Up to `n` lines either side of a saved line: the records, oldest first, and its place.
function ns.SearchAround(saved, line, n)
  local c = Arch().convs[saved]
  if not c then return {} end
  local newer, older, found = {}, {}, false
  for _, piece in ipairs(Pieces(c)) do
    local lines = LinesOf(piece)
    for i = #lines, 1, -1 do
      if found then
        if #older >= n then break end
        older[#older + 1] = lines[i]
      elseif lines[i] == line then
        found = true
      else
        newer[#newer + 1] = lines[i]
        if #newer > n then table.remove(newer, 1) end
      end
    end
    if found and #older >= n then break end
  end
  if not found then return {} end
  local out, at = {}, nil
  for i = #older, 1, -1 do out[#out + 1] = Saved(c, older[i]) end
  out[#out + 1] = Saved(c, line)
  at = #out
  for i = #newer, 1, -1 do out[#out + 1] = Saved(c, newer[i]) end
  return out, at
end

-- Closing a whisper tab only hides it; the saved text stays and comes back if
-- that person writes again.
function ns.ArchiveClose(conv)
  local c = Arch().convs[ns.ArchiveKey(conv)]
  if c then c.closed = true end
end

-- Group chats you closed (per character). Kept apart from the saved text, because a
-- group chat can be closed before anything was ever said in it.
function ns.IsShut(key)
  local shut = Arch().shut
  return shut ~= nil and shut[key] == true
end

function ns.SetShut(key, on)
  local a = Arch()
  if on then
    a.shut = a.shut or {}
    a.shut[key] = true
  elseif a.shut then
    a.shut[key] = nil
    if not next(a.shut) then a.shut = nil end
  end
end

-- You left the group: the next one starts with its chat showing.
function ns.ClearShut()
  Arch().shut = nil
end

-- Whisper tabs from earlier sessions that were not closed.
function ns.RestoreWhispers()
  for key, c in pairs(Arch().convs) do
    if key:find("^w:") and not c.closed then
      if type(c.battleTag) == "string" then
        ns.BNetConv(c.battleTag)
      elseif type(c.who) == "string" and c.who ~= "" and not c.who:find("|K", 1, true) then
        ns.WhisperConv(c.who)
      end
    end
  end
end

-- After /reload Blizzard's frames can still hold lines we already archived.
-- True when this backfilled record is already the saved tail of its conversation.
function ns.ArchiveIsDup(conv, rec)
  local h = conv.history
  local now = time()
  local mine = ns.StableText(rec.kind == "speech" and rec.body or rec.text)
  for i = #h, math.max(1, #h - 40), -1 do
    local o = h[i]
    if o.old == "saved" and now - (o.ts or 0) < 600 then
      local theirs = o.kind == "speech" and o.body or o.text
      if theirs == mine and (o.author == rec.author or conv.battleTag) then return true end
    end
  end
  return false
end

function ns.ArchiveStats()
  local convs, lines, bytes = 0, 0, 0
  for _, c in pairs(Arch().convs) do
    convs = convs + 1
    if type(c.log) == "table" then
      lines = lines + #c.log
      for i = 1, #c.log do bytes = bytes + #c.log[i] end
    end
    if type(c.blocks) == "table" then
      for i = 1, #c.blocks do
        lines = lines + LinesIn(c.blocks[i])
        bytes = bytes + #c.blocks[i]
      end
    end
  end
  return convs, lines, bytes
end

-- ---------------------------------------------------------------------------
-- The Archive. Chat older than a day moves, at logout, into the Blizzcord_Archive addon: a
-- separate load-on-demand addon whose saved file is only in memory when it is loaded. Blizzcord
-- keeps just the last day (so logging in is light) and loads the Archive when you open it, and
-- for a moment at logout to add to it (an addon can only save a file it has loaded).
--
-- Nothing is ever removed from here until the Archive is seen to hold it: a batch moved at one
-- logout stays here as "pending" and is let go at the next logout or /reload, once the
-- Archive, loaded again from its saved file, lists the batch. If it does not, the batch is added
-- again (a batch can never be added twice).
-- ---------------------------------------------------------------------------
local ARCHIVE_ADDON = "Blizzcord_Archive"
local KEEP_SECONDS = 24 * 60 * 60
local KEEP_LINES = 30            -- a quiet chat still keeps its newest lines, so it never comes back empty

local function LineTime(line) return tonumber(line:match("^(%d+)")) end

-- Every saved line of a conversation, oldest first.
local function EachLine(c, fn)
  local blocks = type(c.blocks) == "table" and c.blocks or {}
  for i = 1, #blocks do
    for line in tostring(blocks[i]):gmatch("[^\n]+") do fn(line) end
  end
  local log = type(c.log) == "table" and c.log or {}
  for i = 1, #log do fn(log[i]) end
end
ns.ArchiveEachLine = EachLine
ns.ArchiveParse = Deserialize

local function Store()
  local s = _G.BlizzcordArchive
  if type(s) ~= "table" then return nil end
  if type(s.days) ~= "table" then s.days = {} end
  if type(s.convs) ~= "table" then s.convs = {} end
  if type(s.batches) ~= "table" then s.batches = {} end
  s.version = 1
  return s
end

-- The Archive's saved table, loading its addon if it is installed and enabled. Returns nil and
-- the reason when it cannot be had.
function ns.LoadArchive()
  local s = Store()
  if s then return s end
  local load = (_G.C_AddOns and C_AddOns.LoadAddOn) or _G.LoadAddOn
  if not load then return nil, "this game cannot load addons on demand" end
  local ok, loaded, reason = pcall(load, ARCHIVE_ADDON)
  if not ok then return nil, tostring(loaded) end
  s = Store()
  if s then return s end
  return nil, reason and tostring(reason) or "it is not installed"
end

-- Open (or close) the Archive window, loading the Archive addon first. Forever only for now.
function ns.ToggleArchive()
  local store, why = ns.LoadArchive()
  if not store then
    ns.Print("the Archive is not available (" .. tostring(why) .. "). Install the Blizzcord_Archive folder next to Blizzcord and make sure it is enabled in the addon list.")
    return
  end
  if ns.ArchiveView then
    ns.ArchiveView.Toggle()
  else
    ns.Print("the Archive loaded, but its window did not. Reinstall the Blizzcord_Archive folder.")
  end
end

local function Blocks(lines)
  local out, from = {}, 1
  while from <= #lines do
    out[#out + 1] = concat(lines, "\n", from, math.min(from + BLOCK - 1, #lines))
    from = from + BLOCK
  end
  return out
end

-- Adds a batch to the Archive. All the new text is built first and only then put in place, so
-- a batch is either all there or not there at all. Returns the lines added, or nil if the batch
-- is not what it says it is.
local function Apply(store, batch)
  if store.batches[batch.id] then return 0 end
  local fresh, added = {}, 0
  for key, blocks in pairs(batch.lines) do
    for _, block in ipairs(blocks) do
      for line in block:gmatch("[^\n]+") do
        local ts = LineTime(line)
        if ts then
          local day = date("%Y-%m-%d", ts)
          local d = fresh[day]
          if not d then d = {}; fresh[day] = d end
          local t = d[key]
          if not t then t = {}; d[key] = t end
          t[#t + 1] = line
          added = added + 1
        end
      end
    end
  end
  if added ~= batch.n then return nil end
  local built = {}
  for day, byKey in pairs(fresh) do
    local into = store.days[day]
    local row = {}
    for key, t in pairs(byKey) do
      local old = into and into[key]
      row[key] = old and (old .. "\n" .. concat(t, "\n")) or concat(t, "\n")
    end
    built[day] = row
  end
  -- in place
  for day, row in pairs(built) do
    local into = store.days[day]
    if not into then into = {}; store.days[day] = into end
    for key, text in pairs(row) do into[key] = text end
  end
  for key, meta in pairs(batch.meta or {}) do
    local m = store.convs[key] or {}
    m.label, m.who, m.battleTag, m.idx = meta.label, meta.who, meta.battleTag, meta.idx
    store.convs[key] = m
  end
  store.batches[batch.id] = added
  return added
end

-- Called at logout and /reload, before the lines are packed. Anything that goes wrong leaves
-- every line where it was.
function ns.ArchiveRotate(now)
  if not (ns.IS_FOREVER and ns.cfg.archiveRotate ~= false) then return end
  local a = Arch()
  local cutoff = (now or time()) - KEEP_SECONDS

  -- what would move; nothing is changed yet
  local plan, total = {}, 0
  for key, c in pairs(a.convs) do
    local all, old, keep = {}, {}, {}
    EachLine(c, function(line) all[#all + 1] = line end)
    local newest = #all - KEEP_LINES            -- lines after this place always stay
    for i = 1, #all do
      local ts = LineTime(all[i])
      if ts and ts < cutoff and i <= newest then old[#old + 1] = all[i] else keep[#keep + 1] = all[i] end
    end
    if #old > 0 then
      plan[key] = { old = old, keep = keep }
      total = total + #old
    end
  end
  if type(a.pending) ~= "table" then a.pending = nil end
  if total == 0 and not a.pending then return end

  local store = ns.LoadArchive()
  if not store then return end                      -- not installed or not enabled: everything stays

  -- the batches from earlier: seen in the Archive now (let go), or added again
  if a.pending then
    local still = {}
    for _, batch in ipairs(a.pending) do
      if not store.batches[batch.id] then
        Apply(store, batch)                     -- put back (or, if it will not go, kept as it is)
        still[#still + 1] = batch
      end
    end
    a.pending = #still > 0 and still or nil
  end

  if total == 0 then return end
  local batch = { id = format("%d-%d", time(), math.random(1, 999999)), n = total, meta = {}, lines = {} }
  for key, p in pairs(plan) do
    local c = a.convs[key]
    batch.lines[key] = Blocks(p.old)
    batch.meta[key] = { label = c.label, who = c.who, battleTag = c.battleTag, idx = c.idx }
  end
  if not Apply(store, batch) then return end        -- the Archive was not changed

  -- it is there: only now does this side let go of the old lines (the batch stays as pending)
  for key, p in pairs(plan) do
    local c = a.convs[key]
    c.log, c.blocks = p.keep, nil               -- the conversation itself (its tab, its name) stays
  end
  a.pending = a.pending or {}
  a.pending[#a.pending + 1] = batch
  a.archivedLines = (a.archivedLines or 0) + total
end

-- Erase this character's saved chat (and its reactions), the Archive too. Only ever done at a
-- real logout, and only when "Clear saved chat when I log out" is switched on (Settings > Chat;
-- off by default).
function ns.ArchiveWipe()
  local a = Arch()
  a.convs = {}
  a.reactions = nil
  a.pending, a.archivedLines = nil, nil
  local store = ns.LoadArchive()
  if store then store.days, store.convs, store.batches = {}, {}, {} end
end

-- The game says PLAYER_LOGOUT for /reload too: notice a reload so it never counts.
local reloading = false
local function NoteReload() reloading = true end
if _G.hooksecurefunc then
  if _G.ReloadUI then pcall(hooksecurefunc, "ReloadUI", NoteReload) end
  if _G.C_UI and C_UI.Reload then pcall(hooksecurefunc, C_UI, "Reload", NoteReload) end
end

local saver = CreateFrame("Frame")
saver:RegisterEvent("PLAYER_LOGOUT")        -- also fires on /reload
saver:SetScript("OnEvent", function()
  if ns.cfg.clearOnLogout and not reloading then
    ns.Safe(ns.ArchiveWipe)
  else
    ns.Safe(ns.ArchiveRotate, time())
    ns.Safe(ns.ArchivePack)
  end
end)

-- The channels the user had selected (restored at login).
function ns.SelectionSave(active, keys)
  Arch().sel = { active = active, keys = keys }
end

function ns.SelectionLoad()
  local s = Arch().sel
  if type(s) == "table" and type(s.keys) == "table" and #s.keys > 0 then return s end
  return nil
end

-- Remembered send target per selection ("guild", "ch2+guild", ...).
function ns.SendGet(sig)
  local v = Arch().send[sig]
  return type(v) == "string" and v or nil
end

function ns.SendSet(sig, value)
  Arch().send[sig] = value
end

-- Nothing is aimed there any more (a channel you left).
function ns.SendDropTarget(target)
  local send = Arch().send
  for sig, value in pairs(send) do
    if value == target then send[sig] = nil end
  end
end
