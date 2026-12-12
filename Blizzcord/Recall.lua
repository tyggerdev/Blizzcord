-- Blizzcord / Recall
-- Up and Down in the input line step through the messages and "/" commands you
-- entered, messages with the channel or person they went to. Down past the newest
-- brings back what you were typing.
--
-- The game's own edit box only recalls with Alt held (that still works), so plain
-- arrows are handled here, with these limits:
--   - not protected commands (/cast, /target, /focus ...): the game refuses to run
--     them when an addon put the text in the box;
--   - off while the game restricts addon chat (some encounters), where sending
--     recalled text would be refused too.
-- Only the key press is hooked, and nothing is stored on Blizzard's frames.

local _, ns = ...
local cfg = ns.cfg
local issecret = ns.issecret

local MAX = 50              -- entries remembered per character
local boxes = {}            -- [edit box] = its own alt-arrow setting
local at = 0                -- steps back from the newest (0 = not recalling)
local view, draft
local warned

-- Protected commands. The game's own check is asked first; this list covers the
-- usual ones in case it is missing.
local PROTECTED = {}
for word in ([[cast castrandom castsequence use userandom target targetexact targetenemy
  targetfriend targetparty targetraid targetlasttarget targetlastenemy targetlastfriend
  cleartarget assist focus clearfocus mainassist mainassistoff maintank maintankoff
  startattack stopattack stopcasting stopmacro cancelaura cancelform cancelqueuedspell
  click equip equipset equipslot dismount leavevehicle changeactionbar swapactionbar
  petassist petattack petfollow petpassive petdefensive petmoveto petstay petautocaston
  petautocastoff petautocasttoggle ping targetmarker tm worldmarker wm
  clearworldmarker cwm]]):gmatch("%S+") do
  PROTECTED["/" .. word] = true
end

local function Command(text)
  return text:match("^%s*(/%S*)")
end

local function Protected(text)
  local cmd = Command(text)
  if not cmd then return false end
  if _G.IsSecureCmd and _G.IsSecureCmd(cmd) then return true end
  return PROTECTED[cmd:lower()] or false
end

local function Sent()
  local a = ns.Arch()
  if type(a.sent) ~= "table" then a.sent = {} end
  return a.sent
end

local function Plain(name)
  return (name:gsub(" %- .*$", "")):lower()       -- "General - Ironforge" -> "general"
end

-- Channel numbers move between sessions, so channels are remembered by name.
local function ChannelNumber(name)
  if type(name) ~= "string" or not GetChannelList then return nil end
  local list = { GetChannelList() }
  for i = 1, #list, 3 do
    if type(list[i + 1]) == "string" and Plain(list[i + 1]) == Plain(name) then return list[i] end
  end
  return nil
end

-- Can this entry still go where it went? If not it is skipped, so that a private
-- message is never put back into a public channel.
local function Reachable(e)
  if e.c == "CHANNEL" then return ChannelNumber(e.to) ~= nil end
  if e.c == "BN_WHISPER" then return e.tag ~= nil and ns.BNetName ~= nil and ns.BNetName(e.tag) ~= nil end
  if e.c == "WHISPER" then return not (type(e.to) == "string" and e.to:find("|K", 1, true)) end
  return true
end

-- What is in the box: its text, chat type and whisper partner or channel name.
local function Current(eb)
  local e = { text = eb:GetText(), c = eb:GetAttribute("chatType") }
  if e.c == "WHISPER" or e.c == "BN_WHISPER" then
    e.to = eb:GetAttribute("tellTarget")
    if e.c == "BN_WHISPER" and ns.BNetTag and not issecret(e.to) then e.tag = ns.BNetTag(e.to) end
  elseif e.c == "CHANNEL" then
    local _, name = GetChannelName(tonumber(eb:GetAttribute("channelTarget")) or 0)
    e.to = name
  end
  return e
end

-- Put an entry in the box. A command has no channel of its own, so it shows with
-- the one you had before recalling (`base`).
local function Show(eb, e, base)
  local head = e.c and e or base
  if head and type(head.c) == "string" then
    local to = head.to
    if head.c == "CHANNEL" then to = ChannelNumber(to) end
    if head.c == "BN_WHISPER" and head.tag then to = ns.BNetName(head.tag) or to end
    if head.c ~= "CHANNEL" or to then
      eb:SetAttribute("chatType", head.c)
      if head.c == "CHANNEL" then
        eb:SetAttribute("channelTarget", to)
      elseif head.c == "WHISPER" or head.c == "BN_WHISPER" then
        eb:SetAttribute("tellTarget", to)
      end
      if eb.UpdateHeader then
        eb:UpdateHeader()
      elseif _G.ChatEdit_UpdateHeader then
        ChatEdit_UpdateHeader(eb)
      end
    end
  end
  eb:SetText(e.text)
  eb:SetCursorPosition(#e.text)
end

local function Remember(eb)
  local e = Current(eb)
  local text = e.text
  if type(text) ~= "string" or issecret(text) or issecret(e.to) then return end
  if not text:find("%S") or Protected(text) then return end
  if Command(text) then e.c, e.to, e.tag = nil, nil, nil end
  if e.c == "BN_WHISPER" then
    if not e.tag then return end      -- without a BattleTag it could later reach the wrong person
    e.to = nil
  end
  local sent = Sent()
  for i = #sent, 1, -1 do
    local o = sent[i]
    if o.text == text and o.c == e.c and o.to == e.to and o.tag == e.tag then table.remove(sent, i) end
  end
  sent[#sent + 1] = e
  while #sent > MAX do table.remove(sent, 1) end
end

local function Restricted()
  local ci = _G.C_ChatInfo
  if ci and ci.InChatMessagingLockdown and ci.InChatMessagingLockdown() then return true end
  return GetCVarBool and GetCVarBool("addonChatRestrictionsForced") and true or false
end

local function Step(eb, key)
  if IsAltKeyDown() then return end                             -- the game's own recall
  if (ns.W and ns.W.compExtra or 0) > 0 then return end        -- wrapped onto lines: arrows move the cursor
  if _G.AutoCompleteBox and _G.AutoCompleteBox:IsShown() then return end   -- arrows pick a name
  if Restricted() then
    if not warned then
      warned = true
      ns.Print("the game limits addon chat here, so Up is off. Alt+Up still works.")
    end
    return
  end

  local text = eb:GetText()
  if issecret(text) then return end
  if at > 0 and text == "" then at = 0 end                      -- the box was closed or emptied

  if at == 0 then
    if key ~= "UP" or Protected(text) then return end           -- putting it back later would block it
    view = {}
    for _, e in ipairs(Sent()) do
      if Reachable(e) then view[#view + 1] = e end
    end
    if #view == 0 then return end
    draft = Current(eb)
  end

  if key == "UP" then
    at = math.min(at + 1, #view)
    Show(eb, view[#view - at + 1], draft)
  else
    at = at - 1
    Show(eb, at == 0 and draft or view[#view - at + 1], draft)
  end
end

local function OnKey(eb, key)
  if not cfg.recall then return end
  if key == "ENTER" or key == "NUMPADENTER" then
    at = 0
    ns.Safe(Remember, eb)               -- runs before the box sends and empties itself
  elseif key == "ESCAPE" then
    at = 0
  elseif key == "UP" or key == "DOWN" then
    ns.Safe(Step, eb, key)
  end
end

-- Plain arrows only reach the box with alt-arrow mode off.
local function ArrowMode(eb)
  if cfg.recall then
    eb:SetAltArrowKeyMode(false)
  else
    eb:SetAltArrowKeyMode(boxes[eb])
  end
end

function ns.HookRecall(eb)
  if boxes[eb] == nil then
    if not (eb.HookScript and eb.SetAltArrowKeyMode) then return end
    local own = eb.GetAltArrowKeyMode and eb:GetAltArrowKeyMode()
    if own == nil then own = true end
    boxes[eb] = own and true or false
    eb:HookScript("OnKeyDown", OnKey)
  end
  ArrowMode(eb)
end

function ns.SetRecall(on)
  ns.Set("recall", on)
  at = 0
  for eb in pairs(boxes) do ns.Safe(ArrowMode, eb) end
end
