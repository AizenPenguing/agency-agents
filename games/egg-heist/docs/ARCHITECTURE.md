# Egg Heist — Architecture Contract (v0.1 "bone structure")

This is the contract every contributor codes against. If you need to change a name here,
change it here first. Balance numbers and content ids live in `src/shared/Config.luau`.

Tooling: [Rojo](https://rojo.space) project (`default.project.json`). `rojo build -o EggHeist.rbxlx`
produces a place file; `rojo serve` live-syncs into Roblox Studio. Lint with `selene src`.
All files are `.luau`. `--!strict` where practical. No external packages (no Wally) in v0.1.

## Core loop

1. Spawn on your **plot** (base) in the safe area. Walk past the **red line** onto the **road**.
2. Road is split into 5 themed **zones** (Meadow → Frost → Volcano → City → Void). Each zone has
   3 egg **pedestals** and one sleeping **guardian**. Deeper zone = faster guardian, rarer eggs.
3. Take an egg (ProximityPrompt) → that zone's guardian wakes and chases you.
   - Guardian touches you → you are flung, egg drops where you were.
   - Dropped egg untouched for 10 s → returns to its pedestal. Anyone may pick it up meanwhile.
   - You cross the red line (Z < `Config.World.RedLineZ`) → guardian gives up, walks home, sleeps.
4. At your plot, put the egg on a free **hatch pad** → hatch timer (by rarity) → **creature**.
5. Put creatures on your **tower slots**. They auto-attack invading monsters.
6. Every 3:30 the road closes (barrier at red line) for a 60 s **invasion**: monsters walk a path
   to each plot's wall. Kill them for coins (by rarity). Monsters that reach the wall damage
   your tower creatures. A creature at 0 HP is **injured** for `Config.InjuryWaves[rarity]` waves.
7. Spend coins in the **shop**: walk speed, defense, damage, tower slots, hatch speed, cosmetics.

## Folder & file ownership

| Path | Owner | Contents |
|---|---|---|
| `src/shared/Config.luau` | Lead | Tunables (do not rename keys; adding keys is fine) |
| `src/shared/Remotes.luau` | Lead | Remote names + getter (below) |
| `src/shared/Models/*` | Graphic designer | Procedural part-built models for eggs, creatures, monsters, guardians, props |
| `src/server/World/*` | Graphic designer | `WorldBuilder` — builds the whole map at server start |
| `src/shared/Animation/*` | Animation designer | Client-side procedural animator driven by attributes |
| `src/client/Controllers/AnimationController.client.luau` | Animation designer | Boots the animator |
| `src/server/**` (except `World/`) | Dev | All gameplay services + `Main.server.luau` |
| `src/client/Controllers/*` (except animation) | Dev | Non-UI client logic (camera shake on fling, etc.) |
| `src/client/UI/*` | UI/UX | All ScreenGuis, built in code |
| `docs/RESEARCH.md` | Researcher | Market research & recommendations |
| `docs/UI_SPEC.md` | UI/UX | Interface spec |

Rojo mapping: `src/shared` → `ReplicatedStorage.Shared`, `src/server` → `ServerScriptService.Server`,
`src/client` → `StarterPlayer.StarterPlayerScripts.Client`.
File suffixes: `Foo.server.luau` = Script, `Foo.client.luau` = LocalScript, `Foo.luau` = ModuleScript.
A folder with `init.luau` becomes a ModuleScript with children.

## Map contract (built by `WorldBuilder.build()`, called once by the server `Main`)

`WorldBuilder.build(): Map` returns `workspace.Map` with this hierarchy (names are exact):

```
Workspace.Map
├─ Hub (Folder)                  -- safe-area floor, decor, ShopStall model
│   └─ ShopStall (Model)         -- has a Part "PromptPart" (dev puts a ProximityPrompt on it)
├─ RedLine (Part)                -- thin glowing red strip at Z = RedLineZ, CanCollide false
├─ RoadBarrier (Part)            -- wall across the road at the red line; starts Transparency=1, CanCollide=false
├─ Plots (Folder)
│   └─ Plot1..Plot6 (Model)      -- attribute PlotIndex:number
│       ├─ Floor (Part)          -- colorable for BaseColor cosmetic
│       ├─ SpawnLocation (SpawnLocation, Neutral=false is NOT required; dev teleports on spawn)
│       ├─ Sign (Part w/ SurfaceGui > TextLabel "OwnerLabel")
│       ├─ HatchPads (Folder) > Pad1..Pad4 (Part, top surface where the egg sits)
│       ├─ Tower (Model)
│       │   ├─ HpAnchor (Part, invisible, anchored) -- above the tower top; UI adorns the HP BillboardGui here
│       │   └─ Slots (Folder) > Slot1..Slot8 (Part, creature stands on top; Slot4+ start Transparency=1 = locked)
│       ├─ Wall (Model)          -- front wall facing the monster path; has Part "HitZone" (monsters stop here)
│       └─ MonsterPath (Folder) > Node1..NodeN (Part, invisible, anchored) -- Node1 = spawn, NodeN = at HitZone
└─ Road (Folder)
    └─ Zone1..Zone5 (Model)      -- attributes ZoneIndex:number, ZoneId:string (Config.Zones[i].id)
        ├─ Ground (Part)
        ├─ Decor (Folder)        -- theme props (trees, ice spikes, lava rocks, buildings, crystals)
        ├─ Pedestals (Folder) > Pedestal1..Pedestal3 (Part; egg sits on top; attribute PedestalId:string "Z<zone>P<n>")
        └─ GuardianSpawn (Part, invisible) -- guardian home CFrame in a side den outside the lane (Zone1/3/5 left -X, Zone2/4 right +X), LookVector faces the road centre
```

All map parts are anchored. Road runs along +Z from `RedLineZ`; plots are in the safe area (Z < 0).

## Model factory contract (`src/shared/Models`)

`local Models = require(ReplicatedStorage.Shared.Models)` (folder with `init.luau`).

```lua
Models.Egg(eggId: string, rarity: string): Model
Models.Creature(creatureId: string, rarity: string): Model
Models.Monster(monsterId: string): Model     -- invading monsters (Config.Monsters)
Models.Guardian(guardianId: string): Model   -- Config.Guardians
```

Every returned Model:
- Is **unparented**, with `PrimaryPart` set.
- Characters (creature/monster/guardian) contain a `Humanoid` and an invisible `HumanoidRootPart`
  (PrimaryPart, CanCollide true, Massless false). All visual parts are unanchored, `CanCollide=false`,
  `Massless=true`, and connected to the root (or to a parent limb) with **Motor6D**s named exactly like the
  child part. HipHeight is set so the model stands on the ground.
- Rig part names (use those that apply): `Body, Head, Jaw, Tail, Tail2, LegFL, LegFR, LegBL, LegBR,
  ArmL, ArmR, LegL, LegR, WingL, WingR, Shell` (Shell for turtle).
- Attributes: `Rig` = `"Biped" | "Quadruped" | "Dragon" | "Flyer" | "Blob" | "Serpent" | "Egg"`,
  `Kind` = `"Egg" | "Creature" | "Monster" | "Guardian"`, `ContentId` = the Config id, and `Rarity` where relevant.
- Eggs: Model with a single anchored-agnostic PrimaryPart `Shell` (CanCollide false) plus decorative welded parts
  (WeldConstraint is fine for eggs). Size ~ 3 studs tall (×1.0 Common … ×1.5 Mythic). Rarity glow via
  PointLight/ParticleEmitter on Legendary+.
- Monster/guardian scale: guardians are big (≈ 2.5–4× player height); monsters 0.8–2× player.
- Must work when anchored (displayed on a pedestal / tower slot) and when unanchored (moved by Humanoid).

## Animation contract (`src/shared/Animation`, client side)

Server only sets attributes; every client animates locally (Motor6D.Transform each frame), so no
animation replication cost. Tag animated models with CollectionService tag **`Animated`** (the
factory does this). Animator reads:

| Attribute | Values | Meaning |
|---|---|---|
| `Rig` | see above | which procedural animation set to use |
| `AnimState` | `Sleep, Idle, Walk, Run, Attack, Hurt, Dead, Wake` | set by server |
| `HatchProgress` (eggs) | 0..1 | wobble harder as it nears 1; `Hatching` at ≥ 1 |
| `Carried` (eggs) | bool | bob gently while carried |

`Attack`/`Hurt`/`Wake` are one-shots: the server sets them, then sets them back. The animator should
also play a little "Z z z" BillboardGui above a sleeping guardian and a "!" pop on `Wake`.
Animator public API: `ProceduralAnimator.start()` (idempotent; called from
`Controllers/AnimationController.client.luau`).

## Remotes (`src/shared/Remotes.luau`)

Server calls `Remotes.init()` once (creates `ReplicatedStorage.Remotes`). Both sides use
`Remotes.get(name)`. Names:

| Name | Type | Direction | Payload |
|---|---|---|---|
| `StateUpdate` | RemoteEvent | S→C | `PlayerState` snapshot (below) — sent on any change |
| `GetState` | RemoteFunction | C→S | returns `PlayerState` |
| `CycleUpdate` | RemoteEvent | S→C | `(phase: "Open"\|"Warning"\|"Invasion", endsAt: number)` — `endsAt` is `workspace:GetServerTimeNow()` time |
| `Notify` | RemoteEvent | S→C | `(kind: "info"\|"success"\|"warning"\|"danger", text: string)` |
| `EggEvent` | RemoteEvent | S→C | `(event: "Picked"\|"Dropped"\|"Returned"\|"Delivered"\|"Hatched", data: table)` |
| `ZoneEntered` | RemoteEvent | S→C | `(zoneIndex: number)` (0 = safe area) |
| `Flung` | RemoteEvent | S→C | `(guardianId: string)` — client shakes camera |
| `MonsterKilled` | RemoteEvent | S→C | `(position: Vector3, coins: number, rarity: string)` — coin popup |
| `PurchaseRequest` | RemoteEvent | C→S | `(itemId: string)` — upgrade key or cosmetic id |
| `EquipCosmetic` | RemoteEvent | C→S | `(cosmeticType: "Trail"\|"Hat"\|"BaseColor", itemId: string)` — `""` unequips |
| `ShopOpen` | RemoteEvent | S→C | no payload — player triggered the shop stall prompt |
| `PlaceCreature` | RemoteEvent | C→S | `(creatureUid: string, slotIndex: number)` |
| `RemoveCreature` | RemoteEvent | C→S | `(slotIndex: number)` |

`PlayerState`:
```lua
{
  coins: number,
  plotIndex: number?,
  upgrades: { [upgradeKey]: number },          -- level, 0 = none
  ownedCosmetics: { [cosmeticId]: true },
  equipped: { Trail: string?, Hat: string?, BaseColor: string? },
  towerSlots: number,                          -- unlocked slot count
  creatures: { [uid]: {
      uid: string, id: string, rarity: string,
      hp: number, maxHp: number, damage: number,
      slot: number?,                           -- tower slot or nil (in inventory)
      injuredWaves: number,                    -- >0 = injured, can't be placed
  } },
  hatching: { [padIndex]: { eggId: string, rarity: string, endsAt: number } }, -- server time
  carrying: { eggId: string, rarity: string }?,
  stats: { eggsStolen: number, monstersKilled: number },
}
```

## Interaction model (v0.1)

ProximityPrompts (server-created) for world actions — they work on PC, mobile and console with
zero custom UI: **Steal Egg** (pedestal / dropped egg), **Place Egg** (free hatch pad, own plot),
**Collect** (hatched pad), **Open Shop** (shop stall prompt → server fires `ShopOpen` → UI opens the shop; the HUD also has a
Shop button). Tower placement is done from the **Creatures** UI panel
(`PlaceCreature`). Player gets a melee Tool "Egg Smacker" (server handles `Tool.Activated`).

## v0.2 additions

**Naming:** "creature" stays the code/data name (Config.Creatures, `state.creatures`, `PlaceCreature`) so saved
data and remotes don't break, but **every player-facing string says "Pet" / "Pets"**.

**Road & guardians:** `Config.World.RoadWidth` is now 80. Each zone's `GuardianSpawn` sits at the **side of
the road** (alternating left/right per zone), facing the road centre, so the lane to the pedestals is open.
Guardians still chase across the full road width once awake.

**Tower HP:** each plot's tower has `Config.Tower.MaxHp`, reset to full at the start of every invasion.
Monsters at the wall damage the tower (× Defense multiplier) and still damage pets on it. At 0 HP the
tower is "Destroyed" for the rest of that invasion and the owner loses
`clamp(coins × DestroyedCoinLossPercent, Min, Max)` coins **once** (Notify + `EggEvent`-style toast).
Plot model attributes: `TowerHp`, `TowerMaxHp` (for a BillboardGui HP bar over the tower).

**Healing:** an injured pet (`injuredWaves > 0`) can be healed:
- `HealPet(uid)` C→S: costs `Config.Heal.CoinCost[rarity]`, starts a timer of `Config.Heal.Seconds[rarity]`
  (× debug multiplier). When it ends the pet is healthy (injuredWaves = 0, hp = maxHp).
- `HealPetInstant(uid)` C→S: server prompts developer product `Config.DevProducts.InstantHeal`
  (MarketplaceService:PromptProductPurchase); `ProcessReceipt` heals that pet (pending target stored per
  player server-side; if missing, heals the injured pet with the longest remaining time). If the product id
  is 0, server Notifies "Instant heal isn't set up yet" (debuggers can still simulate it via debug menu).
- Natural recovery by invasions still works.

**Debug menu (playtest only):** `DebugAction(action: string, args: table)` C→S; server re-checks
authorization (Config.Debug) for every call. `DebugState` S→C sends `{ authorized: boolean, values: {...},
actions: {...} }` on join (only authorized players receive values). Tunables are edited by mutating the
server's `Config` table at runtime, so **services must read Config values live (not cache them at init)**.

**PlayerState additions:**
```lua
towerHp: number, towerMaxHp: number, towerDestroyed: boolean,
isDebugger: boolean,
creatures[uid].healEndsAt: number?   -- server time; set while a coin heal is in progress
```
New remotes: `HealPet`, `HealPetInstant`, `DebugAction` (C→S), `DebugState` (S→C).
