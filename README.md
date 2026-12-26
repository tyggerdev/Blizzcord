# Blizzcord

A **Discord-style chat addon** for **World of Warcraft**: Forever and Retail. Blizzcord is a modern chat window and chat replacement: guild chat, party and raid chat, say, yell, trade, general and other channels, whispers (private messages) and Battle.net messages, all in one clean window with a channel list like a Discord server.

Channel and whisper tabs, your own custom feeds, ten themes and a theme builder, notifications for mentions and whispers, a copy window for chat text, message reactions, chat filters, and a searchable chat history and archive, so you can find what was said in guild chat last week.

> **Disclaimer:** Blizzcord is an unofficial, fan-made addon. It was not created by, and is not
> affiliated with, endorsed by or sponsored by Blizzard Entertainment, Inc. or Discord Inc. in any way.
> World of Warcraft and Blizzard Entertainment are trademarks of Blizzard Entertainment, Inc.
> Discord is a trademark of Discord Inc.
> Blizzcord is not affiliated with or endorsed by EllesmereUI; its name is used only to say what
> the matching theme works with.

Blizzard's chat frames keep running hidden underneath, and Blizzcord shows each message in its own
compact window. `/blizzcord stock on` brings the normal chat back at any time.

Blizzcord was built on Forever. Retail support is newer, so please report anything that looks wrong
there.

## Screenshots
*These are illustrations drawn from the addon's own code, with made-up characters and chat. They are not
captures from the game, so fonts and spacing can differ slightly.*

<img src=".previews/1-chat.png" width="590" alt="Guild chat with the channel list and feeds">

**Your own feeds:** name them and choose what goes in them

<img src=".previews/2-feeds.png" width="900" alt="A feed called Social night open, the Feeds tab in the settings, and the feed editor">

**Several channels in one view**

<img src=".previews/3-combined.png" width="590" alt="Guild and Raid shown together">

**Ten themes**

<img src=".previews/4-themes.png" width="900" alt="The Dark, Glass, Silver, Gold, Midnight, Ember, Alliance, Horde, Fel and Rose themes">

**Or build your own**

<img src=".previews/5-custom-theme.png" width="900" alt="A purple custom theme and the box of colors it was made with">

**Search** everything you have saved, from a panel beside the window

<img src=".previews/6-search.png" width="900" alt="The chat window with the search panel open beside it, showing results for Deadmines from several chats">

**Activity panel** above or below the window, and an optional **second window** anywhere

<img src=".previews/7-activity-second.png" width="900" alt="The activity panel above the chat window and a second window beside it">

**Settings**

<img src=".previews/8-settings.png" width="900" alt="The Look, Chat and Alerts tabs of the settings">

**The Archive** (WoW Forever): older chat by day on a calendar, with search across all of it

<img src=".previews/9-archive.png" width="900" alt="The Archive window: a day of guild chat on the left, and search results for the word water on the right">
## Features
- **Channel list** grouped into Channels, Social (Guild, Officers, Party, Raid, Instance), Whispers and
  Feeds, with unread glow and mention counts. Hide, reorder or mute channels, collapse a category, and
  drag its edge to set the width.
- **Search** your saved history from the magnifier tab beside the window: all chats or just one, with the
  surrounding chat a click away, and a copy button.
- **The Archive** (WoW Forever): chat older than a day moves, at logout, into a second addon that only loads
  when you open it (calendar button in the title bar, or `/bc archive`). Pick a day on a calendar, choose
  chats, search everything, click a result to read around it, and copy what is listed. Blizzcord stays
  light, nothing is deleted, and with the Archive addon missing nothing moves.
- **Version notice:** copies of Blizzcord tell each other their version, hidden, through your guild and group, and a
  line in chat tells you when a newer one is out.
- **A "NEW" line** where you left off, including what arrived while the window was minimized.
- **Reactions:** hover a message to react to it. Only other Blizzcord users see reactions, and nothing is
  posted in chat. They work in guild, officer, group, whispers and custom channels, not in Say or the
  public channels.
- **Online dots:** whisper conversations show green or gray when the game says whether that person is
  online (friends, Battle.net friends, guild and group members, or someone who just wrote to you).
- **Several channels at once:** click the round indicators, or Ctrl / Shift / Alt-click.
- **Grouped or one-line messages**, with class icons, levels (when known), full names on Forever, and a
  choice of separators between speakers.
- **Ten themes** (Dark, Glass, Silver, Gold, Midnight, Ember, Alliance, Horde, Fel, Rose), each fading its own
  colors through the window background, with a preview when you point at one. A **Match EllesmereUI** theme is
  listed when EllesmereUI is installed.
- **Your own theme:** pick the background, title bar, accent, text, guild text, your own messages, border and glow colors, the
  opacity, how rounded the corners are and the size of the channel list's text. Save as many as you like. Any
  single chat can also have a color of its own.
- **Your window:** font and text size, background opacity, window scale, a lock icon in the title bar, and a
  minimize that slides down to the title bar and input line.
- **Second window** (optional): put it anywhere, choose which chats it shows and give it a name. You type in
  the main window.
- **Idle** (its own settings tab): when you stop using the window it can fade completely, fold the channel
  list, or minimize like instance mode, after anything from 2 seconds to 5 minutes. Whispers, guild chat
  and your name bring it back, or pick any channel or feed. A switch in the title bar turns it
  off and on. Instance mode keeps priority inside instances.
- **Side panels** (search, recent speakers and settings) slide out from tabs beside the window, towards the
  middle of the screen. Choose Right or Left in Settings > Window if you prefer.
- **Alerts:** optional pop-ups and sounds for whispers, your name, your own alert words and raid
  warnings, with quiet options for combat and instances. Alerts held back while you were busy are shown
  afterwards if you did not see the messages. Put the pop-ups wherever you like.
- **Unread count on a bar addon:** with Titan Panel, EllesmereUI's data bars or another LibDataBroker display, add
  the Blizzcord entry to your bar to see `Unread: whispers | guild | channels`. Mouse over it for the list, click a
  row to open that chat, and pick colors and what counts under Settings > Alerts.
- **Your own feeds:** name them and pick any mix of chats, channels and ready-made feeds, then switch between
  them like channels. Whispers and Battle.net messages can go in a feed too, and still keep their own chats.
  You can type while reading one: the input line says where the message goes, and if the
  view doesn't show that chat, Blizzcord jumps to one that does.
- **Ready-made feeds:** Loot & rewards, System, Mentions, Watch (your alert words, from public chat), Boss &
  warnings, Quests, Loot rolls and Auction house. Show the ones you want, and choose where NPC chatter, XP,
  achievements, notices and addon messages go, or hide them.
- **Up / Down** in the input line bring back your messages (with their channel) and `/` commands.
  Protected commands such as `/cast` and `/target` can only be recalled with the game's own **Alt+Up**.
- **Copy chat** to the clipboard, and a members / recent speakers drawer: click a name to whisper them.
- **Chat menu:** the speech bubble in the title bar holds the slash commands, emotes, voice emotes and languages.
- **Smooth chat:** new messages glide into place. Set the speed, or switch it off, in Settings > Chat.
- **Developer window** (wrench button in the settings) for advanced and experimental options: input line on top,
  reverse chat flow (new messages at the top), show the game's chat (the only way to see the combat log),
  middle-click close, the typing cursor and sample chat.
- **Right-click a name** in the drawer or on a whisper conversation to invite to your group or guild, add
  as a friend, ignore, look them up or copy the name. Right-clicking a name in the messages opens the
  game's own menu, with **Invite to guild** added. Right-click a channel to mute or leave it, or party and raid
  chat to close them. Hover a whisper, party, raid or instance chat to get an x, or turn
  on middle-click close in the Developer window.
- **Activity panel** (optional): switch it on in the Window settings, pick what it shows (loot, system,
  whispers, guild, quests, any channel), and roll it out above or below the window (automatic by
  default) to watch those beside your chat. It stays open when the window is minimized, and what you see
  there counts as read.
- **Instance mode** (optional): inside dungeons, raids or battlegrounds the window can minimize and the
  activity panel roll out with its own choice of chat. Your usual setup comes back when you leave.

## Install

**WowUp:** Get Addons > Install from URL, then paste this repository's address.

**By hand:** download the zip from [Releases](../../releases) and unpack it so you have
`World of Warcraft\<version folder>\Interface\AddOns\Blizzcord\Blizzcord.toc`, then restart the game.
The version folder is `_forever_` or `_retail_`. The same zip works in both. It holds two folders,
`Blizzcord` and `Blizzcord_Archive` (the Archive, used on Forever); keep them side by side.

## Commands
`/blizzcord` or `/bc`, or the gear tab beside the window.

| Command | Does |
|---------|------|
| `/bc settings` | open the settings |
| `/bc test` | add sample chat to try the layout (not saved) |
| `/bc test enter` / `leave` | try instance mode without going anywhere |
| `/bc search <words>` | search your saved history |
| `/bc copy` | open the current view as text |
| `/bc archive` | open the Archive of older chat (Forever) |
| `/bc version` | which version you have, and whether a newer one was seen |
| `/bc reset` | restore the window's size and position |
| `/bc stock on` / `off` | show or hide Blizzard's chat |
| `/bc help` | list every command |

## Your chat history
Blizzcord saves chat, **including whispers**, for each character, and never deletes it.
The game writes it on logout or `/reload` to a file on your own computer:

`WTF\Account\<account>\<realm>\<character>\SavedVariables\Blizzcord.lua`

On Forever, chat older than a day moves at logout into a second file beside it, which the Archive reads:

`WTF\Account\<account>\<realm>\<character>\SavedVariables\Blizzcord_Archive.lua`

Your history is never sent anywhere. (What Blizzcord does send is hidden addon messages to the people in
a chat or your guild: reactions, and the version notice.) The files grow as you play. To erase your history,
close the game and delete both files and the `.bak` copies beside them.

## Reporting a problem
Please open an issue with what you did, what you expected and what happened. `/bc debug` prints useful
details, and `/bc names` helps with name problems. Check screenshots for other players' names before
posting them.

## License
[MIT](LICENSE). You may use, change and share the code, provided the license notice stays with it.
