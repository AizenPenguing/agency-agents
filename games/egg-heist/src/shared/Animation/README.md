# Animation (client-side, procedural)

No animation assets. Every client animates every model tagged **`Animated`** locally by writing
`Motor6D.Transform` once per frame in `RunService.PreSimulation` (the Animator writes Transform before
PreSimulation and physics reads it after, so our values win). Nothing replicates.

| File | What |
|---|---|
| `ProceduralAnimator.luau` | `ProceduralAnimator.start()` (idempotent). One loop drives all models. |
| `AnimationPreview.luau` | `cycle(model, interval?)` / `cycleAll()` cycle attributes for testing in Play mode. Both return a `stop()` function. |
| `src/client/Controllers/AnimationController.client.luau` | Calls `start()`. |

## Attributes read

| Attribute | Use |
|---|---|
| `Rig` | `Biped, Quadruped, Dragon, Flyer, Blob, Serpent, Egg`. Unknown/missing uses `Biped` (`Egg` if `Kind == "Egg"`). |
| `AnimState` | `Sleep, Idle, Walk, Run, Attack, Hurt, Dead, Wake` |
| `HatchProgress` (eggs) | 0..1: rock, then wobble, then crack-shake past 0.85. Crossing 1 plays a hop and a sparkle burst. |
| `Carried` (eggs) | bob and tilt |
| `Rarity` (eggs) | sparkle color (`Config.RarityColors`) |

## State behavior

- Changes between states cross-fade over 0.2 s (one-shots fade in over 0.04–0.08 s).
- **Idle / Walk / Run** are picked by the HumanoidRootPart's horizontal `AssemblyLinearVelocity`.
  Above 0.8 studs/s the model walks; above 15 it runs (`AnimState == "Run"` also forces Run).
  Gait speed = ground speed / (leg length × stride). If the attribute says Walk/Run but the model is
  not moving (an anchored preview), the cycle plays at a nominal speed.
- **Attack, Hurt, Wake** are one-shots: they play once (0.6 / 0.35 / 1.0 s; dragon breath 0.9 s), then
  go back to locomotion visuals even if the server never resets the attribute. Moving from `Sleep` to
  any state except Dead also plays Wake and the "!" pop.
- **Sleep** shows a floating "Z z z" BillboardGui (MaxDistance 120) until the model wakes.
- **Hurt** adds a 0.15 s red `Highlight`, a knockback jolt and a squash.
- **Dead** tips the model over around the ground edge, fades it with `LocalTransparencyModifier`, and ends with a poof.

## Requirements on models (Models factory)

- Name each Motor6D exactly like its `Part1`. Put the **C0 position at the anatomical pivot**
  (shoulder, hip, neck base, tail base, wing root) and keep C0 **rotation-free** (aligned with the root,
  which faces -Z). Limbs swing around C0, so a joint placed at the part's center spins in place.
  Rotated C0s still work, but their axes are converted assuming the parent is aligned with the root.
- Limbs can hang off the root or off `Body`. Joints whose `Part0` is the root also get the whole-body
  offset (bob, lean, lunge, tip over).
- Any part can be missing. Blob squash and stretch uses a `SpecialMesh` in `Body` when there is one;
  otherwise it is faked with Body movement.
- Eggs: anchored eggs are moved locally with `Model:PivotTo`. The animator compares the current pivot
  with the last one it wrote, so a server move is picked up as the new base on the next frame.
  Unanchored carried eggs animate only through a **Motor6D or Weld** that joins Shell to the carrier.
  A WeldConstraint carry gets no bob.

## Adding a rig

Add `Rigs.MyRig(state, pose, rec, stateTime)` in `ProceduralAnimator.luau` and handle
`Idle, Walk, Run, Attack, Sleep`. Hurt, Wake and Dead are generic layers built on your Idle and Sleep
poses. Write `pose[jointName] = CFrame` (rotation about the pivot), `pose._Root` (body offset in root
space) and optionally `pose._Squash = CFrame.new(sx, sy, sz)`. These fields are available on `rec`:
`t` (time), `phase` (gait radians), `s` (size scale, 1 = player size), `g` (root height above ground),
`hip`, `lookYaw`, `joints`, `mesh`, `bodyH`.
Angle conventions: `A(+x)` swings hanging limbs forward and tilts heads and jaws up (jaw open = negative x).
`A(0,0,+z)` raises right-side limbs and wings; use the negated value for the left side.

## Tuning constants (top of `ProceduralAnimator.luau`)

`CULL_DISTANCE` 250 (not updated beyond it) · `LOD_DISTANCE` 120 (every `LOD_EVERY` = 3 frames beyond it, staggered) ·
`BLEND_TIME` 0.2 · `BLEND_IN` · `DURATION` · `RUN_SPEED` 15 · `MOVE_EPSILON` 0.8 · `NOMINAL_SPEED` ·
`STRIDE` (Walk 2.3 / Run 3.2 leg lengths per cycle) · `LOOK_DISTANCE` 45 · `DEAD_FADE_DELAY` / `DEAD_FADE_TIME`.

## Performance

There is one `PreSimulation` connection. Joints and their C0 are cached and rebuilt only when a
Motor6D, BasePart or SpecialMesh is added or removed, which keeps it StreamingEnabled-safe. Pose
tables are reused between frames. Instances are created only on events (Zzz, "!", Highlight, bursts),
never per frame, and Debris cleans them up. Models outside the workspace are ignored.
