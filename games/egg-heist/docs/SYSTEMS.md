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

## StateService
`snapshot(player)` builds the contract `PlayerState`; `markDirty(player)` sends `StateUpdate`
(max 5/s). `GetState` returns the snapshot (rate limited, waits for data).
**Note for UI:** `hatching` is a dense array of length `Config.HatchPads`; empty pads are `false`
(remotes truncate sparse arrays). Entries: `{padIndex, eggId, rarity, endsAt, duration, ready}`.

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
One guardian per zone at `GuardianSpawn` (anchored, `Sleep`). Target = nearest carrier of its zone's eggs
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
`endOfWave(player)`: injury counters −1 (not for creatures injured this wave), heal to max.

## MonsterService
Spawns `Models.Monster` at `MonsterPath.Node1`, walks nodes (MoveTo + MoveToFinished + timeout snap),
pulses `Attack` at the wall every `WallAttackInterval`. hp tracked on the record; `Humanoid.Health`
mirrors it but never hits 0. Death → `Dead`, coins + `monstersKilled` to plot owner, `MonsterKilled` remote,
destroy after 1.3 s. API: `spawn`, `getForPlot`, `damage`, `retreatAll`, `clearPlot`.

## InvasionService
Loop: Open (`OpenSeconds − WarningSeconds`) → Warning → Invasion. `CycleUpdate(phase, endsAt)` on change and
to joiners. Invasion start: barrier on (red neon, 0.4, collidable), eggs return, guardians sleep, road players
sent home, per-plot waves (`BaseCount + PerCreature × healthy placed`, weighted, every `SpawnInterval`).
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
