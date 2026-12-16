# Egg Heist — Gameplay Systems (server + non-UI client)

All gameplay is server-authoritative. `src/server/Main.server.luau` runs `Remotes.init()`,
`WorldBuilder.build()`, then requires every module in `src/server/Services/`, calls `init(Services)`
on all of them and then `start()` (DataService starts last so all `PlayerLoaded` listeners exist).
Services reach each other through the shared `Services` table (`Services.Egg`, `Services.Plot`, ...)
and a few `Signal`s. Runtime objects live in `workspace.Runtime/{Eggs,Guardians,Monsters,Tower,Hatching,Effects}`.

Utilities (`src/server/Util`): `Signal`, `RateLimiter` (per-player token bucket), `Weighted`,
`MapUtil` (nil-safe map lookups, placement, prompts), `Stats` (upgrade values, creature stats),
`ModelFactory` (wraps `Shared.Models`, falls back to placeholders if a factory is missing/throws),
`Notify` (Notify remote with 1 s dedupe).

## DataService
Loads/saves PlayerData (`DataStoreService`, key `player_<UserId>`). `pcall` + backoff retries,
`UpdateAsync` saves (≥7 s apart per key), autosave every `Config.AutosaveSeconds`, final save on
`PlayerRemoving` and `BindToClose`. `DATA_VERSION` + `migrate()` (step table + reconcile against Config).
In Studio without API access it switches to in-memory data (warns once). A failed live load never
overwrites the stored save (session flagged no-save, player notified).
API: `get(player)`, `isLoaded`, `waitFor`, `getLoadedPlayers`, `defaultData`, `migrate`. Signal: `PlayerLoaded(player, data)`.
Stored `hatching` uses string keys `"1".."4"` and `{eggId, rarity, endsAtUnix, duration}` (os.time based).
v0.2 fields (additive, reconciled in `migrate`, no version bump): `creatures[uid].healEndsAt` (GetServerTimeNow
epoch seconds, kept only while injured), `processedReceipts` (last 50 developer-product PurchaseIds),
`instantHeals` (prepaid instant heals). New API: `saveNow(player) -> boolean` (waits out the write gap; true only
when stored), `hasReceipt`, `addReceipt`, `resetData` (debug; keeps `processedReceipts`).

## StateService
`snapshot(player)` builds the contract `PlayerState`; `markDirty(player)` sends `StateUpdate`
(max 5/s). `GetState` returns the snapshot (rate limited, waits for data).
**Note for UI:** `hatching` is a dense array of length `Config.HatchPads`; empty pads are `false`
(remotes truncate sparse arrays). Entries: `{padIndex, eggId, rarity, endsAt, duration, ready}`.
v0.2 fields: `towerHp`, `towerMaxHp`, `towerDestroyed`, `isDebugger`, `instantHeals`, `creatures[uid].healEndsAt`.

## PlotService
Assigns Plot1..6 on data load, sets `Sign…OwnerLabel`, plot attribute `OwnerUserId`, floor colour,
spawn CFrame, `isInsidePlot`. Signals `PlotAssigned(player, i)`, `PlotReleased(player, i)` (fired before ownership clears).

## PlayerService
Join/leave orchestration. On load: assign plot, hook characters. Every spawn: teleport home,
`refreshSpeed` (WalkSpeed upgrade × `CarrySpeedMultiplier` while carrying), cosmetics, Egg Smacker tool,
drop egg on death. On leave: drop egg, release plot. API: `teleportHome`, `refreshSpeed`.

## ZoneService
Every 0.25 s: zone index from HRP (0 = Z < RedLineZ; else the Zone's Ground bounds, fallback Config math),
fires `ZoneEntered`. During Invasion sends anyone on the road home. API: `zoneAt(pos)`, `getZone(player)`.

## EggService
3 eggs per zone (`Models.Egg`, id from `ZoneEggs`, rarity from `eggPool`), prompt "Steal Egg" (hold 0.4).
States Pedestal → Carried (classic `Weld` above head, `Carried=true`) → Dropped (anchored on the ground,
stealable by anyone, returns after `DroppedEggReturnSeconds`) → Delivered (pedestal refills after
`EggRespawnSeconds`). Watchdog drops the egg if the carrier's root/weld disappears or falls out of the world.
Eggs dropped in the safe area or into the void return immediately.
API: `tryPickup`, `drop(player, pos?, reason)`, `takeForDelivery`, `returnAll`, `isCarrying`, `getCarrying`,
`getCarriersForZone`. Signal `CarrierChanged(zoneIndex)`. Remote: `EggEvent` Picked/Dropped/Returned.

## GuardianService
One guardian per zone at `GuardianSpawn` (anchored, `Sleep`, facing the spawn part's flattened LookVector —
the spawn sits at the side of the road). Chase targets are clamped to the zone `Ground` width (widened to include
the home spot, so nothing assumes the road centreline) and to `RedLineZ + radius`; a guardian found behind the red
line is snapped home. Chase speed (`Zones[i].guardianSpeed`), `GuardianReturnSpeed` and fling values are read
from Config every tick. Debug god-mode players are ignored. Target = nearest carrier of its zone's eggs
on the road. Wake (one-shot) → Chase (`Run`, `guardianSpeed`, MoveTo every 0.15 s, target clamped to the road)
→ contact (distance check every Heartbeat, radius from model size, per-player `TouchCooldown`): Attack pose,
egg drops, server sets velocity, `Flung(guardianId, velocity, ragdollSeconds)` to the client → no carrier
on the road: Return (`Walk`, `GuardianReturnSpeed`) → snap to home CFrame and Sleep. Network owner = server.
API: `sendAllHome()`.

## HatchService
Per owned plot, pads Pad1..4. Free pad: owner-only prompt "Place Egg" (attrs `OwnerUserId`, `RequiresCarry`).
Placing: duration = `HatchSeconds[rarity] × HatchSpeed`, egg model with `HatchProgress` (0.3 s ticks; stays
<1 until done, then 1 → creature appears 1 s later with prompt "Collect"). Collect → creature in data
(GUID uid, stats × rarity), `EggEvent "Hatched" {creatureId, rarity, uid, padIndex}`. Survives rejoin.
Remote: `EggEvent "Delivered" {eggId, rarity, padIndex, endsAt}`.

## TowerService
`PlaceCreature(uid, slot)` / `RemoveCreature(slot)` (validated, rate limited). Models anchored on
`Tower.Slots.Slot<i>`, facing the monster path, `Idle`. Slot visuals: unlocked → Transparency 0.
`damageRandom(player, dmg)` (× Defense), 0 HP → injured (`InjuryWaves`), removed from slot.
`endOfWave(player)`: injury counters −1 (not for creatures injured this wave), heal to max, clears `healEndsAt`
on natural recovery.
**Tower HP:** per plot, `Config.Tower.MaxHp`, refilled at invasion start (`repairAll(true)` also re-arms the coin
loss) and end. `monsterHit(player, dmg)` (from MonsterService; skips god mode, × debug MonsterDamageMultiplier)
→ `damageTower` (× Defense) + `damageRandom`. At 0 HP: `destroyed = true` for the rest of the invasion (monsters
keep hitting pets) and, once per invasion, the owner loses
`clamp(floor(coins × DestroyedCoinLossPercent), Min, Max)` (never below 0) + Notify danger. Plot attributes
`TowerHp`, `TowerMaxHp`, `TowerDestroyed` flushed ≤5/s. `Plot.Tower.Damage` parts are shown by `DamageStage`
(1 at ≤50 % HP, 2 at ≤25 % HP or destroyed; `SmokeSource.DamageSmoke` enabled at stage 2) and hidden on repair. API: `getTowerState`, `damageTower(player, amt, raw?)`,
`repairTower(plotIndex, newInvasion?)`, `repairAll`, `onMaxHpChanged`, `injure(player, uid)`, `clearPlaced`.

## MonsterService
Spawns `Models.Monster` at `MonsterPath.Node1`, walks nodes (MoveTo + MoveToFinished + timeout snap),
pulses `Attack` at the wall every `WallAttackInterval`. hp tracked on the record; `Humanoid.Health`
mirrors it but never hits 0. Death → `Dead`, coins + `monstersKilled` to plot owner, `MonsterKilled` remote,
destroy after 1.3 s. Debug HP/speed multipliers are applied at spawn. API: `spawn`, `getForPlot`,
`countForPlot`, `damage`, `retreatAll`, `clearPlot`, `killAllOnPlot` (debug, no rewards).

## InvasionService
Loop: Open (`OpenSeconds − WarningSeconds`) → Warning → Invasion. `CycleUpdate(phase, endsAt)` on change and
to joiners. Invasion start: barrier on (red neon, 0.4, collidable), eggs return, guardians sleep, road players
sent home, per-plot waves (`BaseCount + PerCreature × healthy placed`, weighted, every `SpawnInterval`;
spawning pauses while `Waves.MaxAlivePerPlot` monsters are alive on that plot). Durations are read from
`Config.Cycle` at the start of each phase; `forcePhase("Open"|"Warning"|"Invasion")` (debug) interrupts the
current wait (an interrupted invasion still runs its normal end).
End: barrier off, monsters retreat, `Tower.endOfWave` for online players. API: `getPhase`, `getPhaseEndsAt`. Signal `PhaseChanged`.

## CombatService
Tower creatures fire every `1/fireRate` s at the nearest monster in range on their plot
(damage × Damage upgrade). Bolt = neon ball tween (damage on hit), Breath = neon cylinder + 50 % splash,
Bite = instant. `Attack` pulse + turn to face. Egg Smacker tool (part-built) given on spawn; server
`Tool.Activated`, `AttackCooldown`, forward cone within `AttackRange`, own-plot monsters only.

## ShopService / CosmeticService
`PurchaseRequest(itemId)`: upgrades buy next level (WalkSpeed/TowerSlots applied immediately), cosmetics
buy once + auto-equip. `EquipCosmetic(type, id|"")` validates ownership. Stall prompt "Open Shop" →
`ShopOpen`. Cosmetics: Trail (2 attachments on HRP; rainbow ColorSequence), Hat (part-built, welded to Head),
BaseColor (plot Floor).

## HealService
`HealPet(uid)`: owned, `injuredWaves > 0`, not already healing, coins ≥ `Config.Heal.CoinCost[rarity]` →
coins deducted, `healEndsAt = GetServerTimeNow() + Heal.Seconds[rarity] × HealTimeMultiplier` (persisted).
A 0.5 s tick heals due pets (`injuredWaves = 0`, `hp = maxHp`, `healEndsAt = nil`, Notify "<Pet> is healed!") —
including right after load if the timer ran out offline. API: `healNow(player, uid, silent?)`, `startHeal`,
`mostInjured`, `isInjured`, `petName`.

## MonetizationService (the only `ProcessReceipt` assignment)
`HealPetInstant(uid)`: owned + injured. A prepaid `instantHeals` credit is spent immediately; else if
`Config.DevProducts.InstantHeal == 0` → Notify "Instant heal isn't set up yet…"; else the uid is stored as the
player's pending target and `PromptProductPurchase` is shown.
`ProcessReceipt`: player not in server / data not loaded → `NotProcessedYet`. Unknown product → `NotProcessedYet`.
If `PurchaseId` is not in `processedReceipts`: grant (pending pet → fallback the pet with the most remaining
injury → if none injured, `instantHeals += 1`), record the id. Then `Data.saveNow`; only a successful save
returns `PurchaseGranted` (otherwise `NotProcessedYet`; the stored id prevents a double grant on retry).
Concurrent calls for the same PurchaseId are rejected while one is in flight.
`grantInstantHeal(player, uid?)` is shared with the debug action `SimulateInstantHeal`.

### How to set up the Instant Heal developer product
1. Publish the place, then open Creator Dashboard → your experience → Monetization → Developer Products.
2. Create a product (e.g. "Instant Pet Heal", 15–25 Robux) and copy its **Product ID**.
3. Paste it into `src/shared/Config.luau` → `Config.DevProducts.InstantHeal = <id>` and sync/publish.
4. Make sure Game Settings → Security → "Enable Studio Access to API Services" is on if you test purchases in
   Studio (Studio purchases are free test purchases; DataStores must work for receipts to be granted).
5. Test: injure a pet (debug menu "Injure a random pet"), press the instant-heal button, buy → pet heals.
   Without an id, use the debug action "Simulate instant heal" — it runs the same grant path.

## DebugService (playtest menu backend)
Authorized = (`Config.Debug.AllowInStudio` and Studio) or (`AllowGameOwner` and user-owner / group rank 255,
cached on join via pcall) or UserId in `AllowedUserIds`. Re-checked on every `DebugAction`; unauthorized calls
are ignored and logged once per player. Rate limit 10/s. After data loads, authorized players get `DebugState`
and `PlayerState.isDebugger = true`.

`DebugState` → `{ authorized = true, godMode, values = { {path, label, group, value, min, max, step} },
actions = { {id, label, group, args?, confirm?} } }`; `ArgSpec = {name, type = "number"|"enum"|"string",
default?, min?, max?, integer?, options?, optional?}`. Re-sent to every debugger after any `SetValue` /
`ResetValues`, and to the caller after `ToggleGodMode`.

`DebugAction("SetValue", {path, value})`: whitelisted paths only, clamped and snapped to `step`, written into the
live `Config` (or the debug multipliers, paths `Multipliers.<Name>`). Walk speed is re-applied immediately,
`Tower.MaxHp` refills towers outside invasions; everything else is read live (cycle durations from the next phase).

Tunables: `Cycle.OpenSeconds/InvasionSeconds/WarningSeconds`, `Waves.BaseCount/PerCreature/SpawnInterval/
WallAttackInterval/MaxAlivePerPlot`, `Tower.MaxHp/DestroyedCoinLossPercent`, `Zones.<i>.guardianSpeed`,
`GuardianFling.HorizontalForce/VerticalForce/RagdollSeconds`, `GuardianReturnSpeed`, `CarrySpeedMultiplier`,
`DroppedEggReturnSeconds`, `EggRespawnSeconds`, `Player.BaseWalkSpeed/BaseAttackDamage`,
`Multipliers.HatchTimeMultiplier/HealTimeMultiplier/MonsterHpMultiplier/MonsterSpeedMultiplier/MonsterDamageMultiplier`.

| Action id | Args | Effect |
|---|---|---|
| `AddCoins` | `amount` int ±10M | add coins (floored at 0) |
| `SetCoins` | `amount` int 0..1e9 | set coins |
| `SkipToWarning` | – | jump to the Warning phase |
| `StartInvasionNow` | – | start an invasion now |
| `EndInvasionNow` | – | end the running invasion (normal end logic) |
| `InstantHatchAll` | – | every egg on your pads finishes |
| `GiveEgg` | `rarity` enum | random egg of that rarity in your hands (no pedestal, guardians ignore it) |
| `GivePet` | `rarity` enum | random pet of that rarity |
| `HealAllPets` | – | heal every injured pet |
| `InjureRandomPet` | – | injure a random healthy pet |
| `SimulateInstantHeal` | `uid` string? | same grant path as a paid receipt, no Robux |
| `DamageTower` | `amount` int 1..100000 | raw tower damage (can trigger the coin loss) |
| `RepairTower` | – | tower to full |
| `SpawnMonster` | `monsterId` enum | spawn at your plot (works outside invasions; cap 30) |
| `KillAllMonsters` | – | kill monsters on your plot (no rewards) |
| `ToggleGodMode` | – | guardians ignore you; monsters don't hurt your tower/pets |
| `TeleportToZone` | `index` int 0..5 | 0 = home, else zone ground |
| `ResetGuardians` | – | all guardians home + asleep |
| `ResetMyData` | – (confirm) | wipe your data to defaults (receipts kept) |
| `ResetValues` | – (confirm) | restore every tunable to its boot value, multipliers to 1 |

## Client controllers (`src/client/Controllers`)
- `CameraShake.client.luau` — CameraOffset shake + FOV punch on `Flung`.
- `FlingController.client.luau` — local Ragdoll state + impulse on `Flung`, GettingUp after `ragdollSeconds`.
- `PromptController.client.luau` — hides owner-only prompts for non-owners and "Place Egg" unless carrying.

## How to test in Studio
1. `rojo serve`, connect the plugin, press Play. Output should print `[EggHeist] server ready`
   (and a one-time DataService warning if Studio API access is off — that's expected).
2. For fast iteration temporarily set `Config.Cycle.OpenSeconds = 40`, `WarningSeconds = 5`,
   `InvasionSeconds = 25`, `Config.HatchSeconds.Common = 5`, `Config.Player.StartingCoins = 5000`.
3. Spawn → you appear on your plot; the sign shows your name.
4. Walk past the red line; check `ZoneEntered` (UI banner) as you move through zones.
5. Steal an egg (hold E): speed drops, egg sits above your head, the zone guardian wakes and chases.
6. Let it catch you → camera shakes, you ragdoll, egg lies on the ground. Wait 10 s → it returns to the pedestal.
7. Steal again and run back over the red line → guardian walks home and sleeps facing the pedestals.
8. Use a pad on your plot ("Place Egg") → egg wobbles, then turns into a creature → "Collect".
9. Fire `PlaceCreature` (Creatures UI, or command bar:
   `game.ReplicatedStorage.Remotes.PlaceCreature:FireServer(uid, 1)` from a LocalScript) → creature on Slot1.
10. Wait for Invasion: barrier turns red, road players are sent home, monsters walk the path, creatures
    shoot, Egg Smacker hits; coins rise; creatures at 0 HP become injured.
11. Shop: buy Swift Boots (speed changes), Tower Expansion (slot 4 appears), a trail/hat/base colour.
12. Leave and rejoin (Studio "Play" twice with API access on, or a Team Test) → coins, creatures, placed
    creatures and hatching eggs are restored.
13. Two-player Local Server test: other players can't use your pads ("Not your base!"), and can steal your dropped egg.
