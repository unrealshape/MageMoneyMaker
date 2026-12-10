# Payment tracking and portal lock – design

Date: 2026-12-10 · Status: approved by user

## Intent

When several buyers are in the group at once, some of them travel through the portal without paying. Today the mage counts the received gold by hand, casts the portal once enough people paid, and walks away so nobody else can use it. The addon should take over the counting per player and keep new buyers away from an open portal.

## Goals

1. **Payment status per player.** The mage sees at a glance who in the group has paid and can remove non-payers before casting.
2. **Portal lock.** After a portal is cast, the addon stops new invitations and the advert while the mage is still near the portal, and warns with a sound when new requests arrive.

## Non-goals / anti-goals

- No message to party/raid chat. All feedback goes only to the mage's own chat window ("nobody should notice").
- No automatic kicking (the client protects kicking; only a click may do it).
- No comparison against the configured price: any positive gold amount counts as paid; the amount is shown.
- No persistence: payment status and lock are session-only.
- No automatic trade initiation.

## Part 1 – Payment status

- After every completed trade in which the mage received gold (`Trade:Complete`, `paid > 0`, same condition as income booking), the amount is added to the trade partner's payment record. Several payments add up.
- Applies to every group member, also players invited by hand (not only `Buyers` entries).
- Own chat window line (via `Messages.Print`): `Gold von <Name> erhalten (<amount>) – bezahlt <paid>/<members>`.
- Group list (window and mini-bar dropdown): per player a marker next to the destination: `✓ <amount>` (green) or `✗` (red). Header shows `Bezahlt <paid>/<members>`.
- New button `Unbezahlte kicken`, with the same two-click confirmation as `Alle kicken` (second click within 3 s, first 0.5 s ignored). Needs the same rights as kicking (leader, or assistant in a raid). Kicks only readable, unpaid members.
- A player's record is removed when they leave the group (roster update), like `Buyers:OnRoster`.
- Matching the trade partner to a group member uses the existing `Names.Key` / `Names.Same` logic.
- **Payment before joining** (user decision): a payment from a trade partner who is not (yet) in the group is stored and shown as soon as that player joins. If they do not join within 5 minutes, the record is dropped.
- **Reset per portal** (user decision): every portal cast clears all payment records. Whoever stays in the group must pay again for the next portal.
- `<members>` counts the other group members whose names are readable, without the mage. Unreadable members are not counted and cannot be kicked by `Unbezahlte kicken`. *(Opus' call)*

### Finding the buyer in the crowd (user decision: both)

- **Click on a name in the group list targets that player.** This needs a secure action button (`SecureActionButtonTemplate`, `type=target`, `unit=partyN/raidN`). It works only out of combat; in combat the unit attribute cannot be changed and the row shows the reason. The `x` kick button stays separate.
- **Raid target icons over unpaid players.** As group leader/assistant, the addon sets a raid target icon (`SetRaidTarget`) on every unpaid readable member and removes it after payment. Icons are unique per unit (max 8), so each unpaid player gets a different icon; the same icon is shown next to their name in the group list so the mage can match it. With more than 8 unpaid players, the rest get none. After a portal cast (reset), the remaining members are marked again. Icons are visible to the whole group (accepted by user). If `SetRaidTarget` is missing or refused, the feature stays off and `/mmm check` reports it. *(icon assignment: Opus' call)*

## Part 2 – Portal lock

- Trigger: `UNIT_SPELLCAST_SUCCEEDED` for the player with a portal spell (`Availability:PortalBySpell`, already hooked in `Controller/Events.lua`). The addon stores the player position (x, y, map/instance) and the time.
- Position source, in this order (like TomTom / HereBeDragons):
  1. `UnitPosition("player")` – world coordinates in yards.
  2. Fallback: `C_Map.GetBestMapForUnit` + `C_Map.GetPlayerMapPosition` converted with `C_Map.GetWorldPosFromMapPos`.
  3. None available: the lock works without distance (ends only by confirmation or timeout).
- While locked (distance < 40 yd to the stored point, same map/instance):
  - no automatic invitations; requests go to the request list (same path as other limits);
  - the advert button is disabled; tooltip names the reason;
  - on a new request: warning sound plus own chat line `Portal in der Nähe (<n> yd) – 40 yd weggehen oder bestätigen`, at most once every few seconds.
- The lock ends when any of:
  - the mage is ≥ 40 yd away (checked on the existing 5 s ticker and on each request / advert click);
  - the mage clicks `Freigeben` (mini bar and window);
  - 60 s have passed since the cast (portal duration). *(Opus' call)*
  - a different map/instance is reported.
- A manual click on `Einladen` in the request list is allowed while locked: it is the mage's deliberate choice. *(Opus' call)*
- `/mmm check` reports which position source is available.

## Approaches considered

1. **Per-player status + kick button + message** – chosen. Replaces manual counting fully.
2. Per-player status without kick button – less work, but kicking stays one by one.
3. Only counter + message – does not show *who* has not paid.

For the message channel: party chat was offered; user chose own chat window only.

## Constraints

- WoW: Forever client (interface 16001, Lua 5.1); kicking and public chat need a hardware event.
- Untested in game: `UnitPosition` / `C_Map` availability, `UNIT_SPELLCAST_SUCCEEDED` argument order in this client.
- Secret values (`issecretvalue`) must be handled like elsewhere in the addon.
- Tests run against the stand-in API in `tests/harness.lua`.

## Left to the builder / planner

- Where the payment store lives (proposed: new `Service/Payments.lua`, added to `MageMoneyMaker.toc`).
- Where the lock lives (proposed: new `Service/PortalLock.lua`) and how `Inviter` consults it (same mechanism as the existing "full"/"limit" reasons).
- Exact warning sound (a SOUNDKIT constant with numeric fallback, like the join sound).
- Exact throttle for the warning (proposed 5 s).
- Layout of the extra group-panel button and the `Freigeben` button.
- README update.

## Changes after review (user decisions, 2026-12-10)

- **Reset timing:** payments are reset when the portal lock ends (≥ 40 yd away, 60 s, map change or `Freigeben`), not at the cast. Only joined members' records are reset; pending pre-join payments survive.
- **Partial payment:** a member counts as paid only when the total amount is at least the configured price for their destination (unknown destination: portal price). Below that they show yellow as `Teilzahlung` and count as unpaid (marks, `Unbezahlte kicken`). If the price text cannot be parsed into copper, any positive amount counts as paid. This replaces the earlier non-goal "no comparison against the price".
- Raid marks, payment column and kick-unpaid are active only for a mage with the scanner enabled.
