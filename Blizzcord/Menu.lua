-- Blizzcord / Menu
-- Right-click on a name. In the names drawer and on whisper conversations this is
-- Blizzcord's own menu, built with the game's menu system. Names in the messages
-- keep the game's menu; "Invite to guild" is added to it, and ours stands in when the
-- game's doesn't come up. Every other row in the
-- channel list gets the same menu with "Mute" and "Chat color..." (and "Close chat"
-- where it can close).
--
-- A "person" is { who = character name } or { battleNet = true, battleTag = ... },
-- with an optional label for the title and conv = key of their whisper conversation.

local _, ns = ...
local issecret = ns.issecret
local lower = string.lower

local DIVIDER = {}

local function Text(v)
  return type(v) == "string" and not issecret(v) and v ~= "" and v or nil
end

local function Same(a, b)
  return a ~= nil and b ~= nil and ns.NameKey(a) == ns.NameKey(b)
end

-- ---------------------------------------------------------------------------
-- What is already true about them
-- ---------------------------------------------------------------------------
local function CanGuildInvite()
  if not (IsInGuild and IsInGuild()) then return false end
  if _G.CanGuildInvite then return _G.CanGuildInvite() and true or false end
  return true
end

local function InMyGuild(name)
  if not (GetNumGuildMembers and GetGuildRosterInfo) then return false end
  for i = 1, (GetNumGuildMembers() or 0) do
    if Same(Text((GetGuildRosterInfo(i))), name) then return true end
  end
  return false
end

local function IsFriend(name)
  local friends = _G.C_FriendList
  if not (friends and friends.GetNumFriends and friends.GetFriendInfoByIndex) then return false end
  for i = 1, (friends.GetNumFriends() or 0) do
    local info = friends.GetFriendInfoByIndex(i)
    if info and Same(Text(info.name), name) then return true end
  end
  return false
end

local function GroupUnit(name)
  if not UnitExists then return nil end
  local raid = IsInRaid and IsInRaid()
  for i = 1, raid and 40 or 4 do
    local unit = (raid and "raid" or "party") .. i
    if UnitExists(unit) and Same(Text(ns.RealmName(unit) or (ns.UnitFull(unit))), name) then return unit end
  end
  return nil
end

-- A Battle.net friend's connection, when they are playing this version of the game.
local function BNetGame(tag)
  local api = _G.C_BattleNet
  if not (tag and api and api.GetFriendAccountInfo and _G.BNGetNumFriends) then return nil end
  for i = 1, (BNGetNumFriends() or 0) do
    local info = api.GetFriendAccountInfo(i)
    if info and Text(info.battleTag) and lower(info.battleTag) == lower(tag) then
      local game = info.gameAccountInfo
      if game and game.isOnline and game.clientProgram == "WoW"
          and not (game.wowProjectID and _G.WOW_PROJECT_ID and game.wowProjectID ~= _G.WOW_PROJECT_ID) then
        return game
      end
      return nil
    end
  end
  return nil
end

local function BNetCharacter(game)
  if not game then return nil end
  local name, realm = Text(game.characterName), Text(game.realmName)
  if game.playerGuid and GetPlayerInfoByGUID then
    local ok, _, _, _, _, _, gname, grealm = pcall(GetPlayerInfoByGUID, game.playerGuid)
    if ok and Text(gname) then name, realm = gname, Text(grealm) or (not ns.IS_FOREVER and realm or nil) end
  end
  if not name then return nil end
  if ns.IS_FOREVER then return ns.WithSurname(name, realm) end
  if realm then return name .. "-" .. realm:gsub("[%s%-]", "") end
  return name
end

-- ---------------------------------------------------------------------------
-- Actions
-- ---------------------------------------------------------------------------
-- The game blocks addons from sending a guild invite ("blocked from an action only available
-- to the Blizzard UI"), so the command is put on the input line and you press Enter.
local function GuildInvite(name)
  ns.StartCommand("/ginvite " .. name)
end

local function GroupInvite(name)
  local fn = (_G.C_PartyInfo and C_PartyInfo.InviteUnit) or _G.InviteUnit
  if fn then fn(name) end
end

local function Party(method, name)
  local fn = (_G.C_PartyInfo and C_PartyInfo[method]) or _G[method]
  if fn then fn(name) end
end

local function Friends(method, ...)
  local fn = (_G.C_FriendList and C_FriendList[method]) or _G[method]
  if fn then fn(...) end
end

function ns.NameActions(person)
  local list = {}
  local function add(text, run) list[#list + 1] = { text = text, run = run } end
  local function gap()
    if #list > 0 and list[#list] ~= DIVIDER then list[#list + 1] = DIVIDER end
  end

  if person.battleNet then
    local who = (person.battleTag and ns.BNetName(person.battleTag)) or person.who
    if who then
      add("Whisper", function()
        if person.conv then ns.SetActive(person.conv) end
        ns.StartWhisper(who, true)
      end)
    end
    local game = BNetGame(person.battleTag)
    local character = BNetCharacter(game)
    if game and game.gameAccountID then
      add("Invite to group", function()
        local fn = (_G.C_BattleNet and C_BattleNet.InviteFriend) or _G.BNInviteFriend
        if fn then fn(game.gameAccountID) end
      end)
    end
    if character and CanGuildInvite() and not InMyGuild(character) then
      add("Invite to guild", function() GuildInvite(character) end)
    end

  elseif person.who and not Same(person.who, ns.myName) then
    local name = person.who
    local unit = GroupUnit(name)
    add("Whisper", function()
      if person.conv then ns.SetActive(person.conv) end
      ns.StartWhisper(name)
    end)
    if not unit then add("Invite to group", function() GroupInvite(name) end) end
    if CanGuildInvite() and not InMyGuild(name) then add("Invite to guild", function() GuildInvite(name) end) end
    gap()
    if not IsFriend(name) then add("Add friend", function() Friends("AddFriend", name) end) end
    add("Ignore", function() Friends("AddIgnore", name) end)
    add("Who", function()
      local plain = ns.IS_FOREVER and name or (name:match("^([^-]+)") or name)
      Friends("SendWho", 'n-"' .. plain .. '"')
    end)
    add("Copy name", function() ns.ShowCopyText("Copy name", name) end)
    if unit and UnitIsGroupLeader and UnitIsGroupLeader("player") then
      gap()
      add("Promote to leader", function() Party("PromoteToLeader", name) end)
      add("Remove from group", function() Party("UninviteUnit", name) end)
    end
  end

  if person.conv then
    gap()
    local muted = ns.cfg.muted[person.conv]
    add(muted and "Unmute" or "Mute", function() ns.SetMuted(person.conv, not muted) end)
    add("Chat color...", function() ns.PickChatColor(person.conv) end)
    if ns.cfg.chatColors[person.conv] then
      add("Reset color", function() ns.SetChatColor(person.conv, nil) end)
    end
    if ns.CanClose(person.conv) then add("Close chat", function() ns.CloseConv(person.conv) end) end
    if ns.CanLeave(person.conv) then add("Leave channel", function() ns.LeaveChannel(person.conv) end) end
  end
  return list
end

-- Open our menu. False when there is nothing to show or the game has no menu system.
function ns.OpenNameMenu(owner, person)
  local api = _G.MenuUtil
  if not (api and api.CreateContextMenu) then return false end
  local actions = ns.NameActions(person)
  if #actions == 0 then return false end
  GameTooltip:Hide()
  api.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(person.label or person.who)
    for _, a in ipairs(actions) do
      if a == DIVIDER then
        root:CreateDivider()
      else
        root:CreateButton(a.text, function() ns.Safe(a.run) end)
      end
    end
  end)
  return true
end

-- ---------------------------------------------------------------------------
-- The game's menu on a name in the messages
-- ---------------------------------------------------------------------------
-- The name we show for a link, which on Forever carries the surname.
local function ShownName(link)
  for _, c in pairs(ns.convs) do
    local h = c.history
    for i = #h, math.max(1, #h - 300), -1 do
      if h[i].link == link then return Text(h[i].author) end
    end
  end
  return nil
end

local function PersonFromLink(link)
  if type(link) ~= "string" then return nil end
  if link:find("^BNplayer:") then
    local id = tonumber(link:match("^BNplayer:[^:]*:(%d+)"))
    local api = _G.C_BattleNet
    local info = id and api and api.GetAccountInfoByID and api.GetAccountInfoByID(id)
    local tag = info and Text(info.battleTag)
    return tag and { battleNet = true, battleTag = tag }
  end
  local name = link:match("^player:([^:]+)") or link:match("^playerCommunity:([^:]+)")
  if not name then return nil end
  if ns.IS_FOREVER then name = ShownName(link) or name end
  return { who = name }
end

local pending      -- whose menu the game is opening right now, at our request
local built        -- and whether it got as far as building it

-- Is a menu of any kind on screen? nil when the game can't tell us.
local function MenuShowing()
  local old = _G.DropDownList1
  if old and old:IsShown() then return true end
  local mgr = _G.Menu and Menu.GetManager and Menu.GetManager()
  if mgr and mgr.IsAnyMenuOpen then return mgr:IsAnyMenuOpen() and true or false end
  return nil
end

-- Ours, in place of a menu from the game that never came.
local function OpenInstead(link, person)
  if person.battleNet then
    person.label = ShownName(link) or person.battleTag:match("^[^#]+")
  end
  ns.OpenNameMenu(UIParent, person)
end

-- `open` shows the game's menu for the link and returns what pcall did. Our entry is only
-- added to that menu. When none comes up (an error, or another addon in the way), ours does.
function ns.ChatNameMenu(link, button, open)
  pending, built = nil, false
  if button ~= "RightButton" then open() return end
  ns.Safe(function() pending = PersonFromLink(link) end)
  local person = pending
  local ran, err = open()
  pending = nil
  -- a modified click does something else in the game (link the name, look them up)
  if not person or (_G.IsModifiedClick and IsModifiedClick()) then return end
  local told, showing = pcall(MenuShowing)
  if not told then showing = nil end
  if showing or (ran and (built or showing == nil)) then return end
  ns.menuError = ran and "the game opened no menu" or tostring(err)
  ns.Safe(OpenInstead, link, person)
end

local function AddGuildInvite(_, root)
  if not pending then return end
  built = true
  local name = pending.who
  if pending.battleNet then name = BNetCharacter(BNetGame(pending.battleTag)) end
  if not name or Same(name, ns.myName) or not CanGuildInvite() or InMyGuild(name) then return end
  root:CreateDivider()
  root:CreateButton("Invite to guild", function() ns.Safe(GuildInvite, name) end)
end

if _G.Menu and Menu.ModifyMenu then
  for _, tag in ipairs({ "FRIEND", "FRIEND_OFFLINE", "CHAT_ROSTER", "BN_FRIEND", "BN_FRIEND_OFFLINE" }) do
    pcall(Menu.ModifyMenu, "MENU_UNIT_" .. tag, function(owner, root)
      ns.Safe(AddGuildInvite, owner, root)
    end)
  end
end
