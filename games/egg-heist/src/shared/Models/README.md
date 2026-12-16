# Models (procedural, part-built)

`require(ReplicatedStorage.Shared.Models)` gives you:

| Function | Returns |
|---|---|
| `Models.Egg(eggId, rarity)` | Egg model. PrimaryPart `Shell` (unanchored, CanCollide false, Massless). Decorations are welded to it. |
| `Models.Creature(creatureId, rarity)` | Baby dragon / dino rig, about 3.7 studs tall (Common) to 5 studs (Mythic) |
| `Models.Monster(monsterId)` | Wave monster rig |
| `Models.Guardian(guardianId)` | Zone boss rig, about 16 to 21 studs tall |
| `Models.Props.*` | Anchored scenery used by `WorldBuilder` (Tree, SnowPine, IceSpike, LavaRock, LavaPool, Volcano, NeonBuilding, StreetLight, Billboard, VoidCrystal, FloatingRock, LampPost, Arch, ...) |

Every model is unparented, has `PrimaryPart` set and is tagged `Animated`. Attributes: `Rig`, `Kind`, `ContentId`, `Rarity` (eggs, creatures and monsters), `Scale`, `ModelHeight`.

## Pivots
- **Characters:** the pivot is at the feet. `HumanoidRootPart.PivotOffset` points to ground level, so `model:PivotTo(groundCFrame)` stands the model on that point. The root's bottom is at `Humanoid.HipHeight`.
- **Eggs:** the pivot is at the bottom of the egg. Use `egg:PivotTo(pad.CFrame * CFrame.new(0, pad.Size.Y/2, 0))`. The Shell is unanchored by default. Anchor it when it is displayed, and weld it when it is carried.
- **Facing:** every model faces -Z (`LookVector`). Tower slots and pedestals have identity CFrames. `GuardianSpawn` is rotated so its `LookVector` points at the road centre (+X or -X). A plain `PivotTo(spawn.CFrame)` lines the model up in every case.

## Map notes (WorldBuilder, v0.2)
- **Road width.** Everything scales with `Config.World.RoadWidth` (80): zone grounds, rails, `Bounds`, arches, the red line, `RoadBarrier` and the hub opening. Decor sits outside the lane edges. Only flat, non-colliding accents and flowers touch the lane. Pedestals sit at X = -0.55, 0 and +0.55 × half-width, in the middle third of each zone.
- **Guardian dens.** Each zone has a `Decor.GuardianDen` model. It is a nook 40 studs long and 38 deep, cut into the road edge. Zones 1, 3 and 5 put it on the left (-X); zones 2 and 4 put it on the right (+X). The zone attribute `GuardianSide` is -1 or 1. The den is open toward the road. The rail and the `Bounds.RoadSide` walls have a gap at the den mouth, and the `Bounds` `DenBack`/`DenSide` walls enclose the rest. `GuardianSpawn` is 17 studs from the lane edge, at the den's centre Z. Themes: Meadow moss bed, Frost ice cave mouth, Volcano lava rock nest, City scrap-metal garage, Void crystal alcove.
- **Tower HP.** `Plot.Tower.HpAnchor` is an invisible, non-colliding 1-stud part about 3 studs above the tower top (Y ≈ 30). Hang the HP BillboardGui on it.
- **Optional damaged look.** `Plot.Tower.Damage` holds cracks, rubble and a `SmokeSource` part. They all start hidden (Transparency 1). Each one has a `DamageStage` attribute: 1 means show it at 50% HP or below, 2 means show it at 25% HP or below, or when the tower is destroyed. To show one, set Transparency to its `ShownTransparency` attribute, and enable `SmokeSource.DamageSmoke` for stage 2. Nothing requires this.

## Rig conventions (for the animator)
- Each limb is attached with a Motor6D. The Motor6D has the same name as the limb and is parented to it, with `Part0` set to the parent limb.
- `C0` has no rotation and sits at the real pivot point (hip, shoulder, neck base, tail base or wing root). It is aligned with the root's axes.
  - X rotation is pitch. A positive value lifts parts that point forward.
  - Y rotation is yaw.
  - Z rotation is roll. A positive value raises the +X (right) side, so a flap is `WingL Angles(0,0,-a)` together with `WingR Angles(0,0,a)`.
- Decorations (eyes, horns, spikes) use `Weld`s, never Motor6Ds.
- Parent → child structure:
  - `Body` is jointed to the root.
  - `Head`, the legs, the arms, the wings and `Tail` are jointed to `Body`.
  - `Jaw` is jointed to `Head`, and `Tail2` to `Tail`.
  - Exception: on VoidWyrm the wings are jointed to `Head`, because its `Head` limb is the rearing neck.
  - Hydraling also has the extra limbs `HeadL` and `HeadR`, both jointed to `Body`.
  - MossTurtle has `Shell`, jointed to `Body`.
- Blob (SlimeBlob): `Body` contains a SpecialMesh named `Mesh`. Animate `Mesh.Scale` for squash and stretch. Body's joint is at its base.
- Flyer (BoneBat): HipHeight is 3.2, so it hovers.

## Tweaking
- **Colours and themes:** the `THEMES` table in `Eggs.luau`, the `DRAGONS` table in `Creatures.luau`, and the palette at the top of each builder.
- **Sizes:**
  - Eggs: `Eggs.RARITY_SCALE`
  - Creatures: `Creatures.RARITY_SCALE`
  - Monsters and guardians: the `scale` value in each builder.
- **Body plans** shared by several models live in `Bodies.luau`: dragon, quadDino, raptor and brute. Low-level helpers live in `Rig.luau`.
