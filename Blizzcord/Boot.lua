-- Blizzcord / Boot
-- Load order, events, slash commands, the /blizzcord test generator.

local ADDON, ns = ...
local cfg = ns.cfg
local W = ns.W
local format = string.format

-- ---------------------------------------------------------------------------
-- Instance mode (Settings > Instance): inside a dungeon, raid or battleground the window
-- minimizes and the top drawer shows its own feeds; leaving puts things back. The saved
-- window and drawer settings are never changed, so logging out inside loses nothing.
-- ---------------------------------------------------------------------------
local KINDS = { party = "party", scenario = "party", raid = "raid", pvp = "pvp", arena = "pvp" }

local testKind          -- set by the "Enter instance" test button, until you leave or travel

local function InstanceKind()
  if testKind then return testKind end
  if not IsInInstance then return nil end
  local inside, kind = IsInInstance()
  return inside and KINDS[kind] or nil
end

-- Being in a group counts as well, wherever you are, when it is switched on in the settings:
-- "group" is a party, "raidgroup" a raid group.
local function GroupKind()
  if IsInRaid and IsInRaid() then return "raidgroup" end
  if IsInGroup and IsInGroup() then return "group" end
  return nil
end

local function LeaveInstance()
  local was = W.inst
  if not was then return end
  W.inst = nil
  if was.minimized ~= nil then ns.SetMinimized(was.minimized, false, true) end
  if was.drawer then ns.TopDrawerInstance(false) end
end

local function EnterInstance()
  ns.Wake()                      -- idle (faded, folded or minimized) ends first, so that is not what gets saved
  W.inst = { drawer = cfg.instDrawer }
  if cfg.instMinimize then
    W.inst.minimized = W.minimized
    ns.SetMinimized(true, false, true)
  end
  if cfg.instDrawer then ns.TopDrawerInstance(true) end   -- after minimizing: it sits on the title bar
end

-- `changed`: the instance settings were edited, so start again from your usual setup.
-- `travelled`: you really changed place, which ends a test.
function ns.UpdateInstance(changed, travelled)
  if not W.win then return end
  if travelled then testKind = nil end
  local kind = cfg.instMode and InstanceKind()
  local want = kind and cfg.instKinds[kind]
  if cfg.instMode and not want and not testKind then
    local grouped = GroupKind()
    want = grouped and cfg.instKinds[grouped]
  end
  if W.inst and (changed or not want) then LeaveInstance() end
  if want and not W.inst then EnterInstance() end
end

-- Changing place is checked once the loading screen has gone, so the slide is seen.
local loading = false

local function Travelled()
  if not loading then ns.Safe(ns.UpdateInstance, false, true) end
end

-- ---------------------------------------------------------------------------
-- Startup
-- ---------------------------------------------------------------------------
local booted = false

local function Boot()
  if booted then return end
  booted = true
  ns.RefreshIdentity()
  ns.Safe(ns.RefreshLooks)        -- the match and custom themes must exist before the window is colored

  local ok = ns.Safe(ns.BuildWindow)
  if not ok then
    ns.Print("the window failed to build; Blizzard's chat stays visible. Error: " .. tostring(ns.lastError))
    return
  end

  ns.EnsureBaseline()                 -- conversations come back with their saved history
  ns.Safe(ns.RestoreWhispers)         -- whisper tabs from earlier sessions
  ns.Safe(ns.InstallBridges)
  ns.RequestRoster()                  -- guild levels
  ns.ScanGroup()

  -- Blizzard's own edit box lives in our composer; IM style keeps it shown.
  ns.Safe(ns.SetupEditBoxes)
  if cfg.imStyle and GetCVar and SetCVar and GetCVar("chatStyle") ~= "im" and not InCombatLockdown() then
    SetCVar("chatStyle", "im")
    ns.Print("chat input style set to IM (the input line stays visible). Type /reload once to apply it.")
  end

  if cfg.hideStock then ns.Safe(ns.HideStock, true) end

  -- Start on Guild when the character has a guild, otherwise on System.
  -- The default is whatever was selected last time. Channels can join a moment after login, so
  -- the ones that exist now show at once and the rest are added as they appear. Only a character
  -- with nothing saved starts on Guild (System if it has no guild).
  W.pendingSel = ns.SelectionLoad()
  if not (W.pendingSel and ns.RestoreSelection(false, true)) then
    ns.SetActive(ns.convs["guild"] and "guild" or "system", true)
  end
  C_Timer.After(10, function() ns.Safe(ns.RestoreSelection, true) end)
  ns.ApplyTheme()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("PLAYER_GUILD_UPDATE")
ev:RegisterEvent("CHANNEL_UI_UPDATE")
ev:RegisterEvent("UPDATE_CHAT_WINDOWS")
ev:RegisterEvent("CHAT_MSG_CHANNEL_NOTICE")     -- joined / left a channel (Trade in a city)
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("GUILD_ROSTER_UPDATE")
ev:RegisterEvent("PLAYER_LEVEL_UP")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
ev:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
pcall(ev.RegisterEvent, ev, "LOADING_SCREEN_ENABLED")     -- registering an unknown event errors
pcall(ev.RegisterEvent, ev, "LOADING_SCREEN_DISABLED")
pcall(ev.RegisterEvent, ev, "GROUP_LEFT")
ev:SetScript("OnEvent", function(_, event, arg1)
  if event == "LOADING_SCREEN_ENABLED" then
    loading = true
  elseif event == "LOADING_SCREEN_DISABLED" then
    loading = false
    C_Timer.After(0.3, Travelled)
  elseif event == "ADDON_LOADED" then
    if arg1 == ADDON then ns.LoadSaved() end
  elseif event == "PLAYER_LOGIN" then
    Boot()
  elseif not booted then
    return
  elseif event == "PLAYER_ENTERING_WORLD" then
    ns.RefreshIdentity()
    ns.Safe(ns.InstallBridges)
    ns.EnsureBaseline()
    ns.MaybeDefaultGuild()
    C_Timer.After(1.5, Travelled)       -- in case no loading screen event follows
    -- late passes: some chat windows open a moment after login, guild info can arrive late
    local function late()
      ns.Safe(ns.InstallBridges); ns.EnsureBaseline(); ns.RestoreSelection(false)
      ns.MaybeDefaultGuild(); ns.RequestRoster()
    end
    C_Timer.After(2, late)
    C_Timer.After(6, late)
    -- a group that ended while you were away doesn't keep its chat closed
    C_Timer.After(10, function()
      if not (IsInGroup and IsInGroup()) then ns.Safe(ns.ClearShut) end
    end)
  elseif event == "GROUP_LEFT" then
    ns.Safe(ns.ClearShut)
  elseif event == "UPDATE_CHAT_WINDOWS" or event == "CHANNEL_UI_UPDATE" then
    ns.Safe(ns.InstallBridges)
    ns.EnsureBaseline()
    ns.RestoreSelection(false)
  elseif event == "CHAT_MSG_CHANNEL_NOTICE" or event == "ZONE_CHANGED_NEW_AREA" then
    if event == "ZONE_CHANGED_NEW_AREA" then C_Timer.After(0.3, Travelled) end
    -- the channel list updates a moment after the notice / zone change
    C_Timer.After(0.5, function()
      ns.Safe(ns.EnsureBaseline)
      ns.RestoreSelection(false)
    end)
  elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_GUILD_UPDATE" then
    ns.EnsureBaseline()
    ns.MaybeDefaultGuild()
    if event == "GROUP_ROSTER_UPDATE" then
      pcall(ns.ScanGroup)
      if cfg.instMode and not loading then ns.Safe(ns.UpdateInstance) end   -- joined or left a group
    end
    if W.membersShown then W.railDirty = true end
  elseif event == "GUILD_ROSTER_UPDATE" then
    pcall(ns.ScanGuild)
    if W.membersShown then W.railDirty = true end
    ns.UpdateHeader()
  elseif event == "PLAYER_LEVEL_UP" then
    ns.RefreshIdentity()
  elseif event == "PLAYER_TARGET_CHANGED" then
    pcall(ns.NoteUnit, "target")
  elseif event == "UPDATE_MOUSEOVER_UNIT" then
    pcall(ns.NoteUnit, "mouseover")
  end
end)

-- ---------------------------------------------------------------------------
-- Clearing. This only empties the window;
-- the saved history (BlizzcordHistory) is never touched and returns after /reload.
-- ---------------------------------------------------------------------------
function ns.ClearAll()
  for _, c in pairs(ns.convs) do
    c.history = {}
    ns.MarkSeen(c)
  end
  W.newMark = nil
  if W.smf then ns.RenderAll() end
  ns.MarkRailDirty()
end

-- ---------------------------------------------------------------------------
-- Test generator: fake lines through the same Ingest path real chat uses.
-- ---------------------------------------------------------------------------
local fakeID = 900000000

local SURNAMES = {
  Kalindra = "Voss", Brogan = "Ironhand", Thessaly = "Vane", Ragnok = "Stonefist", Vexa = "Nightbloom",
  Aldric = "Hale", Syl = "Windrunner", Morwen = "Greenleaf", Nox = "Ashgrave",
}

local LEVELS = {
  Kalindra = 60, Brogan = 34, Thessaly = 52, Ragnok = 60, Vexa = 47, Aldric = 29, Syl = 58, Morwen = 41, Nox = 60,
}

local function Fake(etype, who, class, text, idx, cname, r, g, b)
  local first = who
  -- WoW Forever characters have two names ("First Last")
  if ns.IS_FOREVER then who = who .. ns.SEP .. (SURNAMES[who] or "Test") end
  ns.NoteLevel(who, LEVELS[first] or 60)
  ns.classByName[who] = class
  local link = format("|Hplayer:%s:%d:%s|h[%s]|h", who, fakeID, etype, who)
  local msg
  if etype == "CHANNEL" then
    msg = format("[%d. %s] %s: %s", idx, cname, link, text)
  elseif etype == "GUILD" then
    msg = format("[Guild] %s: %s", link, text)
  elseif etype == "PARTY" then
    msg = format("[Party] %s: %s", link, text)
  elseif etype == "PARTY_LEADER" then
    msg = format("[Party Leader] %s: %s", link, text)
  elseif etype == "RAID" then
    msg = format("[Raid] %s: %s", link, text)
  elseif etype == "RAID_LEADER" then
    msg = format("[Raid Leader] %s: %s", link, text)
  elseif etype == "RAID_WARNING" then
    msg = format("[Raid Warning] %s: %s", link, text)
  elseif etype == "WHISPER" then
    msg = format("%s whispers: %s", link, text)
  elseif etype == "WHISPER_INFORM" then
    msg = format("To %s: %s", link, text)      -- your side of a whisper
  else
    msg = format("%s says: %s", link, text)
  end
  fakeID = fakeID + 1
  local args = { text, who, "", "", "", "", 0, idx or 0, cname or "", 0, fakeID, nil }
  ns.Ingest(msg, r or 1, g or 1, b or 1, nil, "CHAT_MSG_" .. etype, args, false)
end

local ITEM = "|cff0070dd|Hitem:19019::::::::60:::::::::|h[Thunderfury, Blessed Blade of the Windseeker]|h|r"

local TESTS = {}

function TESTS.channels(me)
  Fake("CHANNEL", "Kalindra", "MAGE", "WTS " .. ITEM .. " 500g or best offer", 2, "Trade", 1, 0.75, 0.75)
  Fake("CHANNEL", "Brogan", "WARRIOR", "anyone seen the Deadmines entrance?", 1, "General", 1, 0.75, 0.75)
  Fake("CHANNEL", "Brogan", "WARRIOR", "I keep getting lost in Westfall lol", 1, "General", 1, 0.75, 0.75)
  Fake("CHANNEL", "Thessaly", "PRIEST", "it's by Moonbrook, follow the road south", 1, "General", 1, 0.75, 0.75)
  Fake("GUILD", "Ragnok", "SHAMAN", "Deadmines night Friday 8pm, bring flasks", nil, nil, 0.25, 1, 0.25)
  Fake("GUILD", "Vexa", "ROGUE", "I'm in, " .. me .. " you coming?", nil, nil, 0.25, 1, 0.25)
  local word = ns.AlertWords()[1]        -- something for the Watch feed, if you have alert words
  if word then
    Fake("CHANNEL", "Syl", "HUNTER", "LFM " .. word .. ", need one more", 4, "LookingForGroup", 1, 0.75, 0.75)
  end
  fakeID = fakeID + 1                    -- an auction notice, for the Auction house feed
  local sold = format(_G.ERR_AUCTION_SOLD_S or "A buyer has been found for your auction of %s.", ITEM)
  ns.Ingest(sold, 1, 1, 0, nil, "CHAT_MSG_SYSTEM", { sold, "", "", "", "", "", 0, 0, "", 0, fakeID, nil }, false)
end

function TESTS.whisper()
  Fake("WHISPER", "Kalindra", "MAGE", "hey, still have the Thunderfury link?", nil, nil, 1, 0.5, 1)
  Fake("WHISPER_INFORM", "Kalindra", "MAGE", "yep, here: " .. ITEM, nil, nil, 1, 0.5, 1)
  Fake("WHISPER", "Kalindra", "MAGE", "nice. would you take 450g?", nil, nil, 1, 0.5, 1)
  Fake("WHISPER", "Kalindra", "MAGE", "I can meet you at the bank in Stormwind", nil, nil, 1, 0.5, 1)
  Fake("WHISPER", "Syl", "HUNTER", "got room for one more tonight?", nil, nil, 1, 0.5, 1)
end

function TESTS.party(me)
  Fake("PARTY_LEADER", "Aldric", "PALADIN", "everyone ready?", nil, nil, 0.46, 0.78, 1)
  Fake("PARTY", "Syl", "HUNTER", "pet is on passive, who is the tank?", nil, nil, 0.67, 0.67, 1)
  Fake("PARTY", "Morwen", "DRUID", "need to drink first", nil, nil, 0.67, 0.67, 1)
  Fake("PARTY", "Morwen", "DRUID", "ok " .. me .. ", you pull when you like", nil, nil, 0.67, 0.67, 1)
  Fake("PARTY", "Nox", "WARLOCK", "summoning at the stone", nil, nil, 0.67, 0.67, 1)
  Fake("PARTY_LEADER", "Aldric", "PALADIN", "pulling in 5", nil, nil, 0.46, 0.78, 1)
end

function TESTS.raid(me)
  Fake("RAID_LEADER", "Ragnok", "SHAMAN", "buffs and flasks now, pull in two minutes", nil, nil, 1, 0.28, 0.04)
  Fake("RAID", "Vexa", "ROGUE", "can we get one more healthstone?", nil, nil, 1, 0.5, 0)
  Fake("RAID", "Nox", "WARLOCK", "cookies are out", nil, nil, 1, 0.5, 0)
  Fake("RAID", "Thessaly", "PRIEST", me .. " you're in group 3", nil, nil, 1, 0.5, 0)
  Fake("RAID_WARNING", "Ragnok", "SHAMAN", "STACK ON THE TANK", nil, nil, 1, 0.28, 0)
  fakeID = fakeID + 1                    -- a boss emote, for the Boss & warnings feed
  ns.Ingest("Onyxia takes a deep breath...", 1, 0.86, 0, nil, "CHAT_MSG_RAID_BOSS_EMOTE",
    { "", "Onyxia", "", "", "", "", 0, 0, "", 0, fakeID, nil }, false)
  -- a roll and its winner, for the Loot rolls feed
  local function Loot(text)
    fakeID = fakeID + 1
    ns.Ingest(text, 0, 0.67, 0.33, nil, "CHAT_MSG_LOOT", { text, "", "", "", "", "", 0, 0, "", 0, fakeID, nil }, false)
  end
  -- some clients' roll wording has one more blank than the plain one (a roll's number, first)
  local function Fill(fmt, plain, ...)
    local ok, text = pcall(format, fmt or plain, ...)
    if not ok then ok, text = pcall(format, fmt, 1, ...) end
    return ok and text or format(plain, ...)
  end
  Loot(Fill(_G.LOOT_ROLL_NEED, "%s has selected Need for: %s", "Vexa", ITEM))
  Loot(Fill(_G.LOOT_ROLL_ROLLED_NEED, "Need Roll - %d for %s by %s", 87, ITEM, "Vexa"))
  Loot(Fill(_G.LOOT_ROLL_WON, "%s won: %s", "Vexa", ITEM))
end

local TEST_ORDER = { "channels", "whisper", "party", "raid" }

-- Pretend to enter or leave an instance, to try instance mode without going anywhere.
local function TestInstance(which)
  if which == "leave" then
    testKind = nil
    ns.UpdateInstance()
    return
  end
  if not cfg.instMode then
    ns.Print("switch on instance mode first (Settings > Instance).")
    return
  end
  local kind
  for _, k in ipairs({ "party", "raid", "pvp", "group", "raidgroup" }) do
    if cfg.instKinds[k] then kind = k break end
  end
  if not kind then
    ns.Print("instance mode isn't set to be used anywhere (Settings > Instance > Use it in).")
    return
  end
  testKind = kind
  ns.UpdateInstance()
end

local function RunTest(which)
  which = (which or ""):lower()
  if which == "enter" or which == "leave" then return TestInstance(which) end
  if which ~= "" and not TESTS[which] then
    ns.Print("usage: /blizzcord test   or   /blizzcord test whisper|party|raid|channels|enter|leave")
    return
  end
  -- sample lines are never written to the permanent archive (it can't be emptied)
  ns.noArchive = true
  local ok, err = pcall(function()
    local me = ns.myFirst or "Adventurer"
    for _, name in ipairs(TEST_ORDER) do
      if which == "" or which == name then TESTS[name](me) end
    end
  end)
  ns.noArchive = false
  if not ok then error(err, 0) end
  ns.Print(format("test lines added (%s). Check the channel list. They are not saved; /reload removes them.",
    which == "" and "channels, guild, whispers, party and raid" or which))
end
ns.RunTest = RunTest      -- also the Test buttons in Settings > Chat

-- ---------------------------------------------------------------------------
-- Slash commands
-- ---------------------------------------------------------------------------
local function OnOff(arg, current)
  arg = (arg or ""):lower()
  if arg == "on" or arg == "1" or arg == "true" then return true end
  if arg == "off" or arg == "0" or arg == "false" then return false end
  return not current
end

local HELP = {
  "/blizzcord theme dark|glass|midnight|ember|alliance|horde|fel|rose",
  "/blizzcord layout grouped|line",
  "/blizzcord toast <seconds>   (0 = stay until clicked)",
  "/blizzcord settings   (or the gear tab beside the window)   /blizzcord copy   /blizzcord archive   (Forever: older chat by day)",
  "/blizzcord search <words>   (saved history, or the magnifier tab beside the window)",
  "/blizzcord fade on|off   /blizzcord fadedelay <seconds>   /blizzcord idlealpha 0-100   /blizzcord idlecollapse on|off",
  "/blizzcord names   (shows how player names were read; include this when reporting a name problem)",
  "/blizzcord rail   /blizzcord members   /blizzcord min   /blizzcord fancy on|off",
  "/blizzcord bg <0-100|auto>   /blizzcord font <size>   /blizzcord icons auto|modern|midnight",
  "/blizzcord stock on|off   (Blizzard's chat visible again)   /blizzcord im on|off",
  "/blizzcord test [whisper|party|raid|channels]   (sample chat, not saved)   /blizzcord test enter|leave   (instance mode)",
  "/blizzcord version   (which Blizzcord you have, and whether a newer one has been seen)",
  "/blizzcord clear (window only)   /blizzcord history   /blizzcord memory   /blizzcord pos   /blizzcord reset   /blizzcord debug",
}

local function Slash(msg)
  local cmd, arg = (msg or ""):match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()
  if cmd == "theme" then
    arg = arg:lower()
    local pick, names = ns.THEMES[arg] and arg, {}
    for _, key in ipairs(ns.THEME_ORDER) do      -- by its name too: saved themes have no short key
      local label = ns.THEMES[key].label:lower()
      if label == arg then pick = key end
      names[#names + 1] = key:find("^saved:") and label or key
    end
    if pick then
      ns.Set("theme", pick)
      ns.ApplyTheme()
    else
      ns.Print("themes: " .. table.concat(names, ", "))
    end
  elseif cmd == "layout" then
    arg = arg:lower()
    if arg == "grouped" or arg == "line" then
      ns.Set("layout", arg)
      ns.RenderAll()
    else
      ns.Print("layouts: grouped, line")
    end
  elseif cmd == "toast" then
    local n = tonumber(arg)
    if n and n >= 0 and n <= 30 then
      ns.Set("toastSec", n)
      ns.Print("toast duration " .. (n == 0 and "until clicked" or (n .. "s")))
      ns.Toast("Toast preview", "This is how long a notification stays.", W.active, { 1, 0.82, 0.3 })
    else
      ns.Print("usage: /blizzcord toast 6   (0-30 seconds, 0 = until clicked)")
    end
  elseif cmd == "fade" then
    ns.Set("fade", OnOff(arg, cfg.fade))
    ns.Print("fade when idle: " .. (cfg.fade and "on" or "off"))
  elseif cmd == "fadedelay" then
    local n = tonumber(arg)
    if n and n >= 1 and n <= 120 then ns.Set("fadeDelay", n) else ns.Print("usage: /blizzcord fadedelay 5") end
  elseif cmd == "idlealpha" then
    local n = tonumber(arg)
    if n and n >= 0 and n <= 100 then ns.SetIdleAlpha(n / 100) else ns.Print("usage: /blizzcord idlealpha 0-100   (0 = invisible)") end
  elseif cmd == "settings" or cmd == "config" then
    ns.ToggleSettings()
  elseif cmd == "search" or cmd == "find" then
    ns.ToggleSearch(arg)
  elseif cmd == "copy" then
    ns.ToggleCopy()
  elseif cmd == "version" then
    ns.PrintVersion()
  elseif cmd == "archive" then
    if ns.IS_FOREVER then ns.ToggleArchive() else ns.Print("the Archive is only on WoW Forever for now.") end
  elseif cmd == "names" then
    local raw = ns.RawLines()
    if #raw == 0 then
      ns.Print("no player lines seen yet; talk in a channel or use /blizzcord test, then run this again.")
    else
      ns.Print(format("forever client: %s, surname separator: '%s'", tostring(ns.IS_FOREVER), tostring(ns.SEP)))
      for _, line in ipairs(raw) do print("  " .. line) end
    end
  elseif cmd == "idlecollapse" then
    ns.Set("idleCollapse", OnOff(arg, cfg.idleCollapse))
    ns.Print("collapse the channel list when idle: " .. (cfg.idleCollapse and "on" or "off"))
  elseif cmd == "fancy" then
    ns.Set("fancy", OnOff(arg, cfg.fancy))
    ns.Print("mention bar texture: " .. (cfg.fancy and "on" or "off"))
    ns.RenderAll()
  elseif cmd == "rail" then
    ns.ToggleRail()
  elseif cmd == "members" then
    ns.SetMembersShown(not W.membersShown, true)
  elseif cmd == "min" then
    ns.SetMinimized(not W.minimized, true)
  elseif cmd == "bg" then
    local n = tonumber(arg)
    if arg:lower() == "auto" then
      ns.Set("bgAlpha", -1)
    elseif n and n >= 0 and n <= 100 then
      ns.Set("bgAlpha", n / 100)
    else
      ns.Print("usage: /blizzcord bg 80   (0-100) or /blizzcord bg auto")
      return
    end
    ns.ApplyTheme()
  elseif cmd == "font" then
    local n = tonumber(arg)
    if n and n >= 9 and n <= 22 then
      ns.Set("fontSize", n)
      ns.ApplyFont()
      ns.RenderAll()
    else
      ns.Print("usage: /blizzcord font 13   (9-22)")
    end
  elseif cmd == "icons" then
    arg = arg:lower()
    if arg == "auto" or arg == "modern" or arg == "midnight" or arg == "stock" then
      ns.Set("iconStyle", arg)
      ns.ApplyTheme()
    else
      ns.Print("usage: /blizzcord icons auto|modern|midnight|stock")
    end
  elseif cmd == "stock" then
    local show = OnOff(arg, not W.stockHidden)
    ns.Set("hideStock", not show)
    ns.HideStock(not show)
    ns.Print("Blizzard's chat is now " .. (show and "visible" or "hidden") .. ".")
  elseif cmd == "im" then
    local on = OnOff(arg, cfg.imStyle)
    ns.Set("imStyle", on)
    if SetCVar then SetCVar("chatStyle", on and "im" or "classic") end
    ns.Print("chat input style " .. (on and "IM" or "classic") .. ". Type /reload to apply.")
  elseif cmd == "test" then
    RunTest(arg)
  elseif cmd == "clear" then
    ns.ClearAll()
    ns.Print("window cleared. Saved history is kept (it comes back after /reload).")
  elseif cmd == "history" then
    local convs, lines = ns.ArchiveStats()
    ns.Print(format("saved history: %d lines in %d conversations (per character, never trimmed).", lines, convs))
    local moved = ns.Arch().archivedLines
    if moved then
      ns.Print(format("%d older lines were moved to the Archive (open it with /blizzcord archive); the last day and a few lines of each chat stay here.", moved))
    end
    ns.Print("The game writes it to WTF\\...\\SavedVariables\\Blizzcord.lua on logout or /reload.")
  elseif cmd == "flow" then
    -- what the game says about the message frame's insert mode (for "Reverse chat flow")
    local smf = ns.W and ns.W.smf
    if not (smf and smf.SetInsertMode) then
      ns.Print("flow: this game's message frame has no insert mode, so chat cannot come in at the top.")
    else
      local got = smf.GetInsertMode and smf:GetInsertMode()
      ns.Print("flow: the setting is " .. (cfg.flowDown and "top" or "bottom") .. ", the frame says "
        .. tostring(got) .. ", last accepted: " .. tostring(ns.flowUsed or "(nothing yet)"))
    end
  elseif cmd == "memory" or cmd == "mem" then
    -- What the game reports for this addon: now, and after a full clean-up (what is really
    -- kept). The clean-up can make the game stutter for a moment, so this is only on request.
    local usage = (_G.C_AddOns and C_AddOns.GetAddOnMemoryUsage) or _G.GetAddOnMemoryUsage
    if not usage then
      ns.Print("this game does not report memory use per addon.")
    else
      local function Used()
        if _G.UpdateAddOnMemoryUsage then UpdateAddOnMemoryUsage() end
        return usage("Blizzcord") or 0
      end
      local now = Used()
      pcall(collectgarbage, "collect")
      local kept = Used()
      local count, convs = 0, 0
      for _, c in pairs(ns.convs) do convs = convs + 1; count = count + #c.history end
      local saved, lines, bytes = ns.ArchiveStats()
      ns.Print(format("memory: %.1f MB in use, %.1f MB after a clean-up (%.1f MB was waiting to be freed).",
        now / 1024, kept / 1024, math.max(0, now - kept) / 1024))
      ns.Print(format("%d messages from %d conversations are held for the window; saved history is %d lines (%d KB of text) in %d conversations.",
        count, convs, lines, math.floor(bytes / 1024), saved))
    end
  elseif cmd == "pos" then
    local l, b = W.win:GetLeft(), W.win:GetBottom()
    ns.Print(format("window BOTTOMLEFT x=%.1f y=%.1f size %dx%d",
      l or 0, b or 0, W.win:GetWidth(), W.win:GetHeight()))
  elseif cmd == "reset" then
    ns.Set("x", ns.DEFAULTS.x)
    ns.Set("y", ns.DEFAULTS.y)
    ns.Set("width", ns.DEFAULTS.width)
    ns.Set("height", ns.DEFAULTS.height)
    ns.Set("scale", 1)
    W.scaleTo = nil
    W.win:SetScale(1)
    W.win:ClearAllPoints()
    W.win:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", ns.DEFAULTS.x, ns.DEFAULTS.y)
    W.win:SetSize(ns.DEFAULTS.width, ns.DEFAULTS.height)
    ns.SetMinimized(W.minimized, false)        -- a minimized window stays minimized
    ns.Set("secondBox", {})                    -- the second window goes back beside this one
    if ns.SecondPlace then ns.SecondPlace() end
    ns.Print("window position and size reset.")
  elseif cmd == "debug" then
    local s = ns.stats
    ns.Print(format("bridged frames %d, lines %d, duplicates dropped %d, errors %d", ns.BridgedCount(), s.lines, s.dupes, s.errors))
    ns.Print(format("window %s, idle=%s, railOpen=%s, railAuto=%s, stockHidden=%s, active=%s, chatStyle=%s",
      tostring(W.win ~= nil), tostring(W.idle), tostring(W.railOpen), tostring(W.railAuto),
      tostring(W.stockHidden), tostring(W.active), tostring(GetCVar and GetCVar("chatStyle"))))
    local n = 0
    for _ in pairs(ns.convs) do n = n + 1 end
    ns.Print(format("conversations: %d, secret-line lockdown API present: %s", n, tostring(_G.issecretvalue ~= nil)))
    if ns.lastError then ns.Print("last error: " .. tostring(ns.lastError)) end
    if ns.menuError then ns.Print("game's name menu failed, ours was used: " .. ns.menuError) end
  else
    for _, line in ipairs(HELP) do print("  " .. line) end
  end
end

SLASH_BLIZZCORD1 = "/blizzcord"
SLASH_BLIZZCORD2 = "/bc"
SlashCmdList["BLIZZCORD"] = function(msg) ns.Safe(Slash, msg) end
