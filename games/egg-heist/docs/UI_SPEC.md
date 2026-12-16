# Egg Heist — UI Spec (v0.2)

Owner: UI/UX. Code: `src/client/UI/**`, all GUI built in code (no asset ids). Built from
`docs/RESEARCH.md` §3. The UI talks to the server only through the `ARCHITECTURE.md` remotes,
and it reads every name, price, level and colour from `Config`.

**Naming (v0.2):** code and data keep "creature" (`state.creatures`, `PlaceCreature`), but every player-facing
string says **Pet / Pets**. `Theme.petify()` also rewrites Config text (upgrade names/descriptions) and
server `Notify` text, so stray "creature" wording never reaches the screen.

## 1. Design tokens (`Theme.luau`)

| Token | Value |
|---|---|
| Fonts | Display `FredokaOne` (titles, numbers, buttons) · Body `GothamBold` (descriptions) · Banner `LuckiestGuy` (big banners only) |
| Text | `TextScaled` + `UITextSizeConstraint` (min 10, max per element) + dark `UIStroke` Contextual 2–4 |
| Panel | Navy `(40,42,64)`, transparency 0.05, `UIStroke` Border 4 `(20,20,30)`, `UICorner` 0.04, a subtle vertical gradient |
| Buttons | `UIGradient` top→bottom: green = buy/confirm, blue = navigate, red = close/danger, yellow = coins/max, grey = disabled/unaffordable, dark = neutral/tab off |
| Rarity | `Config.RarityColors`. Used for slot outlines, the reveal sunburst and banner, the carry banner stroke and the coin popup stroke |
| Stroke scaling | Every `UIStroke` goes through `Theme.stroke()`, and its thickness is multiplied by `viewport.Y/1080` (clamped 0.35–2) on resize |
| Motion | Hover/select scales to 1.06 (`Back`, 0.12 s). Press scales to 0.92 (0.06 s). Panel open goes from 0.6 to 1 (`Back` Out, 0.25 s). Close goes to 0.75 (`Quad` In, 0.15 s). Value changes get a `Theme.punch` bump. All of these use `UIScale`, never `Size` |
| Layout flags | `compact` = viewport.Y < 520, or X < 820, or touch with X < 1100. `portrait` = Y > X |

## 2. Screen inventory

| ScreenGui | DisplayOrder | Insets | Contents |
|---|---|---|---|
| `EggHeist_FX` | 1 | None | Red edge vignette |
| `EggHeist_HUD` | 2 | DeviceSafe | Coins, hatching pill, cycle timer, zone chip, menu buttons, carry banner |
| `EggHeist_Overlay` | 3 | DeviceSafe | Invasion banner, MONSTERS INCOMING slam, Wave cleared card, zone title, toasts |
| `EggHeist_Modals` | 5 | DeviceSafe | Backdrop, Shop, Pets |
| `EggHeist_Reveal` | 10 | None | Hatch reveal |
| `EggHeist_Debug` | 20 | DeviceSafe | Debug chip + panel. **Created only when `DebugState.authorized == true`** |
| `EggHeist_TowerHp_PlotN` (BillboardGui, in PlayerGui) | — | — | World HP bar on `Plot<n>.Tower.HpAnchor` |

All ScreenGuis use `ResetOnSpawn=false`, `IgnoreGuiInset=true` and `ZIndexBehavior=Sibling`. Modals stay open through death.
World: the coin popups are `BillboardGui`s on Terrain attachments.

## 3. Layouts

### 3.1 HUD (sizes in pixels, recomputed on resize)
| Element | Anchor / position | Size | Notes |
|---|---|---|---|
| Coins pill | (0,0) at x 1%, y = topbar + 6 | h = 5.8% Y (7.5% compact), w = 3.6h | Count-up tween (0.6 s), bump 1.15 and a floating “+N” on gain |
| Hatching pill | Under coins | 0.82h | “🥚 2/4 hatching · 0:12”, or “🐣 N ready to collect!”. Hidden when no pad is busy |
| Cycle timer | (0.5,0) top-centre, y 8 | h = 6.5% Y, w = 4.4h | Open: green “ROAD OPEN m:ss” (yellow at ≤30 s). Warning: yellow “ROAD CLOSING IN N”, pulsing each second. Invasion: red “INVASION m:ss” |
| Zone chip | Under the timer | 0.58 × timer h | Zone accent colour; visible only on the road |
| Tower HP bar | Under the timer (under the zone chip when it shows) | h = 0.55 × timer h, w = 4.4 × timer h | Warning + Invasion only. “🏰 Tower 420/500” over a green→red fill from `towerHp/towerMaxHp`. < 25 %: fill and stroke flash red (~2.5 Hz). `towerDestroyed` or 0 HP: grey fill, red stroke, “🏰 TOWER DESTROYED”. On damage: shake + white flash. Hidden while the server sends no `towerHp` |
| Menu stack | Left-middle (0,0.5) at y 45% | buttons ≥48 px (7.5% Y, 12% compact) | Shop (B), Pets (P; C still works), Music 🔊/🔇, Settings (placeholder). Red “!” badge: Shop when an upgrade is affordable; Pets when a healthy pet and a free slot both exist. **Portrait:** a horizontal row at the bottom-centre |
| Carry banner | (0.5,1) bottom-centre at 84% | h = 7.5% Y, w = 6h | “CARRYING: Rare Frost Dragon Egg”, stroked in the rarity colour. On the road: “Run home past the red line!”. In the safe zone: hatch hint |

The bottom-left (thumbstick) and bottom-right (jump) areas are kept empty. There is no custom attack button, because the Tool handles taps.

### 3.2 Shop (modal)
Size: (0.6,0.66) with AR 1.6 on PC; (0.92,0.8) compact with no AR lock. There is a yellow title tab on the top edge and a red X on the top-right corner.
The header holds the tabs **UPGRADES / PET HOSPITAL / COSMETICS** (selected tab is blue with a thick stroke) and a coin balance.
The body is a `ScrollingFrame` + `UIGridLayout` with 3 columns (2 on compact, 1 when narrower than 260 px). Cells have a 1:1.3 aspect.
- **Upgrade card:** emoji icon, name, description, level pips (one per `levels` entry), “Lv n/max”, “now → **next** unit”, and a buy button.
  - Buy button states: green “🪙 cost BUY” / grey with a red price / yellow “MAX ✔”.
  - Base values: WalkSpeed uses `Config.Player.BaseWalkSpeed`, TowerSlots uses `Config.TowerSlots.Start`, and the multipliers use 1.
- **Cosmetic card:** a colour swatch from `def.color` with a type icon, name, type, status line, and a main button. Below the main button is a red “Unequip” button, shown only while the item is equipped.
  - Main button states: BUY (green) / LOCKED (grey + red price) / EQUIP (blue) / EQUIPPED ✔ (green).
- Sort order: upgrades by first-level cost; cosmetics by type (Trail, Hat, BaseColor), then by cost.
- **Pet Hospital tab** (`Modal.open("Shop", { tab = "Hospital" })`): a list (not grid) of every injured or healing pet,
  healing first (soonest done), then rarity. Row: family icon, “Rarity Name” in rarity colour, status
  (“🩹 Injured: N waves” / “💚 Healing 0:23”) and the **heal controls** (§3.4). The tab reads “PET HOSPITAL (n)”.
  Empty state: “All your pets are healthy! 💚”.

### 3.3 Pets (modal, title “🐾 MY PETS”)
Size: (0.66,0.72) with AR 1.6; (0.94,0.85) compact.
- Left 44% is **TOWER (placed/unlocked)**: a 4×2 grid of square slots for `1..Config.TowerSlots.Max`.
- Right 51% is **INVENTORY (n) · total/`Config.MaxCreatures`**: a scrolling list of rows, sorted by rarity desc, then healthy first, then name.
- Bottom 23% is the detail bar.

| Slot state | Look |
|---|---|
| Occupied | Family emoji, rarity letter, HP bar (green→red), and a 3 px rarity-colour stroke |
| Empty unlocked | “+”, faint dim stroke |
| Locked (`> state.towerSlots`) | Grey with 🔒. Tapping it shows “Slot N is locked” and a yellow “Buy Tower Expansion” button, which opens the Shop on Upgrades and scrolls to TowerSlots |
| Selected | White stroke, 6 px |
| Injured | Greyed and semi-transparent, with “🩹 Injured: N waves” (or “💚 Healing m:ss”). Injured pets are always in the inventory (the server takes them off the tower) |

Selecting an injured pet swaps the detail bar's right side for the heal controls (§3.4).

### 3.4 Heal controls (`HealControls.luau`, shared by the Pets panel and the Pet Hospital)
| Part | Behaviour |
|---|---|
| Coin button | “Heal 🪙`Config.Heal.CoinCost[rarity]` (`Config.Heal.Seconds[rarity]` as m:ss)”. Green; grey with a red price when unaffordable (tap → “Need N more coins…” toast + shake, nothing sent). Sends `HealPet(uid)`, then shows “Healing…” for 1.5 s to stop double taps |
| Healing state | While `creature.healEndsAt` is set, the coin button is replaced by “💚 Healing m:ss” + a progress bar (100 % = the longer of `Config.Heal.Seconds` and the first remaining time seen, so server-side debug multipliers still read right). Under it: “Robux skips the wait” |
| Robux button | Yellow “Heal now ⚡ Robux” → `HealPetInstant(uid)`. With `state.instantHeals > 0` it turns green and reads “Use free instant heal (N)” (server heals without a purchase). When `Config.DevProducts.InstantHeal == 0` (and no free heals) a small “(not set up)” hint shows under it; the server answers with a Notify |

## 4. Interactions

| Action | Result |
|---|---|
| HUD Shop button / **B** / `ShopOpen` remote | `Modal.open("Shop")`. The button and B toggle it |
| HUD Pets button / **P** (alias **C**) | Toggles the Pets panel |
| HUD Music button | Mutes / unmutes music (§10) |
| **F2** (`Config.Debug.ToggleKey`) / “🛠 DEBUG” chip | Toggles the debug panel — authorized playtesters only (§11) |
| X / **Escape** / **gamepad B** / tap backdrop | Closes the current modal (CAS bound at High priority only while a modal is open) |
| Buy (affordable) | `PurchaseRequest(key or cosmeticId)`. The card punches once the new state arrives |
| Buy (unaffordable) | Toast “Need N more coins!”, card shake, nothing is sent |
| Equip / Unequip | `EquipCosmetic(type, id)` / `EquipCosmetic(type, "")` |
| Tap inventory pet | Selects it (tap again to deselect) |
| Then tap an empty unlocked slot | `PlaceCreature(uid, slot)` |
| “Place on Tower” | Places into the first free unlocked slot, or shows a “Tower is full” toast |
| Tap occupied slot | Selects that pet. The detail bar shows **Remove**, which sends `RemoveCreature(slot)` |
| Selected placed pet → tap another empty slot | Sends `RemoveCreature(old)` then `PlaceCreature(uid,new)`; the server validates |
| Hatch reveal: tap anywhere | Skips straight to the final frame |
| “AWESOME!” | Closes the reveal. Queued reveals play next |
| “PLACE ON TOWER” | Opens Pets with `selectUid = data.uid`. The reveal banner reads “★ NEW RARE PET! ★” |
| Heal 🪙 / Heal now ⚡ | `HealPet(uid)` / `HealPetInstant(uid)` (§3.4) |

**Gamepad:** every button is `Selectable`. Opening a modal (or the final reveal frame) sets `GuiService.SelectedObject`, but only if the last input was a gamepad. Hover visuals also run on `SelectionGained`.

## 5. Event-driven overlays

| Trigger | UI |
|---|---|
| `Notify(kind,text)` | Toast on the right side. Max 4, newest on top, duplicates merge into “x2”. Slides in (`Back` 0.25 s), stays 3 s, slides out. Colours: info blue, success green, warning yellow with dark text, danger red |
| `EggEvent Picked` | Toast: “*Guardian of data.zoneIndex* is awake — RUN!” |
| `EggEvent Dropped` | Toast: “You got knocked! Grab your egg back!” |
| `EggEvent Returned` | Toast: “Your egg went back to its pedestal.” |
| `EggEvent Delivered` | No toast, because the server already notifies. The hatching pill updates from state |
| `EggEvent Hatched` | Hatch reveal (§6) |
| `ZoneEntered(0)` while carrying | “SAFE! Now put the egg on a hatch pad.” |
| `ZoneEntered(i)` | Big centre title “ICON ZONE NAME” in the accent colour, with the subtitle “Guardian: X · Eggs up to <max rarity>”. Fades after 2 s. Zone 0 coming from the road shows “SAFE ZONE” |
| `CycleUpdate Warning` | Full-width red banner with scrolling hazard stripes, “GET HOME! ROAD CLOSES IN” and a big number that pops every second. A red edge vignette pulses while `zone > 0` |
| `CycleUpdate Invasion` | “MONSTERS INCOMING!” slam (scale 3 → 1, shake, ~2.6 s). Wave coins/kills reset |
| Invasion → next phase | Green “WAVE CLEARED!” card for 3.5 s: +coins (sum of `MonsterKilled.coins` during the wave), monster count, and injured pet names |
| `MonsterKilled(pos,coins,rarity)` | Billboard “+N 🪙” at `pos`. It rises 3 studs and fades in 0.9 s; Rare+ get a rarity-colour stroke and a bigger number |
| `Flung` | 0.5 s red edge flash. Camera shake belongs to the Controllers |

## 6. Hatch reveal timeline (≤ 3.5 s, skippable)
| t (s) | Step |
|---|---|
| 0–0.25 | Screen dims to 0.45. The egg (rarity gradient + stroke) pops in |
| 0.25–1.45 | Three wobbles: ±8°, ±14°, ±22° |
| 1.5 | White flash and crack sfx. The 16-spoke sunburst and glow appear in the rarity colour and rotate at 90°/s (one Heartbeat while visible). The pet scales 0 → 1 (`Back`). Epic+ adds confetti burst (24 pooled frames); Legendary+ adds the fanfare hook |
| 1.8 | Rarity banner slides up from 0.9 to 0.7. It shows “★ RARITY ★” and the NAME; Mythic gets an animated rainbow gradient |
| 2.2 | Stats line: ❤ hp ⚔ dmg 🎯 range. Values come from the real pet in state via `uid`, or else Config base × `RarityStatMultiplier` |
| 2.6 | Buttons. If `Shared.Models` loads, the pet is a 3D `ViewportFrame` with an orbiting camera; otherwise it falls back to the family emoji |

## 7. States

| State | Handling |
|---|---|
| Loading | Store defaults are coins 0, `towerSlots = Config.TowerSlots.Start` and empty tables. The first snapshot sets the coins without a count-up. `GetState` is pcall'd, and a later `StateUpdate` always wins |
| Error | If `GetState` fails, a “Still loading your save…” toast shows. Missing remotes only `warn` (`Net` wraps `Remotes.get` in pcall); the rest of the UI keeps working |
| Empty | Pets: “Steal an egg and hatch it to get your first pet! 🥚”. If every pet is placed: “All your pets are on the tower. Nice!”. Detail bar: “Pick a pet”. Pet Hospital: “All your pets are healthy! 💚”. The hatching pill hides when no pad is busy |
| Disabled | Unaffordable buy buttons are grey with a red price but still tappable, so the player gets the explanation toast. Injured pets can't be placed: the Place button is replaced by the heal controls, and tapping a slot warns |

## 8. Accessibility & platform notes
- Every tap target is ≥ 44 px; menu buttons are ≥ 48 px with ≥ 8 px gaps. Modals take ≥ 90% of the screen width on compact screens and close by tapping outside.
- Every label has a dark stroke for contrast on bright scenes, and warning toasts use dark text on yellow. Colour is never the only signal: rarity is also written as text or a letter, and unaffordable items say LOCKED.
- Keyboard hints (B/P) show only when `KeyboardEnabled` is true and the layout is not compact.
- Performance: one 0.2 s ticker drives every countdown, and labels are only rewritten when the visible text changes. The only Heartbeat runs while the reveal is open. Inventory rows are reused and keyed by uid.

## 9. Placeholders / polish backlog
- **Icons:** emoji in `Theme.Icons`. Swap them for ImageLabels later (`Theme.icon()` is the single lookup).
- **Sounds:** `Theme.Sounds` ids are empty, so `Theme.sfx(name)` is a no-op. **TODO:** fill in the ids. The hooks are already called for click, pop, purchase, error, tick, slam, crack, fanfare, toast and coin.
- Settings button: placeholder toast.
- Not built yet: a per-card rotating 3D cosmetic preview, coin particles that fly to the pill, and an inventory sort dropdown (sorting is fixed to rarity).
- Hatching pill: tapping it to move the camera to the pads is P1.
- Music button stays visible even with an empty playlist (so the mute preference exists before music is added).

## 10. Tower HP in the world + music

**World bars (`TowerBars.luau`).** One `BillboardGui` per `Plot<n>.Tower.HpAnchor` (re-scanned every 3 s and on
phase change), enabled during Warning/Invasion only. Own plot = `state.plotIndex` (fallback: plot attribute
`OwnerUserId == LocalPlayer.UserId`): 240×50 px, `AlwaysOnTop`, white stroke, “🏰 YOUR TOWER 420/500”, red pulse
< 25 %, “YOUR TOWER: DESTROYED”. Other plots: 170×34 px, depth-tested, `MaxDistance` 160, read plot attributes
`TowerHp` / `TowerMaxHp` / `TowerDestroyed`; hidden when the attributes are missing or `OwnerUserId == 0`.
Damage → white flash + 0.2 s StudsOffset jitter.

**Music (`Music.luau`).** Plays `Config.Music.Playlist` shuffled (no immediate repeats across reshuffles), looping
forever, crossfading 1.5 s between two `Sound`s in SoundService at `Config.Music.Volume`. During Invasion it
crossfades to `Config.Music.InvasionTrack` (looped) when set, and back to the playlist afterwards. Tracks that fail
to load within 8 s are skipped (gives up after a full failed round). Empty config → creates nothing. Mute = HUD
Music button (🔊 blue / 🔇 grey), stored as the LocalPlayer attribute `MusicMuted` (session-long, survives respawn).

## 11. Debug menu (playtest only, `DebugMenu.luau`)

Rendered **generically** from `DebugState` = `{ authorized, godMode, values = { {path,label,group,value,min,max,step} },
actions = { {id,label,group,args?,confirm?} } }`; the dev can add entries without UI changes. If `authorized`
is not `true`, nothing is created (a later `false` tears everything down and unbinds F2).

| Part | Spec |
|---|---|
| Look | Deliberately *not* game-styled: near-black panel, 1 px neon-green stroke, `Enum.Font.Code` 14 px (16 compact), flat buttons |
| Chip | “🛠 DEBUG”, top-right under the topbar, 96×26 px (110×40 compact) |
| Panel | PC: right side, 30 % width (340–620 px), full height under the topbar; drag the header to move, drag the bottom-left ◣ grip to resize. Compact: full-width bottom sheet (70 % height), no drag |
| Readout | phase + time left + zone (+ “[GOD]”), coins, tower HP, FPS (RenderStepped counter only while open), ping (`GetNetworkPing`) |
| Filter | Text box filters rows by label / path / id / group; matching groups auto-expand |
| Groups | Collapsible “▾ Group (n)” headers in server order; values first, then actions |
| Value row | Label (orange + “•” when changed from the **first value received**; hover shows path + range), − / + by `step`, TextBox for exact entry (non-numbers flash red and revert, values are clamped to min/max and rounded to step precision / integers), ↺ reset to the first value. Booleans render as an ON/OFF toggle. Sends `DebugAction("SetValue", { path, value })` |
| Action row | “▶ Label” button + inline inputs from `args` (ArgSpec `{name,type,default,min,max,integer,options,optional}`): `enum`/`options` → cycling button (right-click = back); number → TextBox (clamped, integer-rounded); string → TextBox. Without options the kind is guessed from the name (rarity → `Config.Rarities`, monster → `Config.Monsters`, zone → 0..#Zones, pet/creature → `Config.Creatures`). `amount` on a coin action gets +100 / +1000 / +10000 buttons. Sends `DebugAction(id, { [argName] = value })`; results arrive as Notify toasts |
| Danger | `confirm = true` (and ResetMyData / ResetValues): first click turns the button red “Are you sure? (click again)” for 3 s |
