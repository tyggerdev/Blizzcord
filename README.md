# Blizzcord

A Discord-style chat window for **World of Warcraft**: Forever and Retail.

> **Disclaimer:** Blizzcord is an unofficial, fan-made addon. It was not created by, and is not
> affiliated with, endorsed by or sponsored by Blizzard Entertainment, Inc. or Discord Inc. in any way.
> World of Warcraft and Blizzard Entertainment are trademarks of Blizzard Entertainment, Inc.
> Discord is a trademark of Discord Inc.

Blizzard's chat frames keep running hidden underneath, and Blizzcord shows each message in its own
compact window. `/blizzcord stock on` brings the normal chat back at any time.

Blizzcord was built on Forever. Retail support is newer, so please report anything that looks wrong
there.

## Screenshots
*These are illustrations drawn from the addon's own code, with made-up characters and chat. They are not
captures from the game, so fonts and spacing can differ slightly.*

<img src=".previews/1-chat.png" width="590" alt="Guild chat with the channel list">

**Several channels in one view**

<img src=".previews/2-combined.png" width="590" alt="Guild and Raid shown together">

**Members and recent speakers**

<img src=".previews/3-members.png" width="740" alt="The recent speakers drawer beside General chat">

**Top drawer**, with the window open and minimized

<img src=".previews/6-top-drawer.png" width="900" alt="The top drawer showing loot and whispers, above the open window and above the minimized one">

**Eight themes**

<img src=".previews/4-themes.png" width="900" alt="The Dark, Glass, Midnight, Ember, Alliance, Horde, Fel and Rose themes">

**Settings** (Alliance theme), with a theme being previewed

<img src=".previews/5-settings.png" width="900" alt="A Horde theme preview beside the Look, Window and Alerts settings tabs">

## Features
- **Channel list** grouped into Channels, Social (Guild, Officers, Party, Raid, Instance), Whispers and
  Feeds, with unread glow and mention counts. Hide, reorder or mute channels, collapse a category, and
  drag its edge to set the width.
- **Search** your saved history from the magnifier tab beside the window: all chats or just one, with the
  surrounding chat a click away, and a copy button.
- **A "NEW" line** where you left off, including what arrived while the window was minimized.
- **Reactions:** hover a message to react to it. Only other Blizzcord users see reactions, and nothing is
  posted in chat. They work in guild, officer, group, whispers and custom channels, not in Say or the
  public channels.
- **Online dots:** whisper conversations show green or grey when the game says whether that person is
  online (friends, Battle.net friends, guild and group members, or someone who just wrote to you).
- **Several channels at once:** click the round indicators, or Ctrl / Shift / Alt-click.
- **Grouped or one-line messages**, with class icons, levels (when known), full names on Forever, and a
  choice of separators between speakers.
- **Eight themes** (Dark, Glass, Midnight, Ember, Alliance, Horde, Fel, Rose), each fading its own
  colours through the window background, with a preview when you point at one.
- **Your window:** font and text size, background opacity, fade when idle, lock, and a minimize that
  slides down to the title bar and input line.
- **Alerts:** optional pop-ups and sounds for whispers, your name, your own alert words and raid
  warnings, with quiet options for combat and instances.
- **Feeds:** Mentions, Watch (your alert words, from public chat), Boss & warnings, loot and system.
  Choose where NPC chatter, XP, achievements, notices and addon messages go, or hide them.
- **Up / Down** in the input line bring back your messages (with their channel) and `/` commands.
  Protected commands such as `/cast` and `/target` can only be recalled with the game's own **Alt+Up**.
- **Copy chat** to the clipboard, and a members / recent speakers drawer: click a name to whisper them.
- **Right-click a name** in the drawer or on a whisper conversation to invite to your group or guild, add
  as a friend, ignore, look them up or copy the name. Right-clicking a name in the messages opens the
  game's own menu, with **Invite to guild** added. Right-click a channel to mute it, or party and raid
  chat to close them.
- **Top drawer** (optional): switch it on in the Window settings, pick what it shows (loot, system,
  whispers, guild, any channel), and roll it up from the title bar to watch those beside your chat. It
  stays open when the window is minimized, and what you see there counts as read.
- **Instance mode** (optional): inside dungeons, raids or battlegrounds the window can minimize and the
  top drawer roll out with its own choice of chat. Your usual setup comes back when you leave.

## Install

**WowUp:** Get Addons > Install from URL, then paste this repository's address.

**By hand:** download the zip from [Releases](../../releases) and unpack it so you have
`World of Warcraft\<version folder>\Interface\AddOns\Blizzcord\Blizzcord.toc`, then restart the game.
The version folder is `_forever_` or `_retail_`. The same zip works in both.

## Commands
`/blizzcord` or `/bc`, or the gear in the title bar.

| Command | Does |
|---------|------|
| `/bc settings` | open the settings |
| `/bc test` | add sample chat to try the layout (not saved) |
| `/bc test enter` / `leave` | try instance mode without going anywhere |
| `/bc search <words>` | search your saved history |
| `/bc copy` | open the current view as text |
| `/bc reset` | restore the window's size and position |
| `/bc stock on` / `off` | show or hide Blizzard's chat |
| `/bc help` | list every command |

## Your chat history
Blizzcord saves chat, **including whispers**, for each character, and never trims it.
The game writes it on logout or `/reload` to a file on your own computer:

`WTF\Account\<account>\<realm>\<character>\SavedVariables\Blizzcord.lua`

Your history is never sent anywhere. (Reactions are the one thing Blizzcord sends: a short hidden addon
message to the people in that chat.) The file grows as you play. To erase your history, close the game and delete
that file and the `Blizzcord.lua.bak` beside it.

## Reporting a problem
Please open an issue with what you did, what you expected and what happened. `/bc debug` prints useful
details, and `/bc names` helps with name problems. Check screenshots for other players' names before
posting them.

## License
[MIT](LICENSE). You may use, change and share the code, provided the license notice stays with it.
