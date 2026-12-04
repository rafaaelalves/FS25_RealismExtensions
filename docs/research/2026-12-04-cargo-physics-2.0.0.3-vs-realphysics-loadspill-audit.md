# Cargo Physics 2.0.0.3 vs RealPhysics LoadSpill — full exact source review and single-owner stack decision

**Audit 2026-12-04.** User supplied `FS25_CargoPhysics(1).zip` to decide whether it replaces/contains the currently installed Tubez47 RealPhysics LoadSpill or complements it. Separate requested RH/WA audit recorded in RC. **Mud + Wheel Replacement and other-chat runtime log investigations intentionally deferred until both audits complete.**

## Package and provenance

| Item | Exact result |
| --- | --- |
| ZIP internal mod | **Cargo Physics 2.0.0.3**, author **Olicatam**, `descVersion=116` |
| Uploaded ZIP size | **291,283 bytes** |
| SHA-256 | **`633ecc694880d58fcae2c54866dce49fd25a44e06089e418d3ac71327f726f11`** |
| Archive | 33 real files: **4 Lua, 28 XML, 1 DDS** |
| Structural validation | ZIP CRC PASS; **4/4 Lua `texlua loadfile` PASS**, **28/28 XML strict parse PASS** |
| External corroboration | Public [Cargo Physics v2.0.0.3 description](https://farmingsimulator25mods.com/cargo-physics-v2-0-0-3/) dated 2026-11-28 matches the observed features and author; no independent official binary checksum. |
| Gameplay test | **NONE**: no GIANTS engine, real installed trailer, controller test, save reload, MP late join or performance benchmark |

Main scripts: `CargoMotion.lua` (dimensionless damped sliding material model), `CargoPhysics.lua` (native fill plane geometry + bounded COM offset), `CargoSettings.lua` (server-authoritative save setting and MP event), `Register.lua` (registration for all vehicle types with native `FillVolume` specialization). All 27 language XML and modDesc are present, plus icon. No overwritten source/assets copied into RC/RE.

**LoadSpill comparison evidence tier:** The user previously supplied and audited `FS25_RealPhysics_LoadSpill.zip` (historical prior chat audit), but that original ZIP **was not attached in this turn and could not be reopened as an exact binary**. Its published author [Tubez47 itch.io description](https://tubez47.itch.io/fs25-realphysics-loadspill) confirms spill on rollover, actual ground deposition and partial material loss, as well as tilt-responsive unloading speed/area. The side-by-side source conclusions for *Cargo* are exact; LoadSpill is based on prior findings and current official functional description, not a new binary-by-binary diff.

## 1. Two physically distinct phenomena — **complementary, not substitutes**

| Dimension | Cargo Physics 2.0.0.3 | RealPhysics LoadSpill |
| --- | --- | --- |
| In-bed material shifts during braking/acceleration/cornering | **YES**, server sim plus client animated fill plane | Not primary function |
| Surface shape responds to road bumps, gradient and jolt | **YES**, `fillPlaneAdd` removes and re-adds equal volumes | Not primary function |
| Material-dependent response | **YES**, native material `maxPhysicalSurfaceAngle` plus named mobility factors (canola 1.40, stone 0.42, etc.) | Fill-type allowlist, but not particle flow within body |
| Actual center-of-mass offset with payload | **YES, bounded** and only for eligible dynamic mass-component trailers | Not its principal independent owner |
| Rollover cargo loss and ground piles | **NO** | **YES** |
| Discharge rate and length change during tipping | **NO** | **YES** |
| Overfilling or tarp-closed spill logic | **NO** | Not established by this latest-source audit; don't invent coverage |
| Role | **Cargo mobility and balance INSIDE truck/trailer** | **Loss/emptying of cargo OUTSIDE truck/trailer** |

**Cargo never calls native `FillUnit.addFillUnitFillLevel`, `setFillUnitFillLevel`, `DensityMapHeightUtil.tipToGround...` or discharge methods to remove liters or create ground piles.** Its `area` helper applies equal negative/positive `fillPlaneAdd` operations; numerically zero net volume, but the engine's native fill-plane capacity/geometry must be checked for actual conservation during play. No direct TerrainDeformation/heightmap writer. **Cargo Physics does not engulf/replace LoadSpill.**

## 2. How the actual Cargo implementation works

- Native capability discovery: `TypeManager.validateTypes` adds `CargoPhysics` specialization to `FillVolume` vehicle types, including modded trailers and hoppers where supported. `onPostLoad` maps candidate visual fill volumes to **one simulation entry per fillUnitIndex**. No new vehicle XML, fill texture or replacement cargo mesh.
- Material model `CargoMotion.material`: reads GIANTS `massPerLiter` for mass, `maxPhysicalSurfaceAngle` and curated mobility. It uses inertial acceleration, gravity projected into container frame, damped spring relaxation, directional impact velocity, vertical bump, static friction/settling; `CargoMotion.step` substeps up to 25 ms to reduce dependence on frame interval. Its `state.x/z` are **dimensionless normalized internal positions**, not meters of actual pile displacement.
- Server simulation ~**80ms**, COM update ~**240ms**, client visual update ~**80ms** within currentUpdateDistance ≤75; network updates ~**160ms** if values materially changed (per-vehicle dirty flags). Native shape samples near camera and fill-volume nodes determine geometry, with max 1500? **No fixed SWS water plane or wheel friction hook**.
- Physical shift `C.mass` uses native `getCenterOfMass` / `setCenterOfMass`, only for vehicles with actual dynamic `massComponent` linked to fillMassNode. Physical displacement component is clamped to **±0.15m lateral and ±0.28m longitudinal**, further reduced for dense/heavy, very long or almost full loads. This affects real trailer weight transfer/tipping but **does not dynamically model every grain particle as an independent rigidbody**. Payload distribution and actual axle forces are approximations.
- **Important scoped exclusion:** `data.visualOnly = true` for all nontrailer hoppers (combines/sprayers/mixers/straw blowers) and for **fifth-wheel/semitrailer joints**. Those units can animate their cargo but do **not** receive Cargo Physics' COM writer, which intentionally avoids excessive sway in large semitrailers. This limits user expectation of dramatic articulation physics: a covered hopper may not visibly animate while lid is closed.
- Static load retains shifted shape through small movements; big teleport/frame jump triggers transient reset so a teleported vehicle does not receive fictional acceleration. 0% option disables both visual/physical animation and attempts COM restoration. Per-save `cargoPhysics.xml` controls global 0–150% intensity in 25% increments; MP setting requires master/admin and server broadcasts updates to clients.

## 3. Source-executed Lua tests (NOT game acceptance)

Loaded **unchanged user ZIP** modules `CargoMotion.lua`, `CargoPhysics.lua` in `texlua` with limited GIANTS-shaped test globals:

1. 8×80ms at normalized 1.2m/s² inertial load and the in-game-selectable 75% intensity: representative **canola mobility 1.40 `x=-0.6610`** vs stone **0.42 `x=-0.1983`**. Both are dimensionless internal offsets, consistent with source material response. At 100%+ strong impact and long duration both may reach range clamp; no absolute real grain speed measured.
2. At 150% and 0.2s under stronger acceleration, simulated shift `x=-0.7407`. Changing to setting **0% resets x/z to zero**.
3. Mock bulk cargo: **20,000 L at massPerLiter 0.00075 t/L = 15 t**, capacity 25,000 L, dynamic component mass 18 t, 0.8/0.6 normalized x/z. `C.mass` with identity mock geometry/transform writes **+0.0853m x, +0.1213m z**. `C.restore` returns offsets to exactly zero, two calls; this is a positive owner-restoration control-flow test, not proof of real truck balance or unit assumptions for every mod.
4. No static source calls to native fill unit decrement or terrain pile creation: Cargo does not simulate spills. The fillPlaneAdd numerical transfer's plus/minus bookkeeping sums zero; an **actual filled trailer game test** is needed to ensure no native tessellation/clipping/liter variation.

## 4. Real stack risks

### CARGO-01 HIGH relative to user physics stack — COM actuator ownership vs MR/RMS/RE and LoadSpill

Cargo alters **physical center of mass** on some trailers, unlike LoadSpill. Other physics providers can change body COM, suspension reaction, hitch load and drivetrain contact. Cargo tracks the COM it last wrote and restores **only if current COM matches the recorded result**, to avoid accidentally undoing a third party's later write. If another COM modifier changes the same node between Cargo updates, its previously applied offset might not be cleanly handed back, while a new offset is added to the foreign result. This is a source-visible **ownership coordination limitation**, not a measured drift bug. The user's prior Realistic Physics audits explicitly warned against stacked global COM/suspension owners. MR may change vehicle load baseline; no need to invent an RC global COM recovery patch based only on this source.

**LoadSpill interaction:** an actual Cargo COM shift may make a loaded trailer roll earlier/later, changing *when* LoadSpill's tilt/spill event triggers. Both handle payload but **different life-cycle phases**. On sudden rollover/liter removal, Cargo's client fill sculpt and physical mass offset should settle promptly, without scene visual ghosting or extra loss. These are specific A/B targets.

### CARGO-02 MEDIUM — cosmetic and physical effect vary by equipment

Animation needs a valid native `FillVolume`, sampled center and a bulk-like material. Registered specialization doesn't guarantee every tanker, modded flatbed, pallet, container or closed hopper shows physical motion. COM offset requires dynamic mass component and **excludes fifth-wheel semitrailers and nontrailer hoppers**; some show visual motion only. Liquids without recognized surface-angle metadata aren't a hydraulic slosh solver. No cargo straps, load tie-down, wheel-slip solver, material spill, terrain pile, fertilizer, or physical road damage is implemented.

### CARGO-03 MEDIUM — client/server and performance

Server-only motion/COM controls and read-only client visual sampling, per-vehicle per-unit stream plus shape probes. It attempts bounded visual distance and interval. On maps with many moving bulk vehicles and fill volumes, operations can create visual-work or network demand; 27 translations do not prove networking. API uses specialized GIANTS load lifecycle but there is no game/MP/JIP benchmark. Need test cover open/closed, multi-fillUnit, save/reload and trailer buy/sell.

### CARGO-04 LOW/MEDIUM — setting 0% and owner handback

Server master-only strength slider has exact range **0,25,50,75,100,125,150**, default **100**. 0% restores COM and resets dynamics. A/B primary profile at 50–75% to make trailer balance modest and identify roll/spill differences. Do not report an experimentally determined physically correct tuning value from source alone; 50–75% is conservative *test choice*, not author calibration.

### CARGO-05 low direct overlap with terrain and harvest

No native wheel contact, tire/soil, MR motor torque, RE Terrain height writer, PTO consumer or FillUnit crop loss scaling. Animated grain in a combine hopper is **visual-only**, and should not be conflated with RH's *real intake loss* or RMS's mechanical threshing wear. No Mud 1.4 water subsystem, cargo moisture or nitrogen updates. **No RC/RE runtime integration needed.**

## 5. Best decision and short acceptance sequence

**Recommendation: Cargo Physics is a complementary optional mod, not a replacement for RealPhysics LoadSpill.** Keep LoadSpill as the **single actual spill/tilt-unloading owner** if it is working in the save. Trial Cargo Physics with LoadSpill on a cloned save. Never add another independent mass spill writer to the same trailer without identifying a single owner; avoid mixing a second dynamic COM writer such as RP with Cargo unless instrumented and explicitly handed off.

A/B test (identical trailer, 50–75% Cargo, LoadSpill on for every run):
1. **No overturn:** wheat/canola, 50% and 85% fill, braking, accelerating, sloped corner, pothole; record visible pile motion, actual mass readout, trailer tilt/axle support and refill/parking stability.
2. **Overturn at controlled safe in-game speed:** same slope with Cargo ON/OFF; confirm LoadSpill spills once, physically placed pile and missing/lost liters tally, no negative tank level or extra spill from Cargo.
3. **Tipping/discharge:** raise trailer 25/50/100% with both active; compare LoadSpill's *dynamic unload speed and area* versus Cargo visual grain redistribution. No unexpected premature discharge.
4. **Semitrailer and combine hopper:** expect **visual-only** Cargo physics (when exposed); ensure same-load MR/RMS handling is not incorrectly attributed to this mod.
5. **0% toggle and save/reload:** centered COM restored, no ghost heap or extra 3D shape; check <75m visual render and MP late join only if user needs multiplayer.

These tests are **much smaller** than a whole RE terrain regression, and no need to re-enable MapFlood or RutFlow. If load telemetry or rollover changes unacceptably, disable Cargo alone; keep validated LoadSpill.

**Repository action:** RE docs-only audit, no RC/RE source modification, no version gate, no build, no merge. The current task deliberately **does not yet investigate Mud/Wheel Replacement/latest logs** because user requested both audits first.
