# Changelog

## 1.8.7
- New: an unread count on bar addons (Titan Panel, EllesmereUI's data bars and others that read LibDataBroker):
  "Unread: whispers | guild | channels", counting messages. Mouse over it for a list of what is waiting; click a row to
  open that chat, or right-click it for Blizzcord's menu. Clicking the entry itself brings Blizzcord up on your newest
  unread whisper. Thanks to Scoboose for the request.
- New: "External bar settings" at the foot of Settings > Alerts: the color of each number, and which chats count.
  Without a bar addon nothing changes.
- New: "List text size" in the custom theme builder (Settings > Look) sets the size of the channel list's text, saved
  with each of your own themes. The built-in themes are unchanged.
- New: "Leave channel" in a channel's right-click menu.
- Fixed: a channel you left stayed in the channel list, greyed out, and could still be picked for feeds. It now goes
  at once, and comes out of any feed, the activity panel and the second window that showed it.

## 1.8.3
- Fixed: a "Duplicate File Load Detected" warning at login.
- Fixed: right-clicking a name in a message did nothing for some players when the game's menu failed. Blizzcord's own
  menu now opens instead, and `/bc debug` shows why.
- Fixed: windows placed over the typing line were drawn under it and lost their clicks to it. They now cover it.

## 1.8.0
- New: a chat menu. The speech bubble in the title bar opens the slash commands (under "Chat"), emotes, voice emotes
  and languages.
- New: smooth chat movement. New messages glide into place instead of jumping. It is on by default, with its speed
  ("Glide time") in Settings > Chat.
- New: a Developer window, from the wrench button in the settings, for advanced and experimental options:
  - "Input line on top": the input line and the title bar swap places.
  - "Reverse chat flow": new messages come in at the top. The activity panel and the second window can each be left out.
  - "Show the game's chat": Blizzard's chat windows beside Blizzcord, which is the only way to see the combat log.
  - "Middle-click closes a chat", "Show a typing cursor" and the sample chat buttons, moved here from Settings > Chat.
- Changed: sending a message no longer switches the view when that chat is already showing, whether in a feed, a
  combined view, the activity panel or the second window.
- Changed: messages you can already see in the activity panel or second window no longer wake an idle window.
- Changed: the side tabs are hidden while the window is minimized.
- Changed: the "click or press Enter to chat" hint is gone from the input line, and the "To" name before your text is
  a little smaller.
- Fixed: loot, money and system lines showed more than once if several of the game's chat windows listed them.
  Lines already saved twice are left as they are.
- Fixed: a second typing cursor could be left behind after right-clicking a name and choosing Whisper.
- Fixed: the raid sample chat gave an error on some clients.

## 1.7.2
- New: pick a color for your own messages. In the custom theme builder (Settings > Look) there is a new "Your messages"
  color. Left alone, your messages stay pink.
- Fixed: the typing cursor in the input line disappeared once you started typing. Blizzcord now draws its own
  blinking cursor, which follows clicks and arrow keys, including on wrapped lines. If you ever see two cursors,
  turn off "Show a typing cursor" in Settings > Chat.
- Fixed: text left in the input line, after you click away, no longer has the "click or press Enter to chat"
  hint drawn over it.

## 1.7.1
- New: a feed can include your whispers and Battle.net messages. In Settings > Feeds, edit a feed and switch on
  "Whispers & Battle.net messages". They show in that feed as a copy and also stay in their own chats. The ones you
  send show as "[to Name]". A whisper you haven't answered keeps glowing in its own chat until you reply or open it.
- New: middle-click a whisper or group chat in the channel list to close it, like a tab (Settings > Chat, off by
  default). It only listens while the mouse is over the list. A small x also shows when you hover a chat that can close.
- Fixed: sending a message no longer jumps the main window to another view when the second window already shows
  that chat.
- Changed: removed a few bits of unused code.

## 1.7.0
- New: your own feeds. Settings > Feeds > "New feed": name it and pick any mix of chats, channels and
  ready-made feeds (whispers stay in their own chats). Switch a feed off to tuck it away without deleting it.
  A feed holds no messages of its own, so renaming or deleting one never loses history.
- New: type while reading any feed. The input line says where your message will go ("To Guild:"), and if the
  view you are on doesn't show that chat, Blizzcord jumps to one that does.
- New: build your own theme (Settings > Look): background, title bar, accent, text, guild text, border and
  glow colors, opacity and rounded corners. Save as many as you like, then edit or delete them from the list.
- New: a "Match EllesmereUI" theme, listed when EllesmereUI is installed.
- New: give any chat a color of its own (right-click it in the list > "Chat color...").
- New: an optional second window (Settings > Window) that you can put anywhere and fill with any mix of chats.
- New: move the notification pop-ups wherever you like (Settings > Alerts).
- New: a switch in the title bar turns idle off and on without losing its settings.
- Changed: settings now slide out from a gear tab beside the window, like search and recent speakers, and a
  lock icon in the title bar locks the window's position and size.
- Changed: the Feeds tab is rebuilt, with the ready-made feeds as switches and the message sorting behind
  "Sorting". New installs list only Loot & rewards and System, plus a starter feed called Activity. If you
  already use Blizzcord, your list stays as you had it.
- Fixed: stray divider lines across the screen, especially after resizing the window.
- Fixed: a long setting name no longer runs into its drop-down.

## 1.6.1
- Fixed: right-click > Invite to guild was blocked by the game (addons aren't allowed to send guild invites).
  It now puts /ginvite Name on the input line, and you press Enter to send it. A message you are already
  writing is never replaced.

## 1.6.0
- New: dismiss the "new messages" bar. It is now two halves of one pill: the left side jumps up to the first
  new message, "Mark read" on the right marks them as read and hides the bar (a right-click on either half
  does the same).
- New: a scroll-up arrow at the top right of the chat and of the activity panel. A click goes up a page,
  Shift-click goes to the oldest message. It only shows while there is older chat above.
- New: the scroll arrows and "Jump to present" appear only while the mouse is over the chat. The reaction
  button sits behind them when they overlap.
- New: instance mode can also switch on whenever you are in a party or a raid group, anywhere in the world:
  Settings > Instance > "In a party" and "In a raid" (both off by default).
- New: switching on "Clear saved chat on logout" now opens a large warning, and you have to type DELETE to
  confirm, so saved chat can't be erased by accident.
- Changed: the "new" bar and the scroll buttons are rounded, frosted pills in each theme's accent color,
  with a darker outline and readable text on all ten themes, including Silver and Gold.
- Changed: the settings window is taller, so every activity panel choice shows without scrolling.
## 1.5.0
- New (WoW Forever): the Archive. When you log out, chat older than a day moves into a separate addon,
  Blizzcord_Archive, that only loads when you open it, so Blizzcord itself stays light (about a quarter
  less memory with a long history). The last day and a few lines of each chat stay in Blizzcord. Open the
  Archive from the calendar button in the title bar or with /bc archive: pick a day on a monthly calendar,
  choose which chats to read, search all of it, click a result to read around it, and copy what is listed.
  Nothing is ever deleted, and if the Archive addon is missing or disabled nothing moves. Switch it off in
  Settings > Chat.
- New: Blizzcord tells you when a newer version is out. Copies of Blizzcord tell each other their version,
  out of sight, through your guild and group; when one is newer than yours you get a line in chat at every
  login until you update.
- Changed: the input line shows only the first name when you whisper, and only the short channel name
  when you write to a channel, and starts at the far left so the text has the room.
- Changed: the unread count on the left list is a rounded badge instead of a square one.
- Changed: no more "loaded" message at startup.

## 1.4.0
- New: an Idle tab in Settings. When idle the window can fade (the whole window, text included), fold the
  channel list, or minimize the way instance mode does. Set it to wait anything from 2 seconds to 5
  minutes, and choose which messages bring it back: whispers, guild chat and your name to begin with,
  or any channel or feed. Instance mode keeps priority while you are inside.
- New: a Quests feed (quests accepted, progress, completed or failed), also available for the activity
  panel.
- New: choose which feeds appear in the left list: Settings > Channels, "Show in this list".
- New: Silver and Gold themes, glassy like Glass. Ten themes in all, picked from a drop-down or with the
  < > arrows, and the pull-out buttons follow the theme.
- New: the search and recent speakers panels open on the side facing the middle of the screen, so a window
  at the right edge opens them to the left. Settings > Window > Side panels can force Right or Left.
- Changed: the top drawer is now the activity panel and can sit above or below the window (automatic by
  default, towards the middle of the screen).
- Changed: Feeds and Alerts settings are grids with a heading over each column.
- Changed: the window, input line and channel list are rounded for everyone, and the pull-out buttons and
  the arrow that folds the channel list are redrawn to stay sharp at any resolution or window scale.
- Changed: the channel list folds and unfolds with the same smooth slide as the other panels, and its
  tooltips work on the narrow list too.
- Changed: window scale changes smoothly, and the settings window stays put while you drag the slider.
- Changed: Guild chat from other people is guild green. Tooltips inside the window appear beside it, not over
  the chat. The title bar no longer says the same thing twice.
- Changed: reactions and the emoticon picker open when you point at their icon.
- Changed: the input line wraps and grows upward as you type, with the cursor lined up with the channel.
- Changed: Keep quiet now holds alerts and shows the ones you did not see afterwards.
- Changed: drop-down menus are solid, chat font names show in their own font, "Say" moved to Social.
## 1.3.0
- New: search your saved history from the magnifier tab beside the window, or with /bc search. Every word
  has to match, you can look in all chats or only the one you are reading, and clicking a date shows the
  chat around it. The copy icon copies what is listed.
- New: mute a channel from its right-click menu. It stays in the list without glowing, counting or waking
  the window. Your name in a muted channel still shows, and a muted whisper stays quiet.
- New feeds: Mentions (messages with your name), Watch (your alert words, from public chat) and
  Boss & warnings. They can go in the top drawer too, and Boss & warnings is ticked for instance mode.
- Boss messages and battleground announcements now go to Boss & warnings instead of System. You can send
  them back in Settings > Feeds.
- New: collapse and expand the categories in the channel list.
- New: drag the line between the channel list and the chat to set its width. After /reload it fits the
  names again, and a double-click on the line does the same.
- New: right-click party, raid or instance chat to close it.
- New: click the input line to start typing.
- On Forever the channel list shows whispers by first name. Switch it off in Settings > Chat.
- The "NEW" line now also marks what arrived while the window was minimized and works with several
  channels shown, with a button to scroll up to it.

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
- Window backgrounds now fade in their theme's colors. They stay dark and follow the background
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
- New: a green or gray dot shows whether a whisper contact is online or offline, when the game says
  (friends, Battle.net friends, guild and group members, or someone who just wrote to you).
- Your own messages are now pink in every chat. Whispers you receive are white.
- Fixed: replying in a Battle.net conversation could try to whisper a character and fail with
  "player not online".
- Fixed: messages from names with a small badge icon were not split into name and message, so they ran
  together without spacing. Messages already saved that way are tidied as they load.
- Fixed: your own whispers now show your class icon and color.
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
