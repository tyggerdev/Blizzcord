-- Blizzcord / Alerts
-- Pop-ups and sounds for whispers, your name, alert words and raid warnings,
-- each switched separately in Settings > Alerts.

local _, ns = ...
local cfg = ns.cfg

-- { name, SOUNDKIT key, its number (in case the key is missing) }
local SOUNDS = {
  { "Map ping", "MAP_PING", 3175 },
  { "Whisper", "TELL_MESSAGE", 3081 },
  { "Ready check", "READY_CHECK", 8960 },
  { "Raid warning", "RAID_WARNING", 8959 },
  { "Alarm", "ALARM_CLOCK_WARNING_3", 12889 },
  { "Auction house", "AUCTION_WINDOW_OPEN", 5274 },
  { "Quest complete", "IG_QUEST_LIST_COMPLETE", 878 },
}

-- The game's sounds, plus any other addons share through LibSharedMedia.
function ns.SoundList()
  local list, have = {}, {}
  for _, s in ipairs(SOUNDS) do
    list[#list + 1] = { s[1], (_G.SOUNDKIT and _G.SOUNDKIT[s[2]]) or s[3] }
    have[s[1]] = true
  end
  local lsm = _G.LibStub and _G.LibStub("LibSharedMedia-3.0", true)
  if lsm then
    for _, name in ipairs(lsm:List("sound")) do
      if not have[name] and name ~= "None" then list[#list + 1] = { name, lsm:Fetch("sound", name) } end
    end
  end
  return list
end

function ns.PlayAlertSound()
  local list = ns.SoundList()
  local pick = list[1][2]
  for _, s in ipairs(list) do
    if s[1] == cfg.alertSound then pick = s[2] end
  end
  if type(pick) == "number" then
    pcall(PlaySound, pick, "Master")
  else
    pcall(PlaySoundFile, pick, "Master")
  end
end

local function Quiet()
  if cfg.quietCombat and ((InCombatLockdown and InCombatLockdown())
      or (UnitAffectingCombat and UnitAffectingCombat("player"))) then
    return true
  end
  if cfg.quietInstance and IsInInstance then
    local _, kind = IsInInstance()
    if kind == "party" or kind == "raid" then return true end
  end
  return false
end

local lastSound = 0

-- Sound and pop-up for one message.
local function Deliver(conv, rec, kinds, visible, missed)
  for _, kind in ipairs(kinds) do
    if cfg["snd" .. kind] then
      local now = GetTime()
      if now - lastSound >= 2 then          -- a busy channel must not machine-gun the sound
        lastSound = now
        ns.PlayAlertSound()
      end
      break
    end
  end

  if rec.secret then return end             -- the game is hiding the text from addons
  local late = missed and "Missed: " or ""
  for _, kind in ipairs(kinds) do
    -- raid warnings pop up even when their channel is on screen
    if cfg["pop" .. kind] and (kind == "Raid" or not visible) then
      local who, text = rec.author or conv.label, rec.body or rec.text
      if kind == "Raid" then
        ns.Toast(late .. "Raid warning - " .. (rec.author or ""), text, conv.key, { 1, 0.5, 0 })
      elseif kind == "Whisper" then
        ns.Toast(late .. "Whisper - " .. who, text, conv.key, conv.color)
      elseif kind == "Name" then
        ns.Toast(late .. who .. " mentioned you in " .. conv.label, text, conv.key, { 1, 0.82, 0.3 })
      else
        ns.Toast(late .. "Alert word - " .. who .. " in " .. conv.label, text, conv.key, { 1, 0.82, 0.3 })
      end
      return
    end
  end
end

-- Alerts held back by Keep quiet. They are given once it is over, but only the ones whose
-- message has not been read in the meantime.
local held = {}
local MAX_HELD = 20

local function WantsAlert(kinds)
  for _, kind in ipairs(kinds) do
    if cfg["snd" .. kind] or cfg["pop" .. kind] then return true end
  end
  return false
end

-- Not read yet: the conversation still counts it as new. (Reading a conversation clears
-- that; a later message starts it again from a later place.)
local function Unread(conv, rec)
  local since = conv.since
  return since ~= nil and since.seq ~= nil and rec.seq ~= nil and rec.seq >= since.seq
end

function ns.GiveMissedAlerts()
  local list = held
  held = {}
  local due = {}
  for _, h in ipairs(list) do
    if Unread(h.conv, h.rec) then due[#due + 1] = h end
  end
  if #due == 0 then return end
  if #due <= 3 then
    for _, h in ipairs(due) do Deliver(h.conv, h.rec, h.kinds, false, true) end
    return
  end
  -- a lot of them: one sound, one notice
  for _, h in ipairs(due) do
    for _, kind in ipairs(h.kinds) do
      if cfg["snd" .. kind] then ns.PlayAlertSound() break end
    end
  end
  local first = due[1]
  ns.Toast("Missed: " .. #due .. " alerts", "While you were busy. Click to open the first.", first.conv.key, { 1, 0.82, 0.3 })
end

function ns.MissedAlerts()
  return #held
end

local wait = 0
local watcher = CreateFrame("Frame")
watcher:SetScript("OnUpdate", function(_, dt)
  if #held == 0 then return end
  wait = wait + (dt or 0)
  if wait < 0.5 then return end
  wait = 0
  if not Quiet() then ns.Safe(ns.GiveMissedAlerts) end
end)

-- A new message from someone else. `visible`: it is on screen right now.
function ns.Alert(conv, rec, visible, isWhisper)
  if rec.etype == "WHISPER_INFORM" or rec.etype == "BN_WHISPER_INFORM" then return end
  local kinds = {}
  if rec.etype == "RAID_WARNING" then kinds[#kinds + 1] = "Raid" end
  if isWhisper then kinds[#kinds + 1] = "Whisper" end
  if rec.byName then kinds[#kinds + 1] = "Name" end
  if rec.byWord then kinds[#kinds + 1] = "Words" end
  if #kinds == 0 then return end
  if Quiet() then
    if WantsAlert(kinds) then
      held[#held + 1] = { conv = conv, rec = rec, kinds = kinds }
      if #held > MAX_HELD then table.remove(held, 1) end
    end
    return
  end
  Deliver(conv, rec, kinds, visible)
end
