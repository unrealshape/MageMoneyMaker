# MageMoneyMaker

An addon for WoW: Forever (patch 1.60.1, interface 16001) for mages who sell portals and conjured water to other players. In the game it appears under the title MoneyMaker.

## Status

The addon has not been tested in game. Its logic has only been checked by the included tests, which run against a stand-in for the game API.

The mini bar has not been tried in game either, including how it drags and how its buttons look.

These points are still open:

- whether the spell IDs are correct in WoW: Forever
- what the trade channel is called
- whether whispers can be sent without a key press or click
- in which order the client fires the events at the end of a trade

## What it does

- Invites a player who asks for a portal or water in chat, while the chat event is being handled and without a delay. It reads trade and other channels, say, yell and whispers, and each source can be switched off.
- Ignores messages that contain words typical of sellers or group searches. Outside of whispers a message also needs a buy word such as `wtb`, `lf`, `need` or `port`. For whispers that requirement is optional and off by default.
- Lets you choose the services: one tile per portal city of your faction and one for water. By default a service is active when the spell is learned (for water, any rank). You can override this by hand, which also allows switching on a spell that is not learned.
- Whispers a greeting with the price to the invited player.
- Whispers a farewell after a completed trade in which the other player paid gold. Greeting and farewell can each be switched off.
- Posts an advert with the active services and prices to the trade channel when you press a button. The client only allows public chat messages from a click or key press, so this cannot be automatic. If no trade channel is found, the advert is yelled instead.
- Counts income from completed trades.
- Counts what you spend on Runes of Portals and Runes of Teleportation at merchants.
- Shows net profit, income, rune costs, portals cast, paid trades and runes bought for the current session, today or in total. The session figures are lost on reload or logout.
- Shows a small movable bar with a status button, an advert button and a button for the window.
- Optionally plays a sound when someone joins the group, and converts a full party into a raid.

An invitation is only sent if you are not in a group, or are its leader or assistant and there is room. After inviting a player, further requests from that player are ignored for 60 seconds by default.

## Install

1. Download or clone this repository.
2. The folder must be named `MageMoneyMaker`. The ZIP download unpacks to `MageMoneyMaker-main`, so rename it.
3. Copy the folder to `World of Warcraft/_forever_/Interface/AddOns/`.
4. Restart the game or type `/reload`.

## Usage

`/mmm` opens and closes the window. Drag the header to move it. The button in the header (`Aktiv` or `Pausiert`) turns inviting on and off.

The mini bar is shown after login. Its buttons turn inviting on and off (`Aktiv` or `Pausiert`), post the advert (`Werbung`, with the same preview on hover as in the window) and open or close the window (`Fenster`). Drag it by the dotted grip or its border; the position is saved. Escape does not close it. Hide or show it with the `Mini-Leiste` option in the window or with `/mmm leiste`.

Service tiles: left click switches a service on or off, right click returns it to automatic. A spell you learn later becomes active on its own unless you switched that service off by hand.

Price fields: a plain number is read as gold, so `1` means `1g`. Other text such as `1g 50s` is used as written. The defaults are `1g` per portal and `20s` per stack of water.

The greeting (`Begrüßung`) and farewell (`Abschied`) texts can be edited. The greeting accepts these placeholders:

| Placeholder | Replaced with |
|---|---|
| `{name}` | name of the buyer |
| `{angebot}` | the offer with its price, for example `Portal to Orgrimmar: 1g` |
| `{ziel}` | the requested city, or water |
| `{preis}` | the price |

The farewell accepts `{name}` only. Messages longer than 255 bytes are cut off.

## Commands

`/magemoneymaker` is an alias for `/mmm`.

| Command | Effect |
|---|---|
| `/mmm` | open or close the window |
| `/mmm on`, `/mmm off` | turn inviting on or off |
| `/mmm leiste` | hide or show the mini bar |
| `/mmm werbung` | print a preview of the advert without sending it |
| `/mmm debug` | toggle messages that explain, among other things, why a request was ignored |
| `/mmm junk <word>` | add a word that causes a message to be ignored |
| `/mmm kauf <word>` | add a buy word |
| `/mmm cd <seconds>` | set the cooldown per player, a whole number from 0 |
| `/mmm reset` | reset the session statistics |

Any other input prints the list of commands. There is no command to remove an added word.

## Language

The window and the addon's own chat output are in German. This is the only UI language.

Messages to other players are in English by default. The `Deutsch` option switches the advert and the `{angebot}` and `{ziel}` placeholders to German. It does not translate your greeting and farewell texts, which are English until you change them.

## Tests

From the repository folder:

```
luajit tests/run.lua
```

The tests need LuaJIT or Lua 5.1 and nothing else. They have been run with LuaJIT.

## License

MIT, see `LICENSE`.
