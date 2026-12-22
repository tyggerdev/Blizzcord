-- Blizzcord / ChatMenu
-- The speech bubble in the title bar: the game's chat menu in Blizzcord's look. Every slash
-- command sits under "Chat"; "Emote", "Voice emote" and "Language" open beside it, as in the
-- game's own menu. Picking a channel addresses the input line to it (what is typed stays).

local _, ns = ...
local issecret = ns.issecret
local H = ns.Hex2RGB
local max = math.max

local ROW_H, PAD, SIZE = 18, 5, 12

-- ---------------------------------------------------------------------------
-- Chat
-- ---------------------------------------------------------------------------
local function Channel(target, nobody)
  return function()
    if nobody and not ns.TargetUsable(target) then ns.Print(nobody); return end
    ns.StartChat(target)
  end
end

local function Reply()
  local util = _G.ChatFrameUtil
  local last = (util and util.GetLastTellTarget) or _G.ChatEdit_GetLastTellTarget
  local name, kind
  if last then name, kind = last() end
  if type(name) ~= "string" or issecret(name) or name == "" then
    ns.Print("nobody has whispered you yet.")
    return
  end
  ns.StartWhisper(name, kind == "BN_WHISPER")
end

local function Macro()
  if _G.ShowMacroFrame then ShowMacroFrame() else ns.StartCommand("/macro") end
end

local CHAT = {
  { text = "Say",      cmd = "/s",     type = "SAY",           key = "say",      run = Channel("SAY") },
  { text = "Party",    cmd = "/p",     type = "PARTY",         key = "party",    run = Channel("PARTY", "you aren't in a party.") },
  { text = "Raid",     cmd = "/raid",  type = "RAID",          key = "raid",     run = Channel("RAID", "you aren't in a raid.") },
  { text = "Instance", cmd = "/i",     type = "INSTANCE_CHAT", key = "instance", run = Channel("INSTANCE_CHAT", "you aren't in an instance group.") },
  { text = "Guild",    cmd = "/g",     type = "GUILD",         key = "guild",    run = Channel("GUILD", "you aren't in a guild.") },
  { text = "Yell",     cmd = "/y",     type = "YELL",          run = Channel("YELL") },
  { text = "Whisper",  cmd = "/w",     type = "WHISPER",       run = function() ns.StartCommand("/w ") end },
  { text = "Reply",    cmd = "/r",     type = "WHISPER",       run = Reply },
  { text = "Macro",    cmd = "/macro", run = Macro },
}

-- the color that chat has in Blizzcord (one you picked included), else the game's
local function ColorOf(row)
  local conv = row.key and ns.convs[row.key]
  if conv and conv.color then return conv.color[1], conv.color[2], conv.color[3] end
  local info = row.type and _G.ChatTypeInfo and ChatTypeInfo[row.type]
  if info then return info.r, info.g, info.b end
end

-- ---------------------------------------------------------------------------
-- Emotes
-- ---------------------------------------------------------------------------
-- The game's own lists are used when it has them; these stand in when it doesn't.
local EMOTES = { "WAVE", "BOW", "DANCE", "APPLAUD", "BEG", "CHICKEN", "CRY", "EAT", "FLEX", "KISS",
  "LAUGH", "POINT", "ROAR", "RUDE", "SALUTE", "SHY", "TALK", "STAND", "SIT", "SLEEP", "KNEEL" }
local VOICE = { "HELPME", "INCOMING", "CHARGE", "FLEE", "ATTACKMYTARGET", "OOM", "FOLLOW", "WAIT",
  "HEALME", "CHEER", "OPENFIRE", "RASP", "HELLO", "BYE", "NOD", "NO", "THANK", "WELCOME",
  "CONGRATULATE", "FLIRT", "JOKE", "TRAIN" }

local commands                          -- emote token -> its slash command
local function CommandOf(token)
  if not commands then
    commands = {}
    for i = 1, 700 do
      local t = _G["EMOTE" .. i .. "_TOKEN"]
      if t and not commands[t] then commands[t] = _G["EMOTE" .. i .. "_CMD1"] end
    end
  end
  return commands[token]
end

local function Emotes(list)
  local rows = {}
  for _, token in ipairs(list) do
    local cmd = CommandOf(token)
    local name = cmd and cmd:sub(2) or token:lower()
    rows[#rows + 1] = {
      text = name:sub(1, 1):upper() .. name:sub(2), cmd = cmd,
      run = function() if _G.DoEmote then DoEmote(token) end end,
    }
  end
  return rows
end

-- ---------------------------------------------------------------------------
-- Language
-- ---------------------------------------------------------------------------
local function Languages()
  local rows = {}
  if not (_G.GetNumLanguages and _G.GetLanguageByIndex) then return rows end
  local box = _G.ChatFrame1EditBox
  local now = box and box.languageID
  for i = 1, (GetNumLanguages() or 0) do
    local name, id = GetLanguageByIndex(i)
    if name then
      rows[#rows + 1] = {
        text = name, mark = (now == id or (not now and i == 1)) or nil,
        run = function()
          for w = 1, (_G.NUM_CHAT_WINDOWS or 10) do
            local eb = _G["ChatFrame" .. w .. "EditBox"]
            if eb then eb.languageID, eb.language = id, name end
          end
          ns.Print("you now speak " .. name .. ".")
        end,
      }
    end
  end
  return rows
end

local function Subs()
  local subs = {
    { text = "Chat", rows = function() return CHAT end },
    { text = "Emote", rows = function() return Emotes(_G.EmoteList or EMOTES) end },
    { text = "Voice emote", rows = function() return Emotes(_G.TextEmoteSpeechList or VOICE) end },
  }
  if #Languages() > 0 then subs[#subs + 1] = { text = "Language", rows = Languages } end
  return subs
end

-- ---------------------------------------------------------------------------
-- The two panels
-- ---------------------------------------------------------------------------
local main, side, anchor

local function Panel(name, parent)
  local p = CreateFrame("Frame", name, parent)
  p:SetFrameStrata("FULLSCREEN_DIALOG")
  p:SetClampedToScreen(true)
  p:EnableMouse(true)
  p.rows = {}
  p:Hide()
  ns.RoundBox(p, "win", "panel", "border")
  return p
end

local function Row(p, i)
  local r = p.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, p)
  r:SetHeight(ROW_H)
  r.hl = r:CreateTexture(nil, "BACKGROUND", nil, 1)
  r.hl:SetAllPoints()
  r.hl:Hide()
  r.left = ns.FS(r, SIZE, "text")
  r.left:SetPoint("LEFT", 8, 0)
  r.right = ns.FS(r, SIZE, "dim")
  r.right:SetPoint("RIGHT", -8, 0)
  r:SetScript("OnEnter", function(self)
    for _, other in ipairs(p.rows) do other.hl:Hide() end
    self.hl:SetColorTexture(unpack(ns.Theme().hover))
    self.hl:Show()
    if self.over then ns.Safe(self.over, self) end
  end)
  r:SetScript("OnLeave", function(self)
    if p ~= main then self.hl:Hide() end           -- the open group stays lit
  end)
  r:SetScript("OnClick", function(self) if self.click then ns.Safe(self.click, self) end end)
  p.rows[i] = r
  return r
end

local function Fill(p, list)
  local th, widest = ns.Theme(), 0
  for i, data in ipairs(list) do
    local r = Row(p, i)
    r.data, r.over, r.click = data, nil, nil
    r.left:SetText(data.text)
    local cr, cg, cb = ColorOf(data)
    if data.mark then cr, cg, cb = H(th.accent) end
    if not cr then cr, cg, cb = H(th.text) end
    r.left:SetTextColor(cr, cg, cb)
    r.right:SetText(data.rows and ">" or data.cmd or (data.mark and "current") or "")
    r.right:SetTextColor(H(th.dim))
    r.hl:Hide()
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", p, "TOPLEFT", 3, -PAD - (i - 1) * ROW_H)
    r:SetPoint("TOPRIGHT", p, "TOPRIGHT", -3, -PAD - (i - 1) * ROW_H)
    r:Show()
    widest = max(widest, (r.left:GetStringWidth() or 0) + (r.right:GetStringWidth() or 0))
  end
  for i = #list + 1, #p.rows do p.rows[i]:Hide() end
  p:SetSize(max(130, math.ceil(widest) + 46), #list * ROW_H + 2 * PAD)
end

-- a row beside the list runs its command and closes the menu
local function Picked(row)
  main:Hide()
  if row.data.run then row.data.run() end
end

-- Beside the row that was pointed at: to the right, unless the screen ends there.
local function OpenSide(row)
  Fill(side, row.data.rows())
  for _, r in ipairs(side.rows) do r.click = Picked end
  side:ClearAllPoints()
  local screen = (UIParent:GetWidth() or 0) * (UIParent:GetEffectiveScale() or 1) / (main:GetEffectiveScale() or 1)
  if (main:GetRight() or 0) + side:GetWidth() > screen then
    side:SetPoint("TOPRIGHT", row, "TOPLEFT", -4, PAD)
  else
    side:SetPoint("TOPLEFT", row, "TOPRIGHT", 4, PAD)
  end
  side:Show()
end

function ns.CloseChatMenu() if main then main:Hide() end end
function ns.ChatMenuOpen() return main ~= nil and main:IsShown() end

local function Build()
  main = Panel("BlizzcordChatMenu", UIParent)
  side = Panel(nil, main)
  -- a click anywhere else closes it (and still does what it was going to do)
  main:SetScript("OnEvent", function(self)
    if not (self:IsMouseOver() or (side:IsShown() and side:IsMouseOver()) or (anchor and anchor:IsMouseOver())) then
      self:Hide()
    end
  end)
  main:HookScript("OnShow", function(self) pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end)
  main:HookScript("OnHide", function(self)
    pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN")
    side:Hide()
    self:Hide()                                  -- stays shut if the whole interface was hidden
  end)
  if _G.UISpecialFrames then table.insert(UISpecialFrames, "BlizzcordChatMenu") end   -- Esc
end

function ns.ToggleChatMenu(owner)
  if not main then Build() end
  if main:IsShown() then main:Hide(); return end
  anchor = owner
  GameTooltip:Hide()
  main:SetScale((owner:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1))
  Fill(main, Subs())
  for _, r in ipairs(main.rows) do
    r.over, r.click = OpenSide, OpenSide
  end
  side:Hide()
  main:ClearAllPoints()
  -- below the button, or above it when the title bar is near the bottom of the screen
  if (owner:GetBottom() or 0) < main:GetHeight() then
    main:SetPoint("BOTTOMRIGHT", owner, "TOPRIGHT", 0, 4)
  else
    main:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -4)
  end
  main:Show()
end


-- for the tests
function ns.ChatMenuParts() return main, side end
