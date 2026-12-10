# Payment Tracking and Portal Lock Implementation Plan

> Ausführung: über die Pipeline-Agenten laut ~/.claude/CLAUDE.md

**Goal:** Track per group member who paid gold since the last portal, let the mage kick and find non-payers, and lock automatic invites and the advert while the mage still stands next to a freshly cast portal.

**Architecture:** Three new session-only services (`Service/Payments.lua`, `Service/PortalLock.lua`, `Service/RaidMarks.lua`) hold the state; existing services (`Trade`, `Inviter`, `Group`, `Messages`) consult them at call time via `ns.<Module>`. `Controller/Events.lua` wires portal casts, roster updates and the 5 s ticker; `Controller/Commands.lua` reports the new client functions. UI gets a pool of secure target buttons (`UI/TargetButtons.lua`, parented to `UIParent`, released before combat so the window and bar never become protected), a payment column and an `Unbezahlte kicken` button in `UI/GroupPanel.lua`, and the advert button turns into `Freigeben` while locked (`UI/Widgets.lua`).

**Tech Stack:** Lua 5.1, WoW: Forever client (interface 16001, Classic-era API), tests via `luajit tests/run.lua` against the stand-in API in `tests/wow.lua` + `tests/harness.lua`.

**Spec:** `/Users/fatih/Desktop/dev/MageMoneyMaker/docs/superpowers/specs/2026-12-10-payments-portal-lock-design.md` (approved). Executors read spec and plan.

## Global Constraints

- Interface 16001, Lua 5.1 only (no `goto`, no integer division `//`, no `table.unpack`; use `unpack`).
- No new dependencies, no new SavedVariables: payment records and lock are session-only.
- No output to party/raid chat. All feedback only via `ns.Messages.Print` (own chat window).
- No automatic kicking; kicking only from a click handler (`Group:Kick` path).
- Any positive gold amount counts as paid; no comparison against the configured price.
- No automatic trade initiation.
- Every client value that can be secret is checked with the existing local `IsSecret` pattern (`issecretvalue and issecretvalue(v) or false`) before comparing, concatenating or doing arithmetic.
- Optional client functions are looked up at call time and wrapped in `pcall` where the client may refuse (`SetRaidTarget`, `UnitPosition`, `C_Map.*`, `PlaySound`).
- TOC lists layers bottom-up (`tests/layers_spec.lua` enforces Data < Repository < Service < Controller < UI).
- Code, comments, commit messages in English; UI strings and own-chat lines in German, exactly as given in this plan.
- Constants (copied from spec / decided here): lock radius `40` yd, lock max duration `60` s, pre-join payment lifetime `300` s, warning throttle `5` s, max raid icons `8`, kick confirmation `3` s (`Group.CONFIRM_SECONDS`), first `0.5` s of a confirmation ignored (`CONFIRM_DELAY` in GroupPanel).
- **Pipeline rule (user CLAUDE.md):** implementation agents write/extend specs in `tests/` but do **not** run tests, linters or builds. `test-runner` runs `luajit tests/run.lua` exactly once at the end (Task 12). No commits unless the main session is told so by the user; never on `main`.
- Branch: `feature/payments-portal-lock` (already checked out).

## Review Focus

1. **A member pays between the first and the second click on `Unbezahlte kicken`** -> must not be kicked: the unpaid set is recomputed on the confirming click. Test in Task 2 (`kick unpaid recomputes the set on confirm`).
2. **`SetRaidTarget(unit, icon)` with the icon the unit already carries toggles it off in Classic** -> the addon must never call it with the icon the unit already has. Test in Task 4 (`sync never re-applies an icon the unit already carries`).
3. **Combat starts while the group list is open** -> all secure target buttons are hidden and detached in `PLAYER_REGEN_DISABLED`; nothing secure is touched while `InCombatLockdown()` is true; after combat they come back. Test in Task 6 (`combat releases target buttons and restores them afterwards`); harness asserts on any secure call in combat.
4. **No position source at cast time (`UnitPosition` nil inside instances, `C_Map` missing)** -> the lock still starts and ends only by `Freigeben` or after 60 s, without Lua errors. Test in Task 3 (`lock without position ends only by time or release`).
5. **Existing specs cast a portal and then chat** (e.g. `tests/services_spec.lua`) -> with the new lock those invites would be withheld. Task 5 must check every spec that fires `UNIT_SPELLCAST_SUCCEEDED` with a portal spell and keep its intent (move the player away with `w:moveTo` or advance 60 s before the chat). Test: the full suite in Task 12.

---

## File Structure

| File | Action | Responsibility | Task |
|---|---|---|---|
| `tests/wow.lua` | Modify | stand-ins: combat lockdown, secure template, position, raid target API, helpers | 1 |
| `Service/Group.lua` | Modify | `unit` per member, kick-unpaid with two-click confirmation | 2 |
| `Service/Payments.lua` | Create | payment records per player, summary, unpaid list, reset, roster/purge | 2 |
| `Service/Trade.lua` | Modify | record payment in `Trade:Complete` | 2 |
| `Service/PortalLock.lua` | Create | lock state, position sources, distance, warning | 3 |
| `Service/Inviter.lua` | Modify | withhold automatic invites while locked, warn | 3 |
| `Service/Messages.lua` | Modify | `PostAd` refuses while locked | 3 |
| `Service/RaidMarks.lua` | Create | raid icons on unpaid members | 4 |
| `Controller/Events.lua` | Modify | wiring: cast, roster, leader change, tickers, refusals, onChange | 5 |
| `Controller/Commands.lua` | Modify | `/mmm check` lines | 5 |
| `UI/TargetButtons.lua` | Create | pool of secure target buttons, combat handling | 6 |
| `UI/GroupPanel.lua` | Modify | payment column, raid icon, `Bezahlt p/m`, `Unbezahlte kicken`, name click | 6 |
| `UI/Window.lua`, `UI/Bar.lua` | Modify | release target buttons when the list hides | 6 |
| `UI/Widgets.lua` | Modify | advert button becomes `Freigeben` while locked | 7 |
| `MageMoneyMaker.toc` | Modify | new files in load order | 2, 3, 4, 6 |
| `tests/run.lua` | Modify | register new spec files | 2, 3, 4, 6 |
| `README.md` | Modify | document behaviour | 8 |

TOC order after all tasks (Service and UI parts):

```
Service\Requests.lua
Service\PortalLock.lua
Service\Inviter.lua
Service\Trade.lua
Service\Merchant.lua
Service\Group.lua
Service\Payments.lua
Service\RaidMarks.lua
Controller\Events.lua
Controller\Commands.lua
UI\Widgets.lua
UI\Scaling.lua
UI\TargetButtons.lua
UI\GroupPanel.lua
...
```

Modules reference each other only at call time (`ns.Payments:...` inside function bodies), never as file-level locals captured before the module is loaded, except where the module is listed earlier in the TOC.

## Pipeline Order

1. Tasks 1–5: `backend-oop` (sequential, same agent run or one per task).
2. Tasks 6–8: `frontend-oop` (after Tasks 2–5 are done: service contracts fixed).
3. Task 9: `qa-usability` (read-only review; findings to Task owner).
4. Task 10: `security-redteam` (short review; mostly n/a).
5. Task 11: `wow-addon-specialist` (read-only in-game fitness review).
6. Task 12: `test-runner` once, at the very end. Findings from 9–12 go back to `backend-oop` (Service/Controller) or `frontend-oop` (UI); after fixes for test failures `test-runner` runs again.

No `db-architect` step (no database).

---

### Task 1: Stand-in API for combat, secure buttons, position and raid targets

**Agent:** `backend-oop`

**Files:**
- Modify: `tests/wow.lua`

**Interfaces:**
- Produces (for all later specs):
  - Boot options: `position = "unit" | "map" | "none"` (default `"unit"`), `raidMarks = true | false` (default `true`; `false` leaves `SetRaidTarget`/`GetRaidTargetIndex` undefined), `markFails = true` makes `SetRaidTarget` raise an error.
  - State: `w.state.combat` (bool, default false), `w.state.pos = { x = 0, y = 0, map = 1 }`.
  - Records: `w.marks` (unit -> icon), `w.markCalls` (list of `{ unit, icon }`).
  - Helpers: `w:moveTo(x, y, map)` (map optional, keeps current), `w:combat(on)`, `w:cast(spellID)` (fires `UNIT_SPELLCAST_SUCCEEDED` with `"player", "cast", spellID`).
  - Widgets created with template `"SecureActionButtonTemplate"` allow `SetAttribute(name, value)`, `GetAttribute(name)`; on such widgets `SetAttribute`, `Show`, `Hide`, `SetPoint`, `ClearAllPoints` assert `not w.state.combat` with message `"secure frame changed in combat"`.

- [ ] **Step 1: Extend `STUBS`** with `"InCombatLockdown", "UnitPosition", "C_Map", "SetRaidTarget", "GetRaidTargetIndex"` so each boot clears them.

- [ ] **Step 2: Secure template in `newWidget`.** When `template == "SecureActionButtonTemplate"`, extend the allowed set with `SetAttribute GetAttribute` and set `_secure = true`, `_attrs = {}`. Add `methods.SetAttribute(self, k, v)` and `methods.GetAttribute(self, k)`. In `methods.Show`, `methods.Hide`, `methods.SetPoint`, `methods.ClearAllPoints`, `methods.SetAttribute`: `if self._secure then assert(not self._w.state.combat, "secure frame changed in combat") end` as first line. `Button` already allows `RegisterForClicks`.

- [ ] **Step 3: Stand-ins in `install`.**
  - `InCombatLockdown = function() return state.combat end`
  - `opts.position == "unit"`: `UnitPosition = function(unit) if unit ~= "player" then return nil end return state.pos.y, state.pos.x, 0, state.pos.map end`
  - `opts.position == "map"`: `C_Map = { GetBestMapForUnit = function() return 1415 end, GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.5 end } end, GetWorldPosFromMapPos = function() return state.pos.map, { GetXY = function() return state.pos.x, state.pos.y end } end }` (no `UnitPosition`).
  - `opts.position == "none"`: neither defined.
  - `opts.raidMarks ~= false`: `SetRaidTarget(unit, icon)`: if `opts.markFails` then `error("blocked")`; append `{ unit, icon }` to `w.markCalls`; if `icon == 0` or `w.marks[unit] == icon` then `w.marks[unit] = nil` (Classic toggles an icon set twice) else `w.marks[unit] = icon`. `GetRaidTargetIndex(unit)` returns `w.marks[unit]`.
- [ ] **Step 4: Defaults and state.** Add `position = "unit"`, `raidMarks = true` to `DEFAULT_OPTS`; add `combat = false`, `pos = { x = 0, y = 0, map = 1 }` to `state`; add `marks = {}`, `markCalls = {}` to the instance.

- [ ] **Step 5: Helpers on `Instance`.**
  - `moveTo(x, y, map)`: sets `state.pos.x, state.pos.y` and `state.pos.map = map or state.pos.map`.
  - `combat(on)`: on -> `self:fire("PLAYER_REGEN_DISABLED")` then `state.combat = true`; off -> `state.combat = false` then `self:fire("PLAYER_REGEN_ENABLED")` (client order: the disable event still allows secure changes).
  - `cast(spellID)`: `self:fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", spellID)`.

- [ ] **Step 6: Do not run tests** (user rule; Task 12 runs them).

---

### Task 2: Payments service, Group kick-unpaid, Trade hook

**Agent:** `backend-oop`

**Files:**
- Create: `Service/Payments.lua`
- Modify: `Service/Group.lua`, `Service/Trade.lua:91-97`, `MageMoneyMaker.toc`, `tests/run.lua`
- Test: create `tests/payments_spec.lua`; extend `tests/group_spec.lua`, `tests/trade_spec.lua`

**Interfaces:**
- Consumes: `ns.Names.Key`, `ns.Names.Same`, `ns.Names.InGroup`, `ns.Messages.Print`, `ns.Messages.Money`, `ns.Safe`, harness from Task 1.
- Produces:
  - `Group:Members()` entries now `{ name = string|nil, display = string, secret = bool, unit = "partyN"|"raidN" }`.
  - `Payments.PENDING_SECONDS = 300`
  - `Payments.Short(copper) -> string` — compact amount: gold, silver, copper parts joined without spaces, zero parts left out; `0` -> `"0c"`. Examples: `10000 -> "1g"`, `15000 -> "1g50s"`, `2000 -> "20s"`, `2550 -> "25s50c"`, `5 -> "5c"`.
  - `Payments:Record(name, copper) -> nil` — adds `copper` to the record of `name` (matched with `Names.Same` against stored keys); new record stores `{ name = name, amount = copper, at = GetTime(), joined = Names.InGroup(name) }`; prints the line below; calls `onChange` through `ns.Safe`. Ignores nil/secret name and non-positive amounts.
  - `Payments:Amount(name) -> number|nil` — total for that player; `nil` for unknown names and for records that are not joined and older than `PENDING_SECONDS`.
  - `Payments:Summary() -> paid:number, members:number` — `members` = readable other members (`member.name ~= nil` in `Group:Members()`), `paid` = those of them with `Amount > 0`.
  - `Payments:Unpaid() -> { { name = string, unit = string }, ... }` in `Group:Members()` order; readable members only.
  - `Payments:Reset()` — drops all records (also not yet joined ones), calls `onChange`.
  - `Payments:OnRoster()` — per record: in group -> `joined = true`; not in group and joined -> removed; not joined and older than `PENDING_SECONDS` -> removed. Does not call `onChange` (the roster handler refreshes).
  - `Payments:Purge()` — removes not-joined records older than `PENDING_SECONDS`.
  - `Payments.onChange` — set by Events (Task 5).
  - `Group:CanKickUnpaid() -> ok:boolean, why:string|nil` — `Group:CanKick()` first; then if `#ns.Payments:Unpaid() == 0` -> `false, "Alle lesbaren Mitglieder haben bezahlt."`.
  - `Group:KickUnpaid() -> count:number` — kicks each name of a fresh `Payments:Unpaid()` via `self:Kick(name)`.
  - `Group:IsUnpaidArmed() -> boolean` — own `unpaidArmedAt`; expires after `CONFIRM_SECONDS` or when `CanKickUnpaid()` fails.
  - `Group:RequestKickUnpaid() -> "empty"|"denied"|"armed"|"kicked"` — same shape as `RequestKickAll`: `armed = IsUnpaidArmed()`; `Count() == 0` -> `"empty"`; `not CanKickUnpaid()` -> `"denied"`; armed -> clear, `KickUnpaid()`, `"kicked"`; else arm, `"armed"`.
  - `Group:Leave()` also clears `unpaidArmedAt`.

Own chat line in `Record` (exact, en dash U+2013 as in the spec):

```lua
Print("Gold von " .. name .. " erhalten (" .. Money(copper) .. ") – bezahlt " .. paid .. "/" .. members)
```
`name` is printed as received (full name from `Trade`); `paid, members` from `Summary()` after storing.

- [ ] **Step 1: Write the failing tests** in `tests/payments_spec.lua` (use the `open`/`complete` helpers as in `tests/trade_spec.lua`; `local P = function() return MageMoneyMaker.Payments end`):

```lua
test("a paid trade marks the member as paid and prints the count", function()
  local w = Wow.boot({ members = { "Alice", "Bob" } })
  open(w, 10000, "Alice"); complete(w)
  eq(P():Amount("Alice"), 10000)
  eq({ P():Summary() }, { 1, 2 })
  has(w.printed[#w.printed], "Gold von Alice erhalten (")
  has(w.printed[#w.printed], ") – bezahlt 1/2")
end)

test("several payments add up", function()  -- 10000 + 5000 -> Amount 15000, Summary {1,1}
test("a trade without gold records nothing")   -- money 0 -> Amount nil, no "Gold von" line
test("a non-mage records nothing")             -- Wow.boot({ class = "WARRIOR", members = {"Alice"} }) -> Amount nil
test("a payment before joining shows once the player joins", function()
  local w = Wow.boot({ members = { "Bob" } })
  open(w, 10000, "Alice"); complete(w)
  eq({ P():Summary() }, { 0, 1 })
  w:join("Alice")
  eq({ P():Summary() }, { 1, 2 })
end)
test("a payment before joining is dropped after five minutes", function()
  -- record, w:advance(301), w:join("Alice") -> Amount("Alice") == nil, Summary {0,2}
end)
test("leaving the group drops the record")      -- member pays, w:leave("Alice"), w:join("Alice") -> Amount nil
test("reset clears every record")               -- two payers, P():Reset() -> Summary {0,2}, Amount nil
test("a partner with surname matches the roster name")  -- members {"Alice Smith"}; open(w, 10000, "Alice", "Smith"); complete -> Amount("Alice Smith") == 10000 and Amount("Alice") == 10000
test("unreadable members are neither counted nor listed as unpaid", function()
  local w = Wow.boot({ members = { "Bob" } })
  w.state.group.members[2] = w:secret("Eve"); w:fire("GROUP_ROSTER_UPDATE")
  eq({ P():Summary() }, { 0, 1 })
  eq(#P():Unpaid(), 1)
  eq(P():Unpaid()[1], { name = "Bob", unit = "party1" })
end)
test("short amounts", function()
  eq(P().Short(10000), "1g"); eq(P().Short(15000), "1g50s"); eq(P().Short(2000), "20s")
  eq(P().Short(2550), "25s50c"); eq(P().Short(5), "5c"); eq(P().Short(0), "0c")
end)
```

Extend `tests/group_spec.lua`:

```lua
test("members carry their unit token")          -- party: Members()[1].unit == "party1"; raid: skips player, unit "raidN"
test("kick unpaid needs two clicks and kicks only non-payers") -- members {"Alice","Bob"}, Alice paid; RequestKickUnpaid() == "armed", advance(1), with w.state.hardware = true: == "kicked"; w.kicks == {"Bob"}
test("kick unpaid recomputes the set on confirm") -- arm with Alice+Bob unpaid; Bob pays; confirm -> w.kicks == {"Alice"}
test("kick unpaid is denied when everybody paid") -- CanKickUnpaid() -> false, "Alle lesbaren Mitglieder haben bezahlt."; RequestKickUnpaid() == "denied"
test("kick unpaid needs leadership")             -- state.group.leader = false -> RequestKickUnpaid() == "denied"
test("kick unpaid confirmation expires after three seconds") -- arm, advance(3.1), IsUnpaidArmed() == false
```
(`Group:Kick` asserts a hardware event in the harness: call `RequestKickUnpaid` inside a fake click or set `w.state.hardware = true` around the call and reset it.)

Extend `tests/trade_spec.lua`: `test("a paid trade records the payment once although the end is reported twice")` — fire `UI_INFO_MESSAGE` complete and `CHAT_MSG_SYSTEM` complete -> `Amount == 10000`.

Adjust existing `group_spec` assertions that compare whole member tables (lines ~6, 26, 120) to include `unit`.

- [ ] **Step 2: Do not run tests.**

- [ ] **Step 3: Implement.**
  - `Service/Group.lua`: `Member(unit)` returns tables with `unit = unit` in all three branches; add `unpaidArmedAt` and the four functions above next to the kick-all functions.
  - `Service/Payments.lua`: `local entries = {}` keyed by `Names.Key(name)`; a private `Find(name)` exactly like `Buyers.lua` `Find` (exact key, then `Names.Same`). `Amount(name)` resolves the record through `Find(name)`. `Short` is a plain function (`Payments.Short`).
  - `Service/Trade.lua` inside the `paid > 0 and not ns.Inviter.notMage` block, after `Stats:Add("trades", 1)`: `if who then ns.Payments:Record(who, paid) end`.
  - `MageMoneyMaker.toc`: `Service\Payments.lua` after `Service\Group.lua`.
  - `tests/run.lua`: add `"payments_spec"` to `SPECS` (after `"group_spec"`).

- [ ] **Step 4: Do not run tests.**

---

### Task 3: Portal lock service, Inviter and advert integration

**Agent:** `backend-oop`

**Files:**
- Create: `Service/PortalLock.lua`
- Modify: `Service/Inviter.lua` (`OnChat`), `Service/Messages.lua` (`PostAd`), `MageMoneyMaker.toc`, `tests/run.lua`
- Test: create `tests/portallock_spec.lua`

**Interfaces:**
- Consumes: `ns.Messages.Print`, harness helpers `w:cast`, `w:moveTo`, boot option `position`.
- Produces:
  - `PortalLock.RADIUS = 40`, `PortalLock.DURATION = 60`, `PortalLock.WARN_SECONDS = 5`
  - `PortalLock:Position() -> x:number|nil, y:number|nil, map:any|nil, source:"UnitPosition"|"C_Map"|nil`
    1. `UnitPosition("player")` via `pcall`: returns `posY, posX, posZ, instanceID`; usable when first two are non-secret numbers; result `posX, posY, instanceID, "UnitPosition"`.
    2. Fallback: `C_Map.GetBestMapForUnit("player")` -> `mapID`; `C_Map.GetPlayerMapPosition(mapID, "player")` -> `pos`; `C_Map.GetWorldPosFromMapPos(mapID, pos)` -> `continentID, world`; `world:GetXY()` -> x, y; result `x, y, continentID, "C_Map"`. Each call inside one `pcall`; any nil/secret -> no result.
    3. Otherwise `nil`.
  - `PortalLock:Source() -> "UnitPosition"|"C_Map"|"keine"` (for `/mmm check`; reads a position, changes nothing).
  - `PortalLock:Start()` — stores `lockedAt = GetTime()` and `origin = { x, y, map, source }` or `nil` when no position.
  - `PortalLock:IsLocked() -> locked:boolean, distance:number|nil` — ends the lock (clears state) when: `GetTime() - lockedAt >= DURATION`; or origin and current position share the source and `map` differs; or same source and distance `>= RADIUS`. Distance = `math.floor(sqrt(dx*dx + dy*dy))`, returned only while locked and measurable. No current position or a different source -> stays locked, distance `nil`. Never calls `onChange`.
  - `PortalLock:Release()` — clears the lock.
  - `PortalLock:Tick() -> changed:boolean` — `local now = self:IsLocked()`; returns `now ~= wasLocked` and stores `wasLocked = now`. `Start` sets `wasLocked = true`, `Release` sets `wasLocked = false`.
  - `PortalLock:Warn()` — if locked and (`lastWarn == nil` or `GetTime() - lastWarn >= WARN_SECONDS`): `pcall(PlaySound, SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")` and print the line below; sets `lastWarn`.

Warning line (exact):

```lua
Print("Portal in der Nähe (" .. (distance and (distance .. " yd") or "Abstand unbekannt")
  .. ") – " .. PortalLock.RADIUS .. " yd weggehen oder bestätigen")
```

Inviter changes (`Service/Inviter.lua`):
- New local `local PORTAL = "Portal in der Nähe"`.
- In the `ok, why` chain of `OnChat`, directly after the `invitesBlocked` branch: `elseif ns.PortalLock:IsLocked() then ok, why = false, PORTAL`.
- After `ns.Requests:Add(sender, msg, d)` in the `not ok` branch: `if why == PORTAL then ns.PortalLock:Warn() end`.
- In the `action == "list"` branch, after `Requests:Add`: `if ns.PortalLock:IsLocked() then ns.PortalLock:Warn() end`.
- `InviteRequest` (click) is unchanged: clicked invites are allowed while locked.

Messages change (`Service/Messages.lua` `PostAd`), after the paused check:
`if ns.PortalLock:IsLocked() then self.Print("Portal in der Nähe: Werbung gesperrt.") return end`

- [ ] **Step 1: Write the failing tests** in `tests/portallock_spec.lua` (`local L = function() return MageMoneyMaker.PortalLock end`; portal spell `11417` = Orgrimmar, known by default; until Task 5 wires the cast event, call `L():Start()` directly — Task 5 adds the event-driven variants):

```lua
test("start locks while the mage stands at the portal", function()
  local w = Wow.boot()
  L():Start()
  eq({ L():IsLocked() }, { true, 0 })
  w:moveTo(39, 0); eq({ L():IsLocked() }, { true, 39 })
  w:moveTo(40, 0); eq(L():IsLocked(), false)
end)
test("the lock ends after sixty seconds")                -- Start, advance(59.9) locked, advance(0.1) not locked
test("a different map ends the lock")                    -- Start, moveTo(0, 0, 2) -> false
test("release ends the lock")                            -- Start, Release -> false
test("the map fallback measures in world coordinates")   -- boot position = "map"; Start; moveTo(30, 0) -> {true, 30}; moveTo(50, 0) -> false
test("lock without position ends only by time or release", function()
  local w = Wow.boot({ position = "none" })
  L():Start()
  eq({ L():IsLocked() }, { true, nil })
  w:moveTo(500, 0); eq(L():IsLocked(), true)
  w:advance(60); eq(L():IsLocked(), false)
end)
test("tick reports the end once")                        -- Start (sets wasLocked); Tick() == false; moveTo(50, 0); Tick() == true; Tick() == false
test("source names the first usable position function")  -- default "UnitPosition"; position "map" -> "C_Map"; "none" -> "keine"
test("a locked request is listed, warned once per five seconds", function()
  local w = Wow.boot()
  L():Start()
  w:chat("CHAT_MSG_CHANNEL", "wtb port org", "Buyer")
  eq(#w.invites, 0)
  eq(MageMoneyMaker.Requests:Count(), 1)
  eq(#w.sounds, 1); eq(w.sounds[1], 8959)
  has(w.printed[#w.printed - 1] .. w.printed[#w.printed], "Portal in der Nähe (0 yd) – 40 yd weggehen oder bestätigen")
  w:chat("CHAT_MSG_CHANNEL", "wtb port org", "Other")
  eq(#w.sounds, 1)
  w:advance(5)
  w:chat("CHAT_MSG_CHANNEL", "wtb port uc", "Third")
  eq(#w.sounds, 2)
end)
test("a click on Einladen still invites while locked")   -- Start; Requests:Add("Buyer", "port?", nil); Inviter:InviteRequest("Buyer") == "invited"
test("invites resume after walking away")                -- Start; moveTo(50, 0); chat -> invites == {"Buyer"}
test("the advert is refused while locked")               -- Start; w:click? no: call Messages:PostAd() with w.state.hardware = true -> #w.sent == 0, printed "Portal in der Nähe: Werbung gesperrt."
```
(Use a "has any printed line" helper instead of index arithmetic where the request line `Anfrage: ...` may come first.)

- [ ] **Step 2: Do not run tests.**

- [ ] **Step 3: Implement** `Service/PortalLock.lua` with the interface above; module-local state `lockedAt, origin, wasLocked, lastWarn`. Add `Service\PortalLock.lua` to the TOC directly before `Service\Inviter.lua`; add `"portallock_spec"` to `SPECS` in `tests/run.lua`. Apply the Inviter and Messages changes.

- [ ] **Step 4: Do not run tests.**

---

### Task 4: Raid target icons on unpaid members

**Agent:** `backend-oop`

**Files:**
- Create: `Service/RaidMarks.lua`
- Modify: `MageMoneyMaker.toc`, `tests/run.lua`
- Test: create `tests/raidmarks_spec.lua`

**Interfaces:**
- Consumes: `ns.Payments:Unpaid()`, `ns.Group:Members()`, `ns.Names.Key`, `ns.Messages.Print`.
- Produces:
  - `RaidMarks.ICONS = 8`
  - `RaidMarks.FUNCTIONS = { "SetRaidTarget", "GetRaidTargetIndex" }` (for `/mmm check`)
  - `RaidMarks:Available() -> boolean` — both globals are functions and not blocked.
  - `RaidMarks:CanMark() -> boolean` — in a group; raid: leader or assistant; party: leader.
  - `RaidMarks:Sync()` — see algorithm.
  - `RaidMarks:IconFor(name) -> number|nil` — icon assigned to that member (by `Names.Key`).
  - `RaidMarks:Block()` — sets `blocked = true`, clears assignments, prints once `"Raid-Markierungen vom Client abgelehnt: bleiben für diese Sitzung aus."`.

Sync algorithm (module-local `assigned = {}` key -> icon):

```
if not Available() or not CanMark(): wipe(assigned); return
unpaid = Payments:Unpaid(); unitOf = key -> unit for every readable member
-- 1. unassign: for key, icon in assigned not in the unpaid set:
--      unit = unitOf[key]; if unit and GetRaidTargetIndex(unit) == icon then SetRaidTarget(unit, 0) end
--      assigned[key] = nil
-- 2. assign: for each unpaid entry in order without an icon: lowest free icon 1..ICONS; none free -> no icon
-- 3. apply: for each unpaid entry with an icon: if GetRaidTargetIndex(unit) ~= icon then SetRaidTarget(unit, icon) end
-- every SetRaidTarget call through pcall; a failed call -> self:Block() and stop
```

Never call `SetRaidTarget` with the icon the unit already carries (the client toggles it off). Icons set by other players on paid members are left alone.

- [ ] **Step 1: Write the failing tests** in `tests/raidmarks_spec.lua` (`local R = function() return MageMoneyMaker.RaidMarks end`):

```lua
test("each unpaid member gets its own icon", function()
  local w = Wow.boot({ members = { "Alice", "Bob" } })
  R():Sync()
  eq(w.marks, { party1 = 1, party2 = 2 })
  eq(R():IconFor("Bob"), 2)
end)
test("a payment removes the icon and frees it")           -- Alice pays (Payments:Record), Sync -> marks {party2 = 2}; IconFor("Alice") == nil
test("sync never re-applies an icon the unit already carries") -- Sync twice -> #w.markCalls == 2
test("more than eight unpaid members: the rest get none") -- raid with 10 members, leader -> 8 marks, IconFor of 9th and 10th nil
test("reset marks everybody again")                       -- Alice paid, Payments:Reset(), Sync -> party1 marked again
test("without leadership nothing is marked")              -- leader false -> #w.markCalls == 0
test("an assistant marks in a raid")                      -- raid, leader false, assistant true -> marks set
test("missing functions keep the feature off")            -- boot raidMarks = false -> Sync no error, IconFor nil
test("a refused call blocks marking for the session")     -- boot markFails = true -> Sync prints the block line once, Available() == false, second Sync prints nothing new
test("unreadable members are not marked")                 -- secret member -> no mark for its unit
```

- [ ] **Step 2: Do not run tests.**

- [ ] **Step 3: Implement** `Service/RaidMarks.lua`; TOC: after `Service\Payments.lua`; `tests/run.lua`: add `"raidmarks_spec"` after `"payments_spec"`.

- [ ] **Step 4: Do not run tests.**

---

### Task 5: Controller wiring and self check

**Agent:** `backend-oop`

**Files:**
- Modify: `Controller/Events.lua`, `Controller/Commands.lua`
- Test: extend `tests/portallock_spec.lua`, `tests/payments_spec.lua`, `tests/raidmarks_spec.lua`, `tests/commands_spec.lua`; review `tests/services_spec.lua`, `tests/robust_spec.lua`, `tests/stats_spec.lua` (and every other spec firing `UNIT_SPELLCAST_SUCCEEDED` with a portal spell)

**Interfaces:**
- Consumes: everything produced in Tasks 2–4.
- Produces: event-driven behaviour; `/mmm check` lines `Raid-Markierung: <functions or FEHLT>` and `Positionsquelle: UnitPosition|C_Map|keine`.

Events changes (`Controller/Events.lua`):
- Next to `ns.Buyers.onChange`: `ns.Payments.onChange = function() ns.RaidMarks:Sync() Events:Changed() end`.
- `UNIT_SPELLCAST_SUCCEEDED`: when `Availability:PortalBySpell(spellID)`: `Stats:Add("portals", 1)`, `ns.PortalLock:Start()`, `ns.Payments:Reset()` (its onChange syncs marks and refreshes views).
- `GROUP_ROSTER_UPDATE`: after `ns.Group:IsLeaveArmed()` add `ns.Group:IsUnpaidArmed()`; after `ns.Buyers:OnRoster()` add `ns.Payments:OnRoster()` and `ns.RaidMarks:Sync()`.
- `PARTY_LEADER_CHANGED`: add `ns.Group:IsUnpaidArmed()` and `ns.RaidMarks:Sync()` before `Events:Changed()`.
- `OnActionRefused`: new branch before the generic one: `elseif fn:find("SetRaidTarget", 1, true) then ns.RaidMarks:Block()`.
- 300 s ticker: add `ns.Payments:Purge()`.
- 5 s ticker: `if ns.PortalLock:Tick() or ns.Requests:Count() ~= reportedRequests then Events:Changed() end` (`Tick` must run every time; evaluate it first into a local).
- No new events are registered here (combat events belong to `UI/TargetButtons.lua`), so `Events.missing` expectations in `robust_spec` stay valid.

Commands changes (`Controller/Commands.lua`):
- `CAPABILITIES`: append `{ label = "Raid-Markierung", names = ns.RaidMarks.FUNCTIONS, chain = true }`.
- `SelfCheck`: after the `Handelschannel` line: `Add("Positionsquelle", ns.PortalLock:Source())`.

- [ ] **Step 1: Write the failing tests.**
  - `portallock_spec`: `test("a portal cast locks, another spell does not")` — `w:cast(10140)` (water) -> not locked; `w:cast(11417)` -> locked. `test("a portal cast clears every payment")` — member paid, `w:cast(11417)` -> `Summary() == {0, 1}`. `test("the ticker unlocks and refreshes after walking away")` — cast, `moveTo(50, 0)`, `advance(5)`, ad button in the bar shows `Werbung` again (Task 7 adds the label; until then assert `IsLocked() == false`). `test("a cast by another unit does not lock")` — `w:fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "x", 11417)`.
  - `payments_spec`: `test("the record is dropped when the member leaves")` via `w:leave` (event-driven); `test("purge drops unjoined payments")` via `advance(300)` ticker.
  - `raidmarks_spec`: `test("joining marks the new member")` — `w:join("Cid")` -> `w.marks.party1 == 1` etc.; `test("a trade payment removes the mark")` — trade flow from `trade_spec` -> mark gone; `test("a refused SetRaidTarget event blocks marking")` — `w:fire("ADDON_ACTION_BLOCKED", "MageMoneyMaker", "SetRaidTarget()")` -> `Available() == false`.
  - `commands_spec`: self check contains `"Positionsquelle: UnitPosition"` (default boot), `"Positionsquelle: keine"` (`position = "none"`), `"Raid-Markierung: SetRaidTarget, GetRaidTargetIndex"` and with `raidMarks = false` a line `"Raid-Markierung: "` followed by the `FEHLT` marker. Update existing assertions that compare the full list of check lines.
  - Review every existing spec that casts a portal and then chats or posts the advert; insert `w:moveTo(100, 0)` (or `w:advance(60)`) after the cast so the original intent holds, with a short English comment.

- [ ] **Step 2: Do not run tests.**

- [ ] **Step 3: Implement** the Events and Commands changes above.

- [ ] **Step 4: Do not run tests.**

---

### Task 6: Group list – payment column, raid icon, kick unpaid, click to target

**Agent:** `frontend-oop` (after Tasks 2–5)

**Files:**
- Create: `UI/TargetButtons.lua`
- Modify: `UI/GroupPanel.lua`, `UI/Window.lua` (frame `OnHide`), `UI/Bar.lua` (`Toggle`, frame `OnHide`, `Refresh`), `MageMoneyMaker.toc`
- Test: extend `tests/grouppanel_spec.lua`, `tests/bar_spec.lua`; check `tests/ui_spec.lua` "window is compact" (height <= 480) still holds with the taller group panel

**Interfaces:**
- Consumes: `Group:Members()` (`unit`), `Group:RequestKickUnpaid()`, `Group:IsUnpaidArmed()`, `Group:CanKickUnpaid()`, `Payments:Amount(name)`, `Payments:Summary()`, `Payments.Short(copper)`, `RaidMarks:IconFor(name)`.
- Produces:
  - `ns.TargetButtons.Attach(owner, index, anchor, unit, title) -> boolean` — `false` while `InCombatLockdown()`. Otherwise gets or creates the pooled button `pool[owner][index]` = `CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")` with `RegisterForClicks("AnyUp", "AnyDown")`, `SetAttribute("type", "target")`, `SetFrameStrata("DIALOG")`, `OnEnter` tooltip (`title`, line `"Klick: anvisieren."`), `OnLeave` hides the tooltip; then `SetAttribute("unit", unit)` only when it changed, `ClearAllPoints()`, `SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)`, `SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, 0)`, `Show()`; stores `button.title = title`.
  - `ns.TargetButtons.Release(owner)` — out of combat: `Hide()` + `ClearAllPoints()` for each pooled button of that owner; in combat: no-op.
  - `ns.TargetButtons.Detach(owner, index)` — same for one button.
  - `ns.TargetButtons.ReleaseAll()` — on `PLAYER_REGEN_DISABLED` (still allowed to change secure frames): hides and detaches every pooled button.
  - Own event frame registering `PLAYER_REGEN_DISABLED` -> `ReleaseAll()` and `PLAYER_REGEN_ENABLED` -> `if ns.Widgets.onChange then ns.Widgets.onChange() end` (each `RegisterEvent` in `pcall`).
  - `panel:ReleaseTargets()` on every GroupPanel = `TargetButtons.Release(panel)`.
  - `GroupPanel.PAID_ICON = "|TInterface\\RaidFrame\\ReadyCheck-Ready:0|t"`, `GroupPanel.UNPAID_ICON = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:0|t"`, `GroupPanel.MARK_TEXTURE = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"`.

Why UIParent and not the row: a secure child makes every ancestor protected in combat; the window and the bar would then refuse `Show`/`Hide`/`SetPoint` (Escape, toggles, dropdown) during combat. The pool is released before lockdown begins, so in combat no secure frame is anchored to the addon's frames.

GroupPanel layout (`width` = 254 in the window):
- Row: `row.mark` texture 12x12 at `LEFT 4`; `row.name` moves to `LEFT 20`; right side from right to left: `row.kick` (18) – `row.paid` FontString size 10, width `PAY_W = 46`, `RIGHT` – `row.dest` (`DEST_W` 72). Name width `width - 20 - 28 - DEST_W - PAY_W - 8`.
- `row.mark`: shown with `SetTexture(MARK_TEXTURE .. icon)` when `RaidMarks:IconFor(member.name)` returns an icon; store `row.markIcon = icon` (nil when hidden) for tests.
- `row.paid`: readable member with `Amount > 0` -> `PAID_ICON .. " " .. Payments.Short(amount)` in `C.green`; readable without payment -> `UNPAID_ICON` in `C.red`; unreadable -> `""`.
- Header: keep `"Gruppe (n)"` unchanged; add a right-aligned FontString (`TOPRIGHT`, size 11, `C.muted`) with `"Bezahlt " .. paid .. "/" .. members`, shown only when `Group:Count() > 0`.
- Name click: in `ShowMember`, for a member with a `unit` call `TargetButtons.Attach(panel, i, row.name, member.unit, member.display)`; for empty rows `TargetButtons.Detach(panel, i)`. If `Attach` returns false set `row.targetReason = "Im Kampf: Anvisieren per Klick erst nach dem Kampf."`, else `nil`. The row gets `EnableMouse(true)` and an `OnEnter` that shows `member.display` and `row.targetReason` when set (and nothing when nil); `OnLeave` hides the tooltip.
- Buttons: keep row 1 (`Alle kicken` | leave button). New row 2 at `BUTTONS_Y + BUTTON_H + GAP`, full width: `Button(panel, "Unbezahlte kicken", ..., "Entfernt alle, die nicht bezahlt haben. Zur Bestätigung zweimal klicken.")`; click: `if TooSoon("unpaid", ns.Group:IsUnpaidArmed()) then return end; Confirming("unpaid", ns.Group:RequestKickUnpaid())`. Refresh: armed label `"Wirklich alle Unbezahlten?"`, else `"Unbezahlte kicken"`; `StyleButton(button, not canKickUnpaid, armed)`; `button.reason = whyUnpaid`.
- `GroupPanel.HEIGHT = BUTTONS_Y + 2 * BUTTON_H + GAP`.
- `panel:SetScript("OnHide", function(self) self:ReleaseTargets() end)` (fires in game when an ancestor hides).
- `UI/Window.lua` frame `OnHide`: add `groupPanel:ReleaseTargets()`.
- `UI/Bar.lua`: in `Toggle` and `Bar.Refresh`, when `groupDrop` is not shown call `groupPanel:ReleaseTargets()`; frame `OnHide` too.
- TOC: `UI\TargetButtons.lua` after `UI\Scaling.lua`; `tests/run.lua` unchanged (specs extended only).

- [ ] **Step 1: Write the failing tests** in `tests/grouppanel_spec.lua`:

```lua
test("paid members show a check and the amount, others a cross", function()
  local w = Wow.boot({ members = { "Alice", "Bob" } })
  MageMoneyMaker.Payments:Record("Alice", 15000)
  local p = panel(w)
  eq(w:byText("Alice", p).paid:GetText(), MageMoneyMaker.GroupPanel.PAID_ICON .. " 1g50s")
  eq(w:byText("Bob", p).paid:GetText(), MageMoneyMaker.GroupPanel.UNPAID_ICON)
  ok(w:byText("Bezahlt 1/2", p))
end)
test("unpaid members show their raid icon")              -- Bob unpaid -> row.markIcon == RaidMarks:IconFor("Bob"); Alice paid -> markIcon nil
test("kick unpaid asks for a second click")              -- click "Unbezahlte kicken" -> label "Wirklich alle Unbezahlten?"; advance(0.6); click -> w.kicks == {"Bob"}
test("kick unpaid ignores a double click")               -- second click within 0.5 s -> no kick
test("kick unpaid is disabled when everybody paid")      -- .disabled == true, .reason == "Alle lesbaren Mitglieder haben bezahlt."
test("a name targets its unit")                          -- a secure button exists with GetAttribute("type") == "target", GetAttribute("unit") == "party1", shown
test("combat releases target buttons and restores them afterwards", function()
  -- panel open; w:combat(true) -> every pooled secure button hidden (harness asserts no secure change in combat);
  -- p:Refresh() in combat -> row.targetReason == "Im Kampf: Anvisieren per Klick erst nach dem Kampf."
  -- w:combat(false) -> buttons shown again with the current units
end)
test("hiding the list releases its target buttons")      -- window: hide frame -> buttons hidden; bar: toggle dropdown closed -> hidden
```
Expose the pool for tests as `ns.TargetButtons.pool` (owner -> index -> button).

`tests/bar_spec.lua`: dropdown height follows the new `GroupPanel.HEIGHT` (adjust fixed numbers if any).

- [ ] **Step 2: Do not run tests.**

- [ ] **Step 3: Implement** `UI/TargetButtons.lua`, the GroupPanel changes, the Window/Bar release hooks and the TOC line.

- [ ] **Step 4: Do not run tests.**

---

### Task 7: Advert button becomes `Freigeben` while locked

**Agent:** `frontend-oop`

**Files:**
- Modify: `UI/Widgets.lua` (`StyleAd`, `AdButton`)
- Test: extend `tests/bar_spec.lua`, `tests/ui_spec.lua`

**Interfaces:**
- Consumes: `PortalLock:IsLocked() -> locked, distance`, `PortalLock:Release()`.
- Produces: behaviour only; `Bar.Refresh` and `Window.Refresh` keep calling `Widgets.StyleAd(b, enabled)` unchanged.

Behaviour:
- `AdButton(parent, label)` stores `b.label = label`.
- `StyleAd(b, on)`: `local locked = ns.PortalLock:IsLocked()`; `b.locked = locked`. Locked: `b.text:SetText("Freigeben")`, `Flat(b, C.panel, C.red)`, text `C.red`, `b.paused = false` (release works also while paused). Not locked: `b.text:SetText(b.label)` and today's styling.
- Click: if `ns.PortalLock:IsLocked()` -> `ns.PortalLock:Release()`, `b.releasedAt = GetTime()`, `Changed()`, return. Else if `b.releasedAt and GetTime() - b.releasedAt < 1` -> return (a double click must not post right after releasing). Else today's behaviour. If the lock ended by itself while the button still showed `Freigeben`, the click does nothing but `Changed()` (refresh) — never posts on that click.
- Tooltip while locked: title `"Freigeben"`, line 1 `"Portal in der Nähe (<n> yd): Werbung und automatische Einladungen gesperrt."` (without distance: `"Portal gewirkt: Werbung und automatische Einladungen gesperrt."`), line 2 `"Klick: Sperre aufheben."`.

- [ ] **Step 1: Write the failing tests:**
  - `bar_spec`: `test("the advert button offers release while the portal is near")` — `w:cast(11417)`; `Events:Changed()` refresh happens through Payments.onChange; `w:byText("Freigeben")` in the bar exists; click it -> `PortalLock:IsLocked() == false`, label back to `"Werbung"`, `#w.sent == 0`. `test("a double click after release does not post")` — click `Freigeben`, click `Werbung` at once -> `#w.sent == 0`; `advance(1)`, click -> advert sent. `test("the lock tooltip names the distance")` — `moveTo(12, 0)`, hover -> tooltip `{ "Freigeben", "Portal in der Nähe (12 yd): Werbung und automatische Einladungen gesperrt.", "Klick: Sperre aufheben." }`. `test("the button returns after walking away")` — cast, `moveTo(50, 0)`, `advance(5)` -> `"Werbung"`.
  - `ui_spec`: window `"Werbung posten"` shows `"Freigeben"` after a cast and back after release.

- [ ] **Step 2: Do not run tests.**

- [ ] **Step 3: Implement** in `UI/Widgets.lua`.

- [ ] **Step 4: Do not run tests.**

---

### Task 8: README

**Agent:** `frontend-oop`

**Files:**
- Modify: `README.md`

- [ ] **Step 1:** Add to "These points are still open": whether `UnitPosition` or `C_Map` world positions are available in WoW: Forever; whether `SetRaidTarget` works for a party leader/raid assistant; whether a secure target button in the group list targets the player; the argument order of `UNIT_SPELLCAST_SUCCEEDED`.
- [ ] **Step 2:** "What it does": payment tracking (any positive amount counts, sums, payment before joining kept 5 minutes, cleared on leaving and on every portal cast, own chat line with the exact text), `Bezahlt p/m`, ready-check check/cross with amount, raid icons on unpaid members (leader / raid assistant, up to 8, visible to the group), click on a name targets the player (not in combat), `Unbezahlte kicken` (two clicks within 3 s, first half second ignored, unreadable members excluded), portal lock (40 yd, 60 s, other map, `Freigeben`; automatic invites go to the request list, advert button becomes `Freigeben`, warning sound and line at most every 5 s; a click on `Einladen` still invites).
- [ ] **Step 3:** Usage section for the group list and the mini bar; Commands table: `/mmm check` also reports raid marking functions and the position source.

---

### Task 9: Usability review

**Agent:** `qa-usability` (read-only; findings to `backend-oop` / `frontend-oop`)

- [ ] Check input plausibility and edge states against the spec: zero/negative/secret trade amounts, unknown trade partner, member renamed from `Unbekannt` to a real name, group shrinking while `Unbezahlte kicken` is armed, raid conversion while marked, lock while paused, lock ending while the tooltip is open, 40+ members, request list full while locked, German strings and en dashes exactly as in the plan, button widths for `Unbezahlte kicken` and `Wirklich alle Unbezahlten?`.

### Task 10: Security review

**Agent:** `security-redteam` (read-only)

- [ ] Short review: no party/raid chat output added; player names printed into own chat cannot inject escape sequences that break the line (client names contain no `|`; confirm); kicks only from click handlers; no SavedVariables written; `pcall` around every refusable client call; no information about payments sent to other players (raid icons are an accepted, visible exception per spec).

### Task 11: In-game fitness review

**Agent:** `wow-addon-specialist` (read-only). Note: its agent prompt describes another addon (CustomGather); the main session must pass this project's context (MageMoneyMaker, paths above) in the task.

- [ ] Review: `SecureActionButtonTemplate` attributes and `RegisterForClicks("AnyUp", "AnyDown")` in a 16001 client, taint from UIParent-parented secure buttons anchored to addon frames, `PLAYER_REGEN_DISABLED` timing, `SetRaidTarget` toggle semantics and rights in party vs raid, `UnitPosition` restrictions in instances, `C_Map.GetWorldPosFromMapPos` availability, `SOUNDKIT.RAID_WARNING` / 8959, ReadyCheck textures in the font string, strata `DIALOG` over the bar (`HIGH`) and window (`MEDIUM`), ticker cost.

### Task 12: Final test run

**Agent:** `test-runner` (once, at the very end)

- [ ] Run: `cd /Users/fatih/Desktop/dev/MageMoneyMaker && luajit tests/run.lua`
  Expected: last line `N passed, 0 failed`, exit code 0. Report only the result; fix nothing. Failures go to the owner of the failing file (Service/Controller/tests of Tasks 1–5 -> `backend-oop`, UI and UI specs -> `frontend-oop`); then rerun this task.

---

## Risks

- Secure buttons: anchoring a UIParent-parented secure frame to addon frames is only safe if it is released before lockdown; `PLAYER_REGEN_DISABLED` is the last moment. Verify in game (Task 11).
- `UnitPosition` is nil in instances and may be missing in this client; the lock then only ends by time or `Freigeben`.
- Existing specs casting portals break silently in intent (Review Focus 5).
- `GroupPanel.HEIGHT` grows by 28 px; window must stay <= 480 px (`ui_spec`).
- Raid icons overwrite icons the leader placed by hand on unpaid members.

## Open Questions

1. The spec writes `✓ <amount>` / `✗`; the default font (FRIZQT) has no such glyphs, so the plan uses the ready-check textures. Confirm with the user.
2. The spec places `Freigeben` in "mini bar and window"; the plan reuses the advert button slot (it is disabled while locked anyway). Confirm.
3. No version bump in `MageMoneyMaker.toc` / harness default `version = "1.9.1"`; release handling left to the user.
4. No graphify graph exists for this repo (`graphify-out/graph.json` missing); blast radius was checked by reading the hook points. Main session may run `/graphify .` and `claude mcp add graphify -- graphify-mcp graphify-out/graph.json`.
5. Agent `wow-addon-specialist` is written for another project; context must be passed in the task.
