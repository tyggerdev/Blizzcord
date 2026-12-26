-- Blizzcord / Core
-- Namespace, hardcoded defaults (SavedVariables are only a bonus: this client
-- reads them back unreliably, so every default lives in code), small helpers.

local _, ns = ...
_G.Blizzcord = ns

ns.VERSION = "1.8.7"
ns.issecret = _G.issecretvalue or function() return false end

ns.DEFAULTS = {
  theme        = "dark",      -- a key of ns.THEMES (Themes.lua, CustomTheme.lua)
  custom       = {},          -- your own theme's colors (CustomTheme.lua); empty until you build one
  saved        = {},          -- themes you named and saved, in the order saved
  layout       = "line",      -- grouped | line (new users get line; see ns.KeepOldLook)
  inputStyle   = "pill",      -- the input line: pill (a taller rounded line) | plain (a flat strip)
  shape        = "round",     -- the window's look: round (always, in the game) | square (tests only)
  scale        = 1,           -- window size, 0.7 to 1.5
  smoothMs     = 200,         -- how long a new line takes to glide in, in milliseconds
  smooth       = true,        -- new chat glides into place (Settings > Chat)
  flowDown     = false,       -- new chat comes in at the top and flows down (Settings > Chat)
  flowSkipActivity = false,   -- leave the activity panel out of that (Developer)
  flowSkipSecond = false,     -- leave the second window out of that (Developer)
  inputTop     = false,       -- the input line on top and the title bar at the bottom (Settings > Window)
  ownCaret     = true,       -- draw our own blinking typing cursor on the input line (Settings > Chat)
  middleClose  = false,       -- middle-click on a chat in the list closes it (Settings > Chat)
  clearOnLogout = false,      -- erase the saved chat each time you log out (never on /reload)
  archiveRotate = true,       -- Forever: chat older than a day moves into the Archive addon at logout
  separator    = "gap",       -- between speakers: none | line | gap | name | bar
  rail         = true,        -- channel list expanded
  members      = false,       -- member panel shown
  topDrawer    = false,       -- the drawer that rolls up from the title bar (Settings > Window)
  topOpen      = false,       -- ... rolled out
  panelSide    = "auto",      -- search and recent speakers open: "auto" (where there is room), "right", "left"
  activityEdge = "auto",      -- the activity panel: "auto" (above, or below with no room), "top", "bottom"
  topHeight    = 140,         -- ... how tall, as you dragged it
  topFeeds     = { loot = true, system = true },   -- ... what it shows ("whispers" = all of them)
  minimized    = false,
  instMode     = false,       -- Settings > Instance: change the window while inside, restore on leaving
  instKinds    = { party = true, raid = true },    -- ... where: party (dungeons) | raid | pvp | group (any party) | raidgroup (any raid group)
  instMinimize = true,        -- ... minimize the window
  instDrawer   = true,        -- ... open the top drawer, showing its own feeds:
  instFeeds    = { party = true, raid = true, instance = true, whispers = true, boss = true },
  fade         = false,      -- fade the window chrome when idle (off by default)
  fadeDelay    = 5,           -- seconds without mouse / typing before idle
  idleAlpha    = 0.25,        -- how visible the whole window stays while idle: 0 = gone, 1 = not faded
  idleMinimize = false,       -- idle minimizes the window (and wake restores it)
  idleCollapse = false,       -- idle collapses the channel list, wake expands it again
  idleOn       = true,        -- the switch in the title bar: off ignores everything on the Idle tab
  toastSec     = 6,           -- 0 = stay until clicked
  toastSpot    = {},          -- where pop-ups appear: empty = on the chat window, or { x =, y = }
  second       = false,       -- a second window you can put anywhere (SecondWindow.lua)
  secondFeeds  = {},          -- what shows in it
  secondName   = "",          -- your name for it (right-click its title); "" = what shows in it
  secondBox    = {},          -- where it is: { x =, y =, w =, h = }; empty = beside the main window
  bgAlpha      = -1,          -- -1 = use the theme's own value
  iconStyle    = "auto",      -- auto (follows theme) | modern | midnight   (own sheets: later)
  width        = 520,
  height       = 320,
  fontSize     = 13,
  x            = 15,          -- window BOTTOMLEFT offset from UIParent BOTTOMLEFT
  y            = 165,
  imStyle      = true,        -- ask for the IM chat style so the input line is always shown
  hideStock    = true,        -- hide Blizzard's chat frames (alpha + mouse only)
  wakeOnMessage = true,
  wakeFor      = { whispers = true, guild = true, mentions = true },   -- what ends idle when it arrives
  fancy        = true,        -- tinted inline texture for the mention bar (turn off if it prints as text)
  font         = "Default",   -- a name from ns.FontList()
  showIcon     = true,        -- class icon in front of names
  showLevel    = true,        -- (level) in front of names
  locked       = false,       -- window can't be moved or resized
  hidden       = {},          -- [conversation key] = true: not shown in the channel list
  order        = {},          -- [conversation key] = position chosen by the user
  muted        = {},          -- [conversation key] = true: no glow, count or wake-up
  chatColors   = {},          -- [conversation key] = "rrggbb": its own color (right-click it)
  firstNames   = true,        -- the channel list shows whispers by first name (Forever)
  collapsed    = {},          -- [category name] = true: folded away in the channel list
  feeds        = {},          -- [feed rule id] = destination (see Bridge.lua)
  mentionFeed  = true,        -- a Mentions feed: copies of messages with your name
  watchFeed    = true,        -- a Watch feed: copies of public messages with your alert words
  customFeeds  = {},          -- your own feeds: { { id =, name =, keys = { [conversation] = true } } }
  feedSeq      = 0,           -- the last id given to one
  multiKey     = "ctrl",      -- hold this and click a channel to add it to the view: ctrl | shift | alt
  channelTips  = true,        -- tooltips on the channel list
  recall       = true,        -- Up / Down in the input line bring back messages and commands
  reactions    = true,        -- react to messages (hidden addon messages, Blizzcord users only)
  facePics     = true,        -- show typed faces like :) as pictures (the text is what is sent)
  popWhisper   = true,        -- alerts: a pop-up and / or a sound for each kind
  popName      = true,
  popWords     = false,
  popRaid      = true,
  sndWhisper   = false,
  sndName      = false,
  sndWords     = false,
  sndRaid      = false,
  alertWords   = "",          -- comma separated
  alertSound   = "Map ping",  -- a name from ns.SoundList()
  quietCombat  = false,       -- no pop-ups or sounds while fighting
  quietInstance = false,      -- ... or inside dungeons and raids
  settingsTab  = "look",
  barWhisper   = "ff80ff",    -- the entry on a bar addon (Broker.lua): the color of each number
  barGuild     = "40ff40",
  barChannel   = "ffffff",
  barPicks     = {},          -- what counts there: [pick] = true / false; unset = Broker.lua's choice
}

local cfg = setmetatable({}, { __index = ns.DEFAULTS })
ns.cfg = cfg

ns.stats = { bridged = 0, lines = 0, dupes = 0, errors = 0 }

local PREFIX = "|cff7aa2ffBlizzcord|r: "
function ns.Print(msg)
  print(PREFIX .. tostring(msg))
end

function ns.Set(key, value)
  cfg[key] = value
  if type(BlizzcordDB) ~= "table" then BlizzcordDB = {} end
  BlizzcordDB[key] = value
end

-- Table settings are replaced, never edited in place (the defaults must stay as they are).
function ns.SetEntry(key, entry, value)
  local t = {}
  for k, v in pairs(cfg[key]) do t[k] = v end
  t[entry] = value
  ns.Set(key, t)
end

-- New users start with one-line messages and a gap between speakers. Anyone who was
-- already using Blizzcord, and never chose a layout, keeps the one they had.
local function KeepOldLook()
  local used = type(BlizzcordHistory) == "table" or (type(BlizzcordDB) == "table" and next(BlizzcordDB) ~= nil)
  if type(BlizzcordDB) ~= "table" then BlizzcordDB = {} end
  if BlizzcordDB.startLook then return end      -- settled once, on the first load that gets here
  BlizzcordDB.startLook = true
  if used then
    if BlizzcordDB.layout == nil then BlizzcordDB.layout = "grouped" end
    if BlizzcordDB.separator == nil then BlizzcordDB.separator = "none" end
  else
    -- A new install: of the ready-made feeds only Loot & rewards and System are listed, and
    -- a feed of your own gathers what the others would have shown.
    BlizzcordDB.hidden = { mentions = true, watch = true, boss = true, quests = true, rolls = true, auction = true }
    BlizzcordDB.customFeeds = { { id = 1, name = "Activity",
      keys = { loot = true, system = true, quests = true, rolls = true, boss = true, auction = true } } }
    BlizzcordDB.feedSeq = 1
  end
end

function ns.LoadSaved()
  KeepOldLook()
  -- Fading used to fold the list with it unless that was switched off: keep it for those
  -- who fade, now that folding has its own choice (and is off unless chosen).
  if BlizzcordDB.fade == true and BlizzcordDB.idleCollapse == nil then BlizzcordDB.idleCollapse = true end
  -- The idle opacity used to leave the text alone (0 = text only). It fades the text as well
  -- now, so that old 0 becomes a low but visible value, once.
  if BlizzcordDB.idleAlpha == 0 and not BlizzcordDB.idleAlphaFades then BlizzcordDB.idleAlpha = 0.2 end
  BlizzcordDB.idleAlphaFades = true
  for k, v in pairs(BlizzcordDB) do
    local d = ns.DEFAULTS[k]
    if d ~= nil and type(v) == type(d) and k ~= "shape" and k ~= "inputStyle" then cfg[k] = v end   -- always rounded
  end
end

-- Run fn, count and (once per distinct message) print a Lua error instead of
-- letting it escape into Blizzard's chat pipeline.
local lastErr
function ns.Safe(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then
    ns.stats.errors = ns.stats.errors + 1
    if err ~= lastErr then
      lastErr = err
      ns.lastError = err
      print("|cffff5555Blizzcord error:|r " .. tostring(err))
    end
  end
  return ok
end

-- ---------------------------------------------------------------------------
-- WoW Forever names: no realms, but every character has a surname.
-- UnitName hands the surname back as its second value (retail: the realm) and
-- Blizzard's own frames show "First Last" joined by a separator constant.
-- Only the interface number tells the clients apart: retail has the surname API too.
-- ---------------------------------------------------------------------------
do
  local iface = select(4, GetBuildInfo())
  ns.IS_FOREVER = (_G.EUI_CLIENT_FOREVER == true)
    or (type(iface) == "number" and iface >= 16000 and iface < 20000)
end

ns.SEP = (_G.Constants and Constants.CharacterNameSeparatorConsts
  and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR) or " "

-- First name + surname as one display string (retail: the name unchanged).
function ns.WithSurname(name, surname)
  if not ns.IS_FOREVER then return name end
  if type(name) ~= "string" or type(surname) ~= "string" then return name end
  if ns.issecret(name) or ns.issecret(surname) or surname == "" then return name end
  local tail = ns.SEP .. surname
  if name:sub(-#tail) == tail then return name end
  return name .. tail
end

-- Full display name of a unit ("First Last" on Forever). Secret names pass whole.
function ns.UnitFull(unit)
  local fn = (unit == "player" and _G.UnitNameUnmodified) or UnitName
  local name, surname = fn(unit)
  return ns.WithSurname(name, surname), name
end

-- Where there are realms, a whisper to someone from another realm needs "Name-Realm".
-- Returns nil when the plain name is enough (and always on Forever).
function ns.RealmName(unit)
  if ns.IS_FOREVER then return nil end
  local name, realm = UnitName(unit)
  if type(name) ~= "string" or type(realm) ~= "string" then return nil end
  if ns.issecret(name) or ns.issecret(realm) or realm == "" then return nil end
  return name .. "-" .. realm:gsub("[%s%-]", "")
end

-- The same from a chat line's player link ("player:Name-Realm:123:SAY").
function ns.LinkName(link)
  if ns.IS_FOREVER or type(link) ~= "string" then return nil end
  return link:match("^player:([^:]+)")
end

function ns.Hex2RGB(hex)
  local r = tonumber(hex:sub(1, 2), 16) or 255
  local g = tonumber(hex:sub(3, 4), 16) or 255
  local b = tonumber(hex:sub(5, 6), 16) or 255
  return r / 255, g / 255, b / 255
end

function ns.RGB2Hex(r, g, b)
  return string.format("%02x%02x%02x",
    math.floor((r or 1) * 255 + 0.5), math.floor((g or 1) * 255 + 0.5), math.floor((b or 1) * 255 + 0.5))
end
