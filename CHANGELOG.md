# Changelog

## 1.2.0
- New: instance mode, in its own Instance settings tab (off until you switch it on). Inside a dungeon,
  raid or battleground the window can minimize and the top drawer roll out with its own choice of chat.
  Your usual setup comes back when you leave.
- New: "Enter instance" and "Leave instance" test buttons in Settings > Chat (also /bc test enter and
  /bc test leave).
- New users start with one-line messages and a gap between speakers. If you already use Blizzcord, your
  layout stays as it is.

## 1.1.1
- Fixed: on some screens the "Divider" and "By name" separators showed as lines of code
  ("|TInterface\Buttons\...") in chat instead of a line.

## 1.1.0
- New: an optional top drawer that rolls up from the title bar, to keep an eye on other chat. Switch it on
  in Settings > Window and pick what it shows: loot, system, whispers, say, guild, group or any channel.
- Open it with the arrow on top of the window and drag its top edge to set the height. Both are
  remembered. What it shows while open counts as read.
- The top drawer stays open when the window is minimized, at the same height, and comes down with it.
- Minimizing now keeps the input line where it is, with the title bar resting on top of it, so the two
  no longer overlap.
- Minimizing and restoring now slide instead of snapping.
- New: four more themes: Alliance, Horde, Fel and Rose.
- Window backgrounds now fade in their theme's colours. They stay dark and follow the background
  opacity setting.
- Point at a theme in Settings > Look to preview it before choosing it.
- The settings tabs are now separate, so their names no longer run together, and the settings window
  keeps one size.
- Shorter login message.

## 1.0.0
- New: right-click a name in the members / recent speakers drawer for whisper, group invite, guild
  invite, add friend, ignore, who, and copy name, plus promote and remove when you lead the group.
- New: the same menu on whisper conversations in the channel list. Closing a conversation is now
  "Close chat" in that menu.
- New: "Invite to guild" in the game's menu when you right-click a name in the messages.
- New: react to messages with thumbs up, thumbs down, heart, laugh, wow or sad. Only people using
  Blizzcord see reactions, and nothing is posted in chat. Works in guild, officer, group, whispers and
  custom channels, not in Say or the public channels. Can be turned off in the Chat settings.
- New: a green or grey dot shows whether a whisper contact is online or offline, when the game says
  (friends, Battle.net friends, guild and group members, or someone who just wrote to you).
- Your own messages are now pink in every chat. Whispers you receive are white.
- Fixed: replying in a Battle.net conversation could try to whisper a character and fail with
  "player not online".
- Fixed: messages from names with a small badge icon were not split into name and message, so they ran
  together without spacing. Messages already saved that way are tidied as they load.
- Fixed: your own whispers now show your class icon and colour.
- Battle.net conversations are now remembered by BattleTag. Battle.net chats saved by earlier versions
  are no longer shown in the window, because it can't be told reliably whose they were. They stay in
  your saved history file.

## 0.7.0
- New: also works on Retail.
- New: class icons for Death Knight, Monk, Demon Hunter and Evoker.
- Whispers, group members and recent speakers from other realms keep their realm.
- Selecting a Battle.net conversation now sends your reply over Battle.net.
- Fixed: "Changed Channel" and similar lines now follow the Channel notices setting.
- Fixed: achievement and other game messages are recognised more reliably.

## 0.6.5
- Fixed: loot, money, skill-up, XP and reputation messages showed under System instead of Loot & rewards.
- Fixed: hiding "Addon text" no longer hides those messages.

Messages already listed under System stay there; only new ones are sorted differently.

## 0.6.4
- Fixed: in the Dark theme, a switch that was on lost its knob (white on white).
- Fixed: in the Dark theme, the "Jump to present" button's label was hard to read.

## 0.6.3
First public release.
