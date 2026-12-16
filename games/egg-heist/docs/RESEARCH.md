# Egg Heist — Market Research & Recommendations

Owner: Researcher · Date: 2026-12-16 · Status: v1 (feeds v0.1/v0.2 planning and `docs/UI_SPEC.md`)

## How to read this doc

- **Method:** web search (Dec 2026). Direct page fetches were blocked in this session (the tracker sites
  rolearn.dev and bloxodes.com did not resolve), so numbers come from search-result summaries of the
  cited pages. Treat exact player counts as approximate; trackers disagree with each other.
- **Evidence tags:** `[S]` = sourced (URL in the row or the Sources list at the bottom).
  `[M]` = from memory / general Roblox domain knowledge (not verified this session). `[R]` = our
  recommendation (an opinion, not a fact).
- **Biggest finding up front:** a game called **Steal An Egg** (steal eggs from guarded biomes, hatch
  pets in your base) was the **#1 Roblox game in Oct–Nov 2026**. It is our closest competitor and proves
  the theme works. It is also falling fast (≈1.33M → ≈791K avg CCU, Oct → Nov) and was briefly
  removed in Aug 2026 for a "watch reels on a treadmill" mechanic. Our hooks that it lacks, the **guardian
  chase** and the **invasion tower defense**, should lead our pitch, thumbnail and first minute. `[S]`

---

## 1. Snapshot of top games (late 2026)

| Game | Genre | Scale (approx.) | Why it is sticky | Ev. |
|---|---|---|---|---|
| **Steal An Egg** | Steal-a-X / pet income sim | #1 in Nov 2026, ≈791K avg CCU (≈1.33M in Oct); ≈981K on Nov 4 by another tracker | Steal eggs from guarded nests in speed-gated biomes, hatch in your base pen, pets earn $/s passively, fuse pets, rebirth. Easy to grasp; numbers go up constantly | [S] 1,2,3,4 |
| **Steal a Brainrot** | Steal-a-X / base tycoon | One of the most-played Roblox games ever; >15M CCU at its 2025 peak; spawned "hundreds" of clones | Buy → earn → steal/defend → rebirth. PvP theft creates stories and clips; short rounds; meme characters; base **lock timer** (≈60 s, longer per rebirth) | [S] 5,6,7,8,9 |
| **Grow a Garden** | Idle farming + pets/eggs | Record ≈21–22M CCU (mid-2025); peaks don't last | Plants grow **while offline**; shop **restocks every 5 min** (seeds/gear) and **30 min** (pet eggs); weather events give mutations; admin-event spikes | [S] 10,11,12,13 |
| **Brookhaven RP** | Social roleplay | #2 in Nov 2026 (≈356K avg CCU); most-visited game (~89B visits) | Hangout, houses, cars; no fail state | [S] 1,3 |
| **Blox Fruits** | Anime action RPG | #3 in Nov 2026 (≈276K avg CCU) | Long grind, rare fruit drops, PvP | [S] 1 |
| **Adopt Me!** | Pet collecting / trading | Top tier all of 2026 (≈330K CCU, June) | Eggs with fixed rarity odds; hatching via care tasks; **event-themed eggs** that retire → trade value | [S] 14,15,16 |
| **Pet Simulator 99** | Pet hatch / clicker | Long-running top earner | 2000+ pets plus Gold/Rainbow/Shiny variants; Huge pets at tiny odds; Robux eggs. Often called aggressively monetised | [S] 17,18 |
| **Tower defense** (Toilet TD, Tower Defense Simulator, All Star TD, Anime Defenders) | Wave defense + unit gacha | TDS ≈3M MAU (May 2026); ASTD ≈23K CCU; genre called a "renaissance" | Short waves, visible unit upgrades, summon banners, daily skins | [S] 19,20,21 |
| **New in Nov–Dec 2026** (DONT SPLASH, Cat Battles, Hide & Block, Roburbia) | Mixed | 40 of the top 100 in Nov were made in Oct/Nov 2026 | The chart churns fast: new games win on novelty and thumbnails | [S] 2,22,23 |

**Takeaways** `[R]`
1. "Steal a ___" + eggs/pets is the strongest proven genre of 2025–26. Our theme is on-trend and not original,
   so **differentiation and polish decide** whether players stay.
2. Chart leaders fall fast (Steal An Egg −40% in a month). Long-lived games (Adopt Me, Brookhaven,
   Blox Fruits) stay up through **regular content drops and events**, so plan an update cadence.
3. Weekend CCU is roughly 1.5× weekdays (13.8M vs 9.4M platform average in Nov 2026). Ship updates and events
   on **Fridays/Saturdays**. `[S] 2`

---

## 2. Core-loop & retention patterns worth borrowing

Priority: **P0** = v0.1/v0.2 · **P1** = next · **P2** = later.

| # | Pattern | Who does it | Recommendation for Egg Heist | Pri |
|---|---|---|---|---|
| 1 | **One-glance loop** (grab → run → bank) | Steal a Brainrot, Steal An Egg [S] | First egg in under 30 s. Meadow pedestal visible from spawn; arrow + "Steal an egg!" objective chip; Meadow guardian slow (12 < 16) | P0 |
| 2 | **Risky carry home** | Steal-a-X genre [S] | Already in the design (guardian chase, fling, egg drop). Add juice: "!" wake pop, chase music, red vignette while chased, big **"SAFE!"** toast at the red line | P0 |
| 3 | **Passive income from collection** | Steal An Egg $/s per pet [S]; GaG offline growth [S] | Small **$/s per tower creature** (e.g. 1/3/8/20/50/120 by rarity), shown floating over the tower and as "+X/s" next to coins. Gives idle value between invasions | P0 |
| 4 | **Timers that pull you back** | GaG 5/30-min restocks [S]; hatch timers [S] | Hatch timers (have). Global **invasion countdown** always on the HUD. P1: Egg Shop with a 5-min restock and "NEW STOCK!" toast | P0 / P1 |
| 5 | **Offline progress** | GaG crops grow offline [S] | Eggs keep hatching offline (store `endsAt` in server time, already in state). P1: "While you were away: +N coins" popup capped at 2 h | P0 (hatch) / P1 (coins) |
| 6 | **Rarity reveal theatre** | Adopt Me, PS99, TD summons [S/M] | Full-screen hatch reveal: egg wobbles → cracks → flash in rarity colour → creature spins → rarity banner. Server announcement for Legendary+ ("X hatched a MYTHIC Nyxdrake!") | P0 |
| 7 | **Social stealing** | Steal a Brainrot core [S] | v0.1 has PvE only (eggs from guardians). P1: pick up eggs other players **dropped** (already allowed). P2: a "raid" pad that can steal one *unhatched* egg from another base while the road is open, with a base lock like SaB. Never steal hatched creatures (too punishing for kids) | P1 / P2 |
| 8 | **Rebirth / prestige** | SaB (more slots, longer lock, income multi), Steal An Egg [S] | P1 "Nest Rebirth": at all 5 upgrade maxes + 1 Mythic → reset coins/upgrades, keep creatures, +25% coins, +1 hatch pad, rebirth badge on nameplate | P1 |
| 9 | **Daily rewards / streak** | Lowest-effort retention feature [M; also in our Roblox designer persona] | 7-day calendar (coins → egg → trail …), claim popup on join, no streak *loss* punishment (missing a day pauses it) | P1 |
| 10 | **Index / collection book** | PS99, Adopt Me [M] | "Creature Index": 7 creatures × 6 rarities = 42 cells; silhouettes until owned; completion rewards per creature row (+5% damage) | P1 |
| 11 | **Limited-time events** | Adopt Me event eggs; GaG weather + admin events [S] | P1 "Blood Moon invasion" (2× monsters, 2× coins) at random about every 5th cycle. P2 seasonal egg (Winter Frost-Dragon) in the Frost zone | P1 / P2 |
| 12 | **Mutations / variants** | GaG mutations, PS99 Gold/Rainbow/Shiny [S] | P1: 1-in-20 hatch is **Shiny** (sparkle particles, +50% stats). Cheap to make (colour + ParticleEmitter), high hype | P1 |
| 13 | **Group rewards** | Common on Roblox [M] | P2: join the group → "Group Hatchling" Hat + 10% coins (`Player:IsInGroup`) | P2 |
| 14 | **Fusing / merging** | Steal An Egg fuses 3 pets [S] | P2: 3 identical creatures of one rarity → 1 of the next rarity. Uses up duplicates | P2 |
| 15 | **Codes** | Every top game; Steal An Egg players asked for one early [S] | P1: a "Codes" button in the settings menu. Codes announced in the group/Discord | P1 |

**Anti-pattern from the competitor:** Steal An Egg's "watch reels on a treadmill to gain speed" got it
**removed** and prompted a Roblox policy that keeps games rewarding feed-watching out of the
**Kids/Select** catalogues (ages 5–15). Never tie rewards to watching content. `[S] 24,25,26`

---

## 3. UI/UX templates (for the UI/UX designer)

Conventions below are typical of top simulator / steal-a-X / TD games `[M]` and are backed by Roblox Creator Hub
guidance where cited `[S] 27,28,29`. All sizes are written for `ScreenGui` with `IgnoreGuiInset = true`,
`ScreenInsets = DeviceSafeInsets`, `ResetOnSpawn = false`.

### 3.1 Global style tokens

| Token | Value | Notes |
|---|---|---|
| Display font | `Enum.Font.FredokaOne` (titles, numbers, buttons) | Bubbly and legible. `LuckiestGuy` is an alternative for big banners only. Use at most 2 fonts [S 28] |
| Body font | `Enum.Font.GothamBold` (descriptions, small labels) | Avoid thin or decorative fonts [S 27] |
| Text | `TextScaled = true` + `UITextSizeConstraint` (MinTextSize 12, MaxTextSize 48) | White fill + dark `UIStroke` (ApplyStrokeMode Contextual, Thickness 2–3, colour 25,25,35) on every label |
| Panel bg | `Color3(255,248,235)` cream or `Color3(40,42,64)` navy (choose ONE theme; **recommend navy**, so rarity colours pop) | Transparency 0.05 |
| Panel stroke | `UIStroke` Border, Thickness 4, `Color3(20,20,30)` | Chunky outline = "Roblox simulator look" |
| Corner radius | Panels `UICorner` 0.06 scale (≈16 px); buttons 0.25 scale (pill-ish); slots 0.15 | |
| Button gradient | `UIGradient` Rotation 90, top colour +25% lighter than bottom | Example green: (120,235,110) → (60,180,70) |
| Button colours | Green = buy/confirm, Blue = navigate/open, Red = close/danger, Yellow = coins/premium, Grey = disabled | |
| Rarity colours | Use `Config.RarityColors` exactly (Common grey … Mythic pink) | Same colour for slot border, reveal flash, toast accent |
| Stroke scaling | UIStroke doesn't scale, so multiply Thickness by `viewport.Y / 1080` on resize | [S 29] |
| Motion | Hover: scale 1.0→1.06 (`Back`, 0.12 s). Press: 0.92 (0.06 s) → 1.0. Panel open: from 0.6 size + 1 transparency → 1.0 (`Back` Out, 0.25 s). Close: 0.15 s `Quad` In | Use `UIScale` for scale tweens, not Size |
| Sounds | Pop on open, click on press, "cha-ching" on purchase, error buzz on fail | |
| Icons | Simple, high-contrast, thick outline; no fine detail (mobile) | [S 27] |

**Reusable components** (build once in `src/client/UI/Components`): `ChunkyButton(color, text, icon)`,
`Panel(title, size)` (with title tab + red X), `CurrencyPill(icon, value)`, `Toast(kind, text)`,
`RarityCard(item)`, `ProgressBar(fill colour)`.

### 3.2 Main HUD

Rules `[M]` + `[S 28,29]`:
- **Top-centre:** global timer (invasion countdown). Everybody looks there.
- **Left-middle:** vertical stack of round menu buttons (Shop, Creatures, Index, Daily). This is the steal-a-X /
  simulator standard and stays clear of the Roblox top bar and the mobile thumbstick (bottom-left).
- **Top-left under the Roblox topbar:** currency pills. Keep the top-left ~(0..60 px, 0..58 px) free for
  Roblox's own buttons (`GuiService.TopbarInset`).
- **Bottom-right is the mobile jump/action zone.** Only the Smacker attack button goes there, above and left of jump.
- Mobile: buttons ≥ 44 px real size. Scale them with a `UIAspectRatioConstraint` (1) and size
  `UDim2.fromScale(0.07,0.07)` on PC, raised to `0.11` when `UserInputService.TouchEnabled` and the viewport is < 900 px wide.
  Move rare buttons into a "⋯" menu on small screens [S 29].

```
PC / landscape mobile (16:9)
+--------------------------------------------------------------------------------+
|[Roblox]  [🪙 1,250  +12/s]          ┌──────────────────────┐                   |
|          [🥚 2/4 hatching]          │ ⚔ INVASION IN 2:41   │   [⚙]             |
|                                     └──────────────────────┘                   |
|                                       (zone chip) FROSTBITE PASS ❄            |
| (●)Shop                                                                        |
| (●)Creatures                                                    [toast stack]  |
| (●)Index                                                        [toast     ]   |
| (●)Daily                                                                       |
|                                                                                |
|                        [ CARRYING: Rare Frost Dragon Egg ]                     |
|                        [ ▓▓▓▓▓▓░░ RUN to the red line!   ]                     |
|  ( thumbstick )                                                  (⚔)  ( JUMP ) |
+--------------------------------------------------------------------------------+
```

| Element | AnchorPoint | Position (scale) | Size (scale) | Notes |
|---|---|---|---|---|
| CurrencyPill (coins) | (0,0) | (0.01, 0.07) | (0.16, 0.06) | Icon left, FredokaOne number, "+X/s" small green. Punch scale 1.15 on gain; number tweens up |
| Hatch pill | (0,0) | (0.01, 0.14) | (0.13, 0.05) | Click → camera to base pads (P1) |
| Cycle timer | (0.5,0) | (0.5, 0.015) | (0.22, 0.07) | Green "ROAD OPEN 3:12"; yellow at ≤ 30 s; red pulsing "INVASION! 0:45" |
| Zone chip | (0.5,0) | (0.5, 0.09) | (0.18, 0.035) | Zone accent colour (Config.ZoneThemes); fades in for 3 s on `ZoneEntered` |
| Menu stack | (0,0.5) | (0.01, 0.5) | each (0.06,0.06), AspectRatio 1, `UIListLayout` padding 0.012 | Icon + small label under it; red "!" badge when something is claimable |
| Carry banner | (0.5,1) | (0.5, 0.82) | (0.32, 0.07) | Only while carrying; egg rarity colour stroke |
| Toast stack | (1,0) | (0.99, 0.25) | (0.24, 0.3) | Newest on top, max 4 |
| Attack button (touch only) | (1,1) | (0.86, 0.80) | (0.09, 0.09) AR 1 | Left of and above jump |
| Settings | (1,0) | (0.99, 0.015) | (0.04,0.04) | Music/SFX toggles, codes |

**Portrait phone:** stack the menu buttons along the bottom-centre in a row (`UIListLayout` horizontal,
Position (0.5,0.97), AnchorPoint (0.5,1)); the timer stays top-centre.

### 3.3 Shop (upgrades + cosmetics)

Pattern `[M]`: centred modal ~60% of the screen, tabs on top, grid of cards, big green buy button per card,
level pips, price in yellow. Opened from the HUD button **and** `ShopOpen`.

```
+--------------------------- SHOP --------------------------------[X]+
| [ UPGRADES ] [ COSMETICS ]                         [🪙 1,250]      |
|+--------------------++--------------------++--------------------+ |
||  👟  SWIFT BOOTS    ||  🛡  FORTIFIED     ||  💥 MONSTER MASHER| |
||  Run faster.        ||  Creatures take    ||  You + creatures  | |
||  ●●○○○  Lv 2/5      ||  less damage       ||  hit harder       | |
||  18 → 20 speed      ||  ●○○○○  Lv 1/5     ||  ○○○○○  Lv 0/5    | |
||  [ 🪙 150  BUY ]    ||  [ 🪙 250  BUY ]   ||  [ 🪙 75   BUY ]  | |
|+--------------------++--------------------++--------------------+ |
|+--------------------++--------------------+                       |
||  🏰 TOWER EXPANSION ||  🔥 WARM NEST      |       (scroll ▼)     |
||  [ 🪙 300 BUY ]     ||  [ MAX ✔ ]         |                       |
|+--------------------++--------------------+                       |
+-------------------------------------------------------------------+
```

| Part | Spec |
|---|---|
| Frame | AnchorPoint (0.5,0.5), Pos (0.5,0.5), Size (0.6,0.66), `UIAspectRatioConstraint` 1.6, mobile Size (0.92,0.8) |
| Title tab | Overlaps the top edge: AnchorPoint (0.5,0.5) at (0.5,0), Size (0.35,0.12), LuckiestGuy/FredokaOne, yellow gradient |
| Close X | AnchorPoint (0.5,0.5) at (1,0) (sits on the corner), red, AR 1, Size (0.08) |
| Tabs | Selected = filled blue + stroke 3; unselected = 40% darker |
| Grid | `ScrollingFrame` + `UIGridLayout` CellSize (0.31,0) with `UIAspectRatioConstraint` 0.8 per card, CellPadding (0.02,0.02); `AutomaticCanvasSize` Y |
| Card | Navy, UICorner 0.1, stroke 3; icon top 40%; name FredokaOne; level pips (5 circles); "now → next" value in green |
| Buy button | Green if affordable; **grey + red price** if not (tap → "Need 75 more coins!" toast). MAX = gold, disabled |
| Feedback | On buy: card punch scale, coin particles fly to the coin pill, "cha-ching" sound |
| Cosmetics tab | Same card; button states BUY / EQUIP (blue) / EQUIPPED (green ✔). Preview: rotating `ViewportFrame` model |

### 3.4 Creatures / Tower panel

Pattern `[M]` (pet inventory in PS99/Adopt Me + TD loadout): left = tower slots (your "team"),
right = inventory grid. Tap a creature → tap a slot (works on touch, no drag needed).

```
+------------------------ MY CREATURES ---------------------[X]+
| TOWER (5/8)                     | INVENTORY (12)  [Sort ▾]   |
| ┌────┐┌────┐┌────┐┌────┐        | ┌───┐┌───┐┌───┐┌───┐┌───┐ |
| │🐉R ││🦖C ││🐉E ││ +  │        | │🦖 ││🐉 ││🐉 ││🦖 ││🐉 │ |
| │▓▓▓░││▓▓▓▓││▓░░░││    │        | │ U ││ R ││ L ││ C ││ E │ |
| └────┘└────┘└────┘└────┘        | └───┘└───┘└───┘└───┘└───┘ |
| ┌────┐┌────┐┌────┐┌────┐        | ┌───┐┌───┐ 🩹2             |
| │ +  ││ 🔒 ││ 🔒 ││ 🔒 │        | │🦖 ││🐉 │ (injured, grey) |
| └────┘└────┘└────┘└────┘        | └───┘└───┘                 |
|---------------------------------+----------------------------|
| [selected] EPIC CINDERJAW   ❤ 276/276  ⚔ 32  🎯 50  Breath   |
|            [ PLACE ON TOWER ]  [ REMOVE ]                     |
+---------------------------------------------------------------+
```

| Part | Spec |
|---|---|
| Frame | Same modal as shop: (0.66,0.72) PC, (0.94,0.85) mobile |
| Slot cell | AR 1, UICorner 0.15, **UIStroke thickness 3 in rarity colour**, `ViewportFrame` with the creature model (or an icon in v0.1), rarity letter badge in the bottom-right, HP bar under it (green → red) |
| Empty slot | Dashed look (light stroke, Transparency 0.5) with "+" |
| Locked slot | Dark, 🔒 icon, tap → jump to Tower Expansion in the shop |
| Injured | Greyscale (`ImageColor3` grey, Transparency 0.4) + 🩹N waves badge; not placeable |
| Sort | Rarity ▾ / Damage ▾ / Newest |
| Detail bar | Bottom 22% of the panel; FredokaOne name in rarity colour; stat icons |
| Feedback | Placing → slot punch + small sparkle; creature appears on the tower in the world |

### 3.5 Hatch reveal popup

Pattern `[M]` from pet-hatch games: darkened full screen, egg centre, 3 wobbles, crack, white flash,
rarity-coloured sunburst rotating behind the creature, name + rarity banner, then "Awesome!" button.
**Total ≤ 3.5 s, tap anywhere to skip** (repeat hatching must not get tedious).

```
+--------------------------------------------------------------+
|                    (screen dimmed 50%)                       |
|                  ✦  ✦   \ | /   ✦  ✦                        |
|                      ── (sunburst) ──                        |
|                        [ 3D CREATURE ]                       |
|                      /  spinning  \                          |
|                ╔═══════════════════════╗                     |
|                ║   ★ LEGENDARY ★       ║  (rarity gradient)  |
|                ║      VOLTRAPTOR       ║                     |
|                ╚═══════════════════════╝                     |
|                ❤ 352  ⚔ 32  🎯 55   NEW! (first in Index)    |
|                   [   AWESOME!   ]  [ PLACE NOW ]            |
+--------------------------------------------------------------+
```

| Step | t (s) | Detail |
|---|---|---|
| Dim | 0–0.2 | Full-screen Frame, black, Transparency 1 → 0.5 |
| Egg | 0.2–1.6 | `ViewportFrame` (0.4,0.4) centred; 3 wobbles of increasing angle (±8°, ±14°, ±22°); slight screen shake |
| Flash | 1.6–1.8 | White Frame Transparency 0 → 1; "crack" sound |
| Reveal | 1.8–3.0 | Creature scales 0 → 1.1 → 1.0 (`Back`); sunburst ImageLabel spins (Rotation +90/s) in the rarity colour; banner slides up from Y 0.9 → 0.7 |
| Rarity extras | | Epic+: confetti particles. Legendary+: louder fanfare + **server-wide chat/toast announcement**. Mythic: rainbow `UIGradient` animated Offset on the banner |
| Buttons | 3.0+ | Green "AWESOME!" closes; blue "PLACE NOW" opens the creatures panel with this creature selected |

### 3.6 Invasion warning banner

Triggered by `CycleUpdate("Warning")` (10 s) and `("Invasion")`.

```
+--------------------------------------------------------------+
|▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓|
|   ⚠  MONSTERS INCOMING!  ROAD CLOSES IN  7  — GET HOME! ⚠    |
|▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓|
|   (red/black hazard stripes, scrolling)                      |
```

| Part | Spec |
|---|---|
| Banner | AnchorPoint (0.5,0), Pos (0.5,0.12), Size (1,0.09); red (220,40,40) → dark red gradient; tiled hazard-stripe image scrolling horizontally |
| Text | LuckiestGuy/FredokaOne white, stroke 3 black; countdown number punches each second (scale 1.3 → 1) with a tick sound |
| Edge vignette | Red screen-edge ImageLabel pulsing Transparency 0.6 ↔ 0.85 while the player is still past the red line |
| Invasion start | Banner swaps to "⚔ DEFEND YOUR TOWER! 0:60" for 2.5 s, then shrinks into the top-centre timer (tween Size/Position) |
| Invasion end | Green "WAVE CLEARED! +340 🪙 · 23 monsters" summary card for 3 s; injured creatures listed in grey |

### 3.7 Toasts / notifications (`Notify`)

| Kind | Colour (bg) | Icon | Use |
|---|---|---|---|
| info | Blue (60,140,255) | ℹ | "Egg returned to its pedestal" |
| success | Green (70,200,90) | ✔ | "SAFE! Egg secured", purchases |
| warning | Yellow (255,190,40), dark text | ⚠ | "Not enough coins", hatch pads full |
| danger | Red (230,60,60) | ✖ | "Flung! You dropped the egg", creature injured |

Spec: Size (1,0) of the stack width × 0.22 of stack height, UICorner 0.25, stroke 3 dark, slide in from the right
(Position X +1 → 0, `Back` 0.25 s), stay 3 s, fade out 0.3 s. Max 4 visible; merge duplicates ("x3").
**Floating world text** for coins (`MonsterKilled`): BillboardGui "+20" in yellow FredokaOne, rises 3 studs
and fades in 0.8 s.

### 3.8 Mobile thumb-zone rules

1. Bottom-left 35% × 45% = thumbstick. **No UI there.**
2. Bottom-right = jump (Roblox) + our Attack. Nothing else.
3. Interaction is ProximityPrompt-first (works on touch for free); custom buttons only for menus.
4. Every tap target ≥ 44 px; spacing ≥ 8 px. Test on a 667×375 viewport in Studio's device emulator.
5. Modals take ≥ 90% width on phones and close with a big X **and** a tap outside.
6. Design mobile-first; most Roblox players are on phones `[S 28]` `[M]`.

---

## 4. Economy & pacing

### 4.1 First minutes (the critical window)

Our persona's rule: the first 60 s decide retention, and D1 below 25% means onboarding is failing `[M]`. Steal-a-X games give the first
reward almost immediately (grab the first item within seconds; the first income tick shows right away) `[S 5,9]` `[M]`.

| Time | Target event | Current config | Recommendation `[R]` |
|---|---|---|---|
| 0:00–0:30 | First egg stolen | Meadow 12 speed guardian, Common/Uncommon | OK. Add an arrow, an objective chip and a glowing first pedestal |
| 0:30–0:50 | First egg placed, hatch starts | Common 15 s hatch | **Tutorial egg hatches in 5 s** (first egg ever) |
| ~1:00 | First creature on tower | 3 slots | Auto-open the Creatures panel with "Place it!" pointer |
| ≤ 2:00 | **First upgrade bought** | 50 starting coins, Swift Boots 50 | Good: the player can buy on minute 1. Make the shop button pulse when affordable |
| 3:30 | First invasion | 60 s | Make wave 1 easy (BaseCount 6) so the first invasion is a win with ~60–100 coins |
| 5–10 min | 2nd/3rd upgrade, first Rare from Frost | Costs 150–250 | Fits. Passive $/s keeps coins ticking |

### 4.2 Rough coin curve (target, not yet simulated) `[R]`

| Session time | Coins/min (all sources) | Typical unlock |
|---|---|---|
| 0–10 min | 40–80 | Speed L1–2, Damage/Defense L1, 1st cosmetic trail (200) |
| 10–30 min | 120–250 | Tower slot 4 (300), Warm Nest L1–2, Volcano eggs |
| 30–60 min | 300–600 | Slots 5–6, Speed L4, first Legendary attempt in City |
| 1–3 h | 800–2000 | Slots 7–8, upgrades maxing, Void Mythic chase → rebirth (P1) |

Shape: each upgrade level costs ~2.5–3× the previous (already true in Config). Income should grow ~2× per
zone unlocked, so the next goal always looks 3–6 minutes away. **The total cost to max everything** (≈ 45K coins incl.
slots) at about 1,000/min late-game ≈ 1–2 h of play, which is about right for a v0.2 "complete" run before rebirth.

### 4.3 Monetization patterns for later (P2) `[M]` unless noted

| Type | Example for Egg Heist | Note |
|---|---|---|
| Gamepass | **VIP** (+20% coins, gold nametag), **+2 Hatch Pads**, **2× Speed Boots** cap, **Auto-collect** | One-time, permanent; the standard for top games |
| Gamepass | **Extra tower slot (9th)** | Only above the free max, never gating the free curve |
| Dev product | Coin packs; **instant-hatch** a single egg; 15-min 2× coins potion | Consumables |
| Dev product | "Revive" an injured creature | OK if injuries stay short for free players |
| Robux eggs | Premium egg with exclusive creature | **Paid random item:** must show every outcome + exact odds, and must check `PolicyService:GetPolicyInfoForPlayerAsync().ArePaidRandomItemsRestricted` to block ineligible players. Some regions restrict these (e.g. a UK under-18 rule) [S 30,31] |
| Private servers | Cheap (e.g. 50–100 R$) | Popular with friend groups |

**Avoid for a kid audience** `[R]` (sources on concerns: Polygon criticism of SaB pay-to-win via [S 6]; PS99 "most aggressive monetisation machine" [S 17]; Roblox's own monetisation ethics):
- Fake scarcity timers on purchases ("offer ends in 0:59!" that resets).
- Pop-up purchase prompts the player didn't ask for, especially right after a loss (flung / creature injured).
- Paid random eggs without odds, or "near-miss" reveal animations that fake almost-Mythic results.
- Robux-only power that beats free players in PvP stealing (SaB's criticised pay-to-win).
- Streak systems that **wipe** progress for missing a day.
- Rewards for watching feeds/reels or for idling AFK in front of content (now policy-restricted for Kids/Select) [S 24–26].
- Confusing currency ladders (gems → tokens → coins) that hide Robux prices. Always show R$ on paid buttons.
- Paid items must look clearly different from earned ones (badge "R$") — in our Roblox designer persona `[M]`.

**Discovery note:** to show up for ages 5–15 (Roblox Kids / Select accounts, launched Apr 2026) a game needs a Minimal/Mild
maturity label, a verified creator (ID + 2-step), and a selection review. Keep Egg Heist cartoon-mild (fling, not
gore) so this route stays open. `[S 32,33]`

---

## 5. Creature & monster visual / naming trends

**What reads in thumbnails and icons** `[M]` unless noted:
- **Big head, small body, huge eyes** (chibi). The face is legible at 64 px.
- **One loud signature feature** per creature: a flaming tail, crystal horns, a glowing visor. Silhouette first.
- **Saturated, high-contrast colours** plus rim glow on rare tiers. Rarity has to be visible at a glance (PS99 Gold/Rainbow/Shiny variants) `[S 18]`.
- **Size = status.** "Huge" / "Titanic" pets are the prestige objects in PS99 `[S 18]`; Steal An Egg ranks pets by $/s and size `[S 4]`.
- **Meme / absurd names drive virality** (Italian Brainrot: "Tralalero Tralala", etc.) `[S 6,7]`. Roblox has moved against gen-AI
  brainrot-farming games `[S 24]`, and the brainrot names are IP-contested (lawsuits) `[S 34,35]`. **Don't copy brainrot characters.**
  Use our own punny compound names instead (already the house style: Sproutosaur, Cinderjaw, Voltraptor, Nyxdrake). Easy to say aloud, works in clips.
- Thumbnails that win: a character's **shocked/excited face** + giant item (egg) + a chasing monster + a bright
  sky. 3 elements max, readable at phone size `[M]`.

**Recommended art direction for our part-built low-poly models** `[R]`:

| Aspect | Guideline |
|---|---|
| Proportions | Head ≈ 40–50% of creature height; stubby legs; eyes = 2 white `Ball` parts + black pupils, big (≥ 25% head width) |
| Materials | `SmoothPlastic` for bodies (clean, cheap); `Neon` only for eyes/accents/rarity glow; zone theme materials on the ground only |
| Palette | 1 base + 1 accent + 1 neon per creature; the base colour hints at the zone (Frost = ice blue, Volcano = orange/charcoal, City = teal/gunmetal, Void = purple/black) |
| Rarity read | Common: plain. Uncommon: +accent stripes. Rare: +small horns/spikes. Epic: +glowing parts. Legendary: +`PointLight` + sparkle `ParticleEmitter`. Mythic: +aura ring + colour-cycling neon. **Scale +10% per tier** (Config already ×1.0 → ×1.5 for eggs) |
| Eggs | Classic oval (2–3 stacked balls/cylinders), **spots or stripes in the hatched creature's colours** (players learn what they'll get), rarity-coloured glow at the base |
| Guardians | 2.5–4× player height, **sleeping pose readable from far away** (closed eyes = thin neon lines, "Z z z"); wake = eyes open in red neon + "!" |
| Monsters | Goofy menace, not scary: Goblin with a big nose, Slime with googly eyes, Golem made of crystals. Purple/green "enemy" hue family so they never look like our creatures |
| Part budget | Creature ≤ 25 parts, monster ≤ 15, guardian ≤ 40 (6 plots × 8 creatures + waves on mobile) |
| Names | Pattern `<element/zone> + <animal fragment>`: Frostwing, Cinderjaw. Monsters `<adjective> + <noun>`: Goblin Grunt, Bone Bat. Keep ≤ 12 characters for UI cards |

---

## 6. Top 10 recommendations for Egg Heist

1. **Lead with what Steal An Egg doesn't have:** the guardian chase and the invasion defense. Put both in the thumbnail
   (kid running with a glowing egg + roaring guardian behind) and in the first 3 minutes. (P0)
2. **First egg ≤ 30 s, first hatch ≤ 60 s, first upgrade ≤ 2 min.** Tutorial egg hatches in 5 s; arrow to the first pedestal. (P0)
3. **Build the HUD and panels from the templates in §3:** chunky navy panels, 4 px dark strokes, FredokaOne,
   left-side menu stack, top-centre invasion timer, mobile thumb zones kept clear. (P0)
4. **Make the hatch reveal a show** (≤ 3.5 s, skippable) with a server announcement for Legendary+. (P0)
5. **Passive $/s from tower creatures,** shown as "+X/s" next to the coins, so idle time still feels productive. (P0)
6. **Juice the escape:** wake "!", chase music, red vignette, "SAFE!" toast, coin fly-to-pill animations. (P0)
7. **Return hooks next:** daily reward calendar (no streak wipes), offline hatching + "while you were away", Creature Index. (P1)
8. **Shiny variants (1/20) and Blood Moon invasions:** cheap content with high hype. (P1)
9. **Nest Rebirth** for the long tail (keep creatures, +coins %, +1 hatch pad). Ship content drops on **weekends**. (P1)
10. **Monetise ethically, later:** gamepasses first; any Robux egg shows full odds and respects `ArePaidRandomItemsRestricted`;
    never reward feed-watching; keep the Minimal/Mild maturity label to qualify for Roblox Kids/Select. (P2)

---

## Sources

1. Search summary of ROLearn market report Nov 2026 (Steal An Egg #1 ≈791K avg CCU; Brookhaven ≈356K; Blox Fruits ≈276K) — https://rolearn.dev/trend-reports/roblox-market-report-2026-11/
2. Bloxodes, "Roblox in November 2026: Top 100 Games, Genres and Player Trends" (weekend vs weekday CCU) — https://bloxodes.com/stats/reports/roblox-november-2026
3. Datarefs (Steal An Egg 981.6K, Brookhaven 285.8K on Nov 4; Brookhaven 89.15B visits) — https://www.datarefs.com/?p=3220
4. Steal An Egg guides (loop, $/s, fusing, speed-gated biomes) — https://games.gg/roblox/guides/steal-an-egg-beginner-guide/ · https://allthings.how/steal-an-egg-beginner-guide-biomes-speed-and-pets-explained/ · https://games.gg/steal-an-egg/ · https://www.player.one/robloxs-steal-egg-beating-some-platforms-biggest-games-164086
5. Kotaku on Steal a Brainrot — https://kotaku.com/steal-a-brainrot-roblox-empire-review-popular-memes-1851787027
6. Steal a Brainrot (Wikiwand; Screen Rant & Polygon quotes) — https://www.wikiwand.com/en/articles/Steal_a_Brainrot
7. PC Gamer on Steal a Brainrot — https://www.pcgamer.com/games/sim/one-of-robloxs-biggest-experiences-right-now-is-a-bizarre-italian-brainrot-character-stealing-simulator-and-lord-help-me-i-now-understand-why-its-so-popular
8. Bloomberg, "Steal A Brainrot Battles Its Many Imitators" (2026-03-24) — https://www.bloomberg.com/news/articles/2026-03-24/roblox-s-hit-game-steal-a-brainrot-battles-its-many-imitators
9. SaB lock/rebirth guides — https://allthings.how/steal-a-brainrot-roblox-efficient-stealing-events-and-rebirths · https://beebom.com/steal-a-brainrot-rebirth-guide-levels-and-rewards/
10. PocketGamer.biz, Grow a Garden 21.3M CCU — https://www.pocketgamer.biz/robloxs-grow-a-garden-hits-industry-record-213m-concurrent-users-surpassing-pubg-fortnite-and-more
11. PC Gamer, Grow a Garden 8.9M — https://www.pcgamer.com/games/survival-crafting/a-roblox-farming-game-made-by-a-teenager-in-like-three-days-had-8-9-million-players-online-at-the-same-time-steam-peaked-at-11-5-million-across-all-games-on-the-same-day
12. Tubefilter on the GaG/SaB admin-abuse record — https://www.tubefilter.com/2025/08/25/roblox-grow-garden-steal-brainrot-admin-war-record/
13. Gamezebo, GaG pet egg restocks — https://www.gamezebo.com/walkthroughs/grow-a-garden-pet-eggs/ · weather events: https://beebom.com/grow-a-garden-weather-events/amp
14. Adopt Me rarities/eggs — https://www.psu.com/news/how-to-get-rare-and-legendary-pets-in-adopt-me/
15. Adopt Me egg hatching — https://games.gg/adopt-me/guides/adopt-me-rare-egg-hatching-guide/
16. Adopt Me pets list — https://www.pocketgamer.com/roblox/roblox-adopt-me-pets-list-and-how-to-get-them
17. RoWatcher, "Pet Simulator 99: Inside Roblox's Most Aggressive Monetization Machine" — https://rowatcher.com/news/pet-simulator-99-inside-roblox-s-most-aggressive-monetization-machine
18. PS99 wiki & Huge pets — https://roblox.fandom.com/wiki/BIG_Games_Pets/Pet_Simulator_99 · https://www.sportskeeda.com/roblox-news/pet-simulator-99-sad-egg-how-get-huge-pets
19. Tower defense on Roblox (renaissance) — https://rowatcher.com/news/tower-defense-is-thriving-on-roblox-inside-the-genre-s-renaissance
20. TDS vs Anime Defenders (TDS ≈3M MAU) — https://earnaldo.com/blog/tower-defense-simulator-vs-anime-defenders
21. All Star TD tracker — https://rowatcher.com/games/1720936166/og-all-star-tower-defense
22. GGRecon, fastest-growing new Roblox games Nov 2026 — https://www.ggrecon.com/articles/fastest-growing-new-roblox-games-november-2026/
23. RoTrends live chart pages — https://rotrends.com/game/10772740216
24. Kotaku, Roblox cracks down on doomscrolling games like Steal An Egg — https://kotaku.com/roblox-cracks-down-on-doomscrolling-games-like-steal-an-egg-that-forces-players-to-watch-reels-while-running-on-a-treadmill-2000727952
25. Massively OP (2026-08-29) — https://massivelyop.com/2026/08/29/roblox-clamps-down-on-gen-ai-brainrot-scrolling-games-after-steal-an-egg-goes-viral/
26. GamesRadar on the takedown — https://www.gamesradar.com/games/simulation/roblox-takes-down-controversial-doomscrolling-game-promises-to-remove-others-that-reward-watching-a-continuous-feed-of-content-as-theyre-not-appropriate-for-younger-users
27. Roblox Creator Hub, UI and UX design — https://create.roblox.com/docs/production/game-design/ui-ux-design
28. DevForum UI design guides — https://devforum.roblox.com/t/ui-design-guide/2975811 · https://devforum.roblox.com/t/3074034
29. Roblox Creator Hub, Adaptive design guidelines — https://create.roblox.com/docs/production/publishing/adaptive-design
30. Roblox Creator Hub, Paid random items — https://create.roblox.com/docs/production/monetization/paid-random-items
31. DevForum, paid random items restriction for UK under-18 — https://devforum.roblox.com/t/update-on-paid-random-items-restriction-for-uk-users-under-18/3072183
32. Roblox Creator Hub, Kids and Select — https://create.roblox.com/docs/production/publishing/kids-and-select
33. Roblox newsroom, Introducing Roblox Kids and Select accounts (Apr 2026) — https://about.roblox.com/newsroom/2026/04/introducing-roblox-kids-and-select-accounts
34. PC Gamer, brainrot game lawsuit — https://www.pcgamer.com/games/a-brainrot-themed-roblox-game-is-taking-a-brainrot-themed-fortnite-game-to-court-for-being-a-copy/
35. IPKat (Nov 2026) on brainrot IP — https://ipkitten.blogspot.com/2026/11/the-law-or-lore-of-infamous-generative.html

**Not verified this session `[M]`:** exact HUD layouts, font choices, and the hatch-animation timing of specific games (from
general familiarity with the genre), Anime Defenders/Toilet TD current CCU, daily-reward and group-reward implementations.
Before v0.2 the UI/UX designer should spend 10 minutes playing Steal An Egg and one TD game on a phone and compare.
