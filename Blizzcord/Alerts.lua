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

-- ---------------------------------------------------------------------------
-- Where pop-ups appear
-- ---------------------------------------------------------------------------
-- cfg.toastSpot empty: stacked on top of the chat window. { x =, y = }: a spot of your own,
-- the middle and the bottom edge of the newest pop-up, measured from the screen's bottom left.
local GAP, MOVER_H = 4, 36
local fighting, mover = false, nil

local function Spot()
  local s = cfg.toastSpot
  if type(s) == "table" and type(s.x) == "number" and type(s.y) == "number" then return s end
end

function ns.ToastWidth()
  return math.max(260, math.min(360, cfg.width - 20))
end

local function AboveWindow()
  return (ns.TopDrawerInset and ns.TopDrawerInset() or 0) + GAP
end

-- One pop-up's shape. The color of its kind runs down the left: the whole edge when corners
-- are square, else a short bar kept clear of the curve.
local function Shape(t, h)
  local w = ns.ToastWidth()
  t:SetSize(w, h)
  ns.PlaceRounded(t.bg, t, 0, 0, w, h)
  ns.PlaceRounded(t.washTop, t, 0, 0, w, h)
  ns.PlaceRounded(t.washBottom, t, 0, 0, w, h)
  local r = ns.RadiusOf(t.bg)
  local x, inset = 0, 0
  if r >= 1 then
    x = 5
    local d = math.max(0, r - x)
    inset = math.max(6, r - math.sqrt(r * r - d * d) + 2)
  end
  t.stripe:ClearAllPoints()
  t.stripe:SetPoint("TOPLEFT", x, -inset)
  t.stripe:SetPoint("BOTTOMLEFT", x, inset)
  local left, right = x > 0 and 14 or 10, math.max(6, math.floor(r * 0.6))
  t.title:ClearAllPoints()
  t.title:SetPoint("TOPLEFT", left, -5)
  t.title:SetPoint("RIGHT", -right, 0)
  t.body:SetPoint("RIGHT", -right, 0)
end

-- Stack the pop-ups on screen; `h` is how tall one is.
function ns.PlaceToasts(list, h)
  local spot = Spot()
  -- a spot in the top half of the screen stacks downwards, so the pile stays on screen
  local down = spot and spot.y > UIParent:GetHeight() / 2
  local busy = fighting or (InCombatLockdown and InCombatLockdown())
  for slot = 1, #list do
    local t = list[#list - slot + 1]          -- newest sits on the spot
    local off = (slot - 1) * (h + GAP)
    Shape(t, h)
    t:ClearAllPoints()
    if spot then
      t:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", spot.x, spot.y + (down and -off or off))
    else
      t:SetPoint("BOTTOMLEFT", ns.W.win, "TOPLEFT", 0, AboveWindow() + off)
    end
    -- away from the chat they may be over the middle of the screen: in a fight, let clicks through
    t:EnableMouse(not (spot and busy))
  end
end

local function Reflow()
  if ns.ReflowToasts then ns.ReflowToasts() end
end

local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_DISABLED")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:SetScript("OnEvent", function(_, event)
  fighting = event == "PLAYER_REGEN_DISABLED"
  Reflow()
end)

-- The box you drag to choose the spot.
local function BuildMover()
  local m = CreateFrame("Frame", "BlizzcordPopupMover", UIParent)
  m:SetFrameStrata("FULLSCREEN_DIALOG")
  m:SetClampedToScreen(true)
  m:SetMovable(true)
  m:EnableMouse(true)
  m:RegisterForDrag("LeftButton")
  m:SetScript("OnDragStart", function(self) self:StartMoving() end)
  m:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local x = self:GetCenter()
    ns.Set("toastSpot", { x = math.floor(x + 0.5), y = math.floor(self:GetBottom() + 0.5) })
    Reflow()
  end)
  m.box = ns.RoundBox(m, "card", nil, { 1, 1, 1, 1 })
  local title = ns.FS(m, 12, "text", "")
  title:SetPoint("TOPLEFT", 10, -5)
  title:SetText("Pop-ups appear here")
  local hint = ns.FS(m, 11, "dim", "")
  hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
  hint:SetText("Drag me, then press Done")
  local done = CreateFrame("Button", nil, m)
  done:SetSize(52, 20)
  done:SetPoint("RIGHT", -8, 0)
  done.bg = done:CreateTexture(nil, "ARTWORK")
  done.bg:SetAllPoints()
  local label = ns.FS(done, 11, "text", "")
  label:SetPoint("CENTER")
  label:SetJustifyH("CENTER")
  label:SetText("Done")
  done:SetScript("OnClick", function() m:Hide() end)
  m.done = done
  m:Hide()
  if _G.UISpecialFrames then tinsert(UISpecialFrames, "BlizzcordPopupMover") end   -- Esc closes it
  return m
end

-- Show the box where pop-ups appear now; again to put it away.
function ns.MovePopups()
  if not ns.W.win then return end
  mover = mover or BuildMover()
  if mover:IsShown() then mover:Hide() return end
  local th = ns.Theme()
  local r, g, b = ns.Hex2RGB(th.win)
  mover.box.fill:SetColor(r, g, b, 0.97)
  r, g, b = ns.Hex2RGB(th.accent)
  mover.box.edge:SetColor(r, g, b, 1)
  mover.done.bg:SetColorTexture(unpack(th.activebg))
  mover:SetSize(ns.ToastWidth(), MOVER_H)
  mover.box:Place()
  mover:ClearAllPoints()
  local spot = Spot()
  if spot then
    mover:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", spot.x, spot.y)
  else
    mover:SetPoint("BOTTOMLEFT", ns.W.win, "TOPLEFT", 0, AboveWindow())
  end
  mover:Show()
end

-- Back on top of the chat window.
function ns.ResetPopups()
  if mover then mover:Hide() end
  ns.Set("toastSpot", {})
  Reflow()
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
