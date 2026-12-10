# MageMoneyMaker

An addon for WoW: Forever (patch 1.60.1, interface 16001) for mages who sell portals and conjured water to other players. In the game it appears under the title MoneyMaker.

## Status

The addon has not been tested in game. Its logic has only been checked by the included tests, which run against a stand-in for the game API.

The mini bar, the window, the group controls and the request list have not been tried in game either, including how they look, drag and scale.

These points are still open:

- whether the spell IDs are correct in WoW: Forever
- what the trade channel is called
- whether whispers can be sent without a key press or click
- in which order the client fires the events at the end of a trade
- whether WoW: Forever allows kicking players and leaving the group from an addon button, and whether a raid assistant may kick
- whether whispers from an invited player reach the addon while that player is in the group
- in which form the client delivers the sender name in chat (with or without a surname, with a hyphen or a space)
- whether the trade channel posts the quote characters in the advert unchanged
- whether `UnitPosition` or `C_Map` world positions are available in WoW: Forever
- whether `SetRaidTarget` works for a party leader and for a raid assistant
- whether a secure target button in the group list targets the player
- in which order the client passes the arguments of `UNIT_SPELLCAST_SUCCEEDED`

`/mmm check` shows what the client offers. If something does not work, switch on `/mmm debug` and report the output together with the message that was not handled as expected.

## What it does

- Invites a player who asks for a portal or water in chat, while the chat event is being handled and without a delay. It reads trade and other channels, say, yell and whispers, and each source can be switched off.
- Invites in public chat only for a clear request: a service word with a destination (`wtb port org`, `port to uc`), a short message of a buy word and a city (`wtb org`), or water with a buy word. A city after `in`, `at` or `from` is where the buyer is, not where they want to go, and does not count as a destination.
- Puts an unclear request (for example `anyone port?` without a city) on the request list instead of inviting; the detected destination is shown in the row and the mage invites with one click.
- Ignores messages that contain words typical of sellers (including the adverts of other mages), thanks, summon requests and group searches. Outside of whispers a message also needs a buy word such as `wtb`, `lf`, `need` or `port`. For whispers that requirement is optional and off by default.
- Invites at once when a whisper says `inv` or `invite`, or asks like `port pls`, without naming a city, then whispers `Which city do you need?` (German with the `Deutsch` option; not sent when the greeting is switched off). When the player answers with a city, the addon whispers the price. `inv` alone in public chat never invites.
- Sends at most 10 automatic invitations per minute, and at most 2 to the same player in 10 minutes. Further buyers wait on the request list. The same happens when the group is full: with the `Auto-Raid` option (off by default) the addon first converts a full party into a raid, and the waiting buyer is invited by a click afterwards.
- Counts invitations of the last minute that are not yet accepted towards the group size. Without a group, 4 open invitations count as a full group unless `Auto-Raid` is on. A click on `Einladen` is judged by the real group size only.
- Handles failed invitations reported by the client. A player who is already in a group is put on the request list, and may be invited again by whispering `inv` or the like. A player who cannot be found is put on the request list. A player who declines is not invited automatically for 10 minutes; their requests go to the request list instead.
- If the game client blocks an automatic invitation or whisper, the addon says so in the chat window. From then on buyers wait on the request list and a click invites them; automatic greetings and farewells are dropped, while the whispers that follow a click still go out.
- Lets you choose the services: one icon per portal city of your faction and one for water. By default a service is active when the spell is learned (for water, any rank). You can override this by hand, which also allows switching on a spell that is not learned.
- Whispers a greeting with the price to the invited player.
- Remembers where each invited player wants to go and shows it next to their name in the group list, or `?` while unknown. It is filled or updated from their later whispers and party or raid chat. It is not saved, and it is forgotten when they leave the group, or some time after five minutes if they never join.
- Collects portal requests from public chat, say and yell that name no city, without inviting. The list is shown newest first with at most five entries, one per player, and each is gone after two minutes. Each row shows the detected destination, if there is one. `Einladen` invites the player (and asks for the city if it is still unknown, or whispers the price), `x` discards the request.
- Prints one line in your chat window for a new request, at most one every 5 seconds and one per player in 2 minutes.
- While paused it sends no invitations and no whispers, empties the request list, collects no new requests and disables the advert button. The group buttons, income and rune counting keep working.
- Whispers a farewell after a completed trade in which the other player paid gold. Greeting and farewell can each be switched off.
- Posts an advert with the active services and prices to the trade channel when you press a button. The client only allows public chat messages from a click or key press, so this cannot be automatic. If no trade channel is found, the advert is yelled instead.
- Counts income from completed trades: the gold you received minus the gold you gave, booked once per trade. Only a trade with a positive amount counts.
- Counts what you spend on Runes of Portals and Runes of Teleportation at merchants. A purchase is booked only when the gold taken from you matches its price exactly.
- Handles player names with a surname.
- Stays off on characters that are not mages: the status button shows `Kein Magier`, and there are no invitations, no advert, no income counting, no farewell and no join sound. The saved on/off setting is not changed.
- Shows net profit, income, rune costs, portals cast, paid trades and runes bought for the current session, today or in total. The session figures are lost on reload or logout.
- Keeps everything in a compact window with four tabs: overview, texts, options and requests. The window can be sized from 70 to 130 %.
- Lists the other group members in the window and in a dropdown of the mini bar. You can kick one player, kick all (a second click within 3 seconds confirms) or leave the group. Kicking needs group leadership, or in a raid the assistant role. Nothing is kicked or left automatically.
- Tracks who paid since the last portal. Gold received in a completed trade is compared with the price of the destination the player asked for (the portal price when the destination is unknown); several payments of one player are added up. A member counts as paid once the total reaches that price. Less than the price is a partial payment: it shows in yellow and counts as unpaid for raid icons and `Unbezahlte kicken`. If the price text cannot be read as an amount, any positive amount counts as paid. A payment from a player who is not in the group yet is kept for 5 minutes and counts once they join. Records are not saved; they are cleared when that player leaves the group, and for every member in the group when the portal lock ends (not at the cast), so whoever stays pays again for the next portal. Payments of players who have not joined yet are kept. Each payment prints `Gold von <name> erhalten (<Betrag>) – bezahlt <p>/<m>` in your own chat window, followed by `– Teilzahlung (<Betrag>/<Preis>)` for a partial payment.
- Payment tracking, raid icons and `Unbezahlte kicken` only work for a mage with the scanner on (`Aktiv`). Otherwise the payment column, the raid icons and `Bezahlt p/m` are hidden, and `Unbezahlte kicken` is disabled with the reason on hover.
- Shows the payments in the group list: `Bezahlt p/m` next to the heading, and in each row a ready-check check with the amount in green (for example `1g50s`; copper is left out once there is gold, so `12g34s`), `Teil <Betrag>` in yellow for a partial payment (the row tooltip reads `Teilzahlung: <Betrag> von <Preis>`), or a red ready-check cross. Members whose name the client hides get no mark and do not count.
- Puts raid target icons on members who have not paid, when you lead the party or lead or assist in the raid; at most 8 icons, and the group sees them. The icon goes away once the member pays. Icons you placed by hand on unpaid members are overwritten.
- Targets a player with a click on their name in the group list. In combat the click does nothing; the row tooltip says so.
- Kicks everybody who has not paid with `Unbezahlte kicken`: a second click within 3 seconds confirms, a second click within the first half second is ignored, and members whose name the client hides are never kicked. Whoever paid between the two clicks stays.
- Locks automatic invites and the advert after you cast a portal, while you stand within 40 yards of where you cast it. The lock ends when you move 40 yards away, change the map, after 60 seconds, or when you click `Freigeben`. While locked, automatic invites go to the request list, the advert button becomes `Freigeben`, and `Portal in der Nähe (<n> yd) – 40 yd weggehen oder 'Freigeben' klicken` (`Abstand unbekannt` without a position) is printed at most every 5 seconds. The warning sound plays only once per lock. A click on `Einladen` still invites. Without a usable position the lock ends only after 60 seconds or by `Freigeben`.
- Shows a small movable bar with a status button, an advert button, a group button, a request button and a button for the window.
- Optionally plays a sound when someone joins the group, and converts a full party into a raid.

An invitation is only sent if you are not in a group, or are its leader or assistant and there is room. After inviting a player, further requests from that player are ignored for 60 seconds by default.

## Install

1. Download `MageMoneyMaker-<version>.zip` from the [Releases page](https://github.com/unrealshape/MageMoneyMaker/releases).
2. Extract it into `World of Warcraft/_forever_/Interface/AddOns/`. The zip contains the `MageMoneyMaker` folder, so no renaming is needed.
3. Restart the game or type `/reload`.

## Usage

`/mmm` opens and closes the window. Drag the header to move it. The button in the header (`Aktiv` or `Pausiert`) turns inviting on and off.

The window has four tabs. `Übersicht` holds the service icons, the statistics for `Sitzung`, `Heute` or `Gesamt`, the runes in your bags, the group list and the advert button. `Texte` holds prices, greeting and farewell. `Optionen` holds the chat sources, the behaviour options, the size slider and the session reset. `Anfragen` holds the request list; the tab shows the number of open requests. Hover a request to read the whole message. Right after a row changes, its buttons ignore clicks for half a second.

For every invitation the addon prints `<name> -> <ziel> eingeladen` in your own chat window, with `?` while the destination is unknown.

The advert lists the active services and prices and ends with `Whisper 'inv' for instant invite!` (German: `Flüstere 'inv' für sofortige Einladung!`).

To change the size, drag the dotted corner at the bottom right or use the `Größe` slider on `Optionen` (70 to 130 % in steps of 5). The size is saved.

The group list shows five players per page; `<` and `>` turn the page in larger groups. `x` removes that player. `Alle kicken` asks for a second click (`Wirklich alle?`) within 3 seconds. `Gruppe verlassen` leaves the group after a second click (`Wirklich verlassen?`) within 3 seconds. A second click within the first half second is ignored, so a double click does not confirm. The `x` tooltip names the player; right after a row changes, its `x` ignores clicks for half a second. Disabled buttons explain the reason on hover. A player whose name the client hides is shown as `Unbekannt` and cannot be kicked.

Each row shows a raid target icon on the left for an unpaid member and, to the right of the destination, a check with the amount paid, `Teil <Betrag>` in yellow for a partial payment or a cross. The heading reads `Bezahlt p/m`. Without a mage with the scanner on, the icon, the payment column and the heading count are hidden. A click on a name targets that player; this does not work in combat, and the row tooltip then says so. `Unbezahlte kicken` below the other buttons kicks everybody who has not paid after a second click (`Wirklich alle Unbezahlten?`) within 3 seconds; it is disabled with an explanation when everybody paid or the scanner is off. Players who paid and stay in the group after the portal count as unpaid again only once the portal lock ends; the button tooltip says so. The same list with the same buttons opens from the mini bar.

After a portal cast the advert button in the window and on the mini bar reads `Freigeben` in red; hovering names the distance to the portal. A click lifts the lock and turns it back into the advert button; a second click within one second posts nothing. If the lock already ended on its own (distance, map change, 60 seconds) before the label changed back, the click posts the advert like the normal advert button (not while the scanner is paused).

The mini bar is shown after login. Its buttons turn inviting on and off (`Aktiv` or `Pausiert`), post the advert (`Werbung`, with the same preview on hover as in the window), open the group list (`Gruppe N`, where N counts the other members; the leave button there is `Verlassen`), open the request list (`Anfragen N`; only one of the two lists is open at a time) and open or close the window (`Fenster`). Drag it by the dotted grip or its border; the position is saved. Escape does not close it. Hide or show it with the `Mini-Leiste` option on the `Optionen` tab or with `/mmm leiste`.

Service icons: left click switches a service on or off, right click returns it to automatic; hovering shows the name and state. A spell you learn later becomes active on its own unless you switched that service off by hand.

Price fields: a plain number is read as gold, so `1` means `1g`. Other text such as `1g 50s` is used as written. The defaults are `1g` per portal and `20s` per stack of water. Escape in a text field restores the saved text.

The greeting (`Begrüßung`) and farewell (`Abschied`) texts can be edited. The greeting accepts these placeholders:

| Placeholder | Replaced with |
|---|---|
| `{name}` | name of the buyer |
| `{angebot}` | the offer with its price, for example `Portal to Orgrimmar: 1g` |
| `{ziel}` | the requested city, or water |
| `{preis}` | the price |

The farewell accepts `{name}` only. Messages longer than 255 bytes are cut off. A `|` or a colour code typed into a price or message text is sent as plain characters.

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
| `/mmm cd <seconds>` | set the cooldown per player, a whole number from 0 to 3600 |
| `/mmm reset` | reset the session statistics |
| `/mmm check` | self check: prints which game functions the client offers (invite, chat, kick, leave, raid conversion, merchant and item functions, spell lookup), whether `ERR_TRADE_COMPLETE` exists, the raid marking functions (`SetRaidTarget`, `GetRaidTargetIndex`; `abgelehnt` once the client refused a mark this session), the position source for the portal lock (`UnitPosition`, `C_Map` or `keine`), the joined trade channel, the spell IDs of every service and whether each is learned, and whether inviting is on and which chat sources are read. Nothing is sent or changed. |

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

All Rights Reserved. You may use the addon in game for your personal use. Redistribution, re-uploading, modification for distribution and sale need written permission. See `LICENSE`.
