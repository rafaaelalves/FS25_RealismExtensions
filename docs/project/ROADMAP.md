# Roadmap

The roadmap is intentionally capability-driven, not version-date driven.

Current terrain execution priorities and evidence are maintained in [TERRAIN_RESUME.md](TERRAIN_RESUME.md) and [CURRENT_HANDOFF.md](CURRENT_HANDOFF.md). As of 2026-12-03, automatic private agricultural recovery is CI-approved, awaiting live validation; no production writer enabled. Do not treat the original progression below as a list of completed milestones.

## 0.0.x — Foundation and research

- establish repository/CI/contracts;
- audit candidate mods;
- define normalized RC→Extensions state;
- research GIANTS terrain deformation and runtime budgets;
- build diagnostics/harnesses.

## 0.1.x — Terrain deformation prototype

Goal: produce believable geometric consequences from authoritative wheel/ground state without changing traction or sink physics.

Progression:
1. player tractor, one supported terrain, longitudinal slip;
2. tire-width/load-aware rut geometry;
3. local wetness and freeze/thaw response;
4. lateral scrub;
5. repeated-pass accumulation with bounded depth;
6. implement wheels;
7. GIANTS AI and Courseplay;
8. assess removal of True AI Tracks from the stack.

## Terrain roadmap — revised checkpoint, 2026-12-03

This capability ordering is a proposed development priority, not a release promise or percentage-complete estimate. Read the evidence matrix in TERRAIN_RESUME. Production remains disabled (main TerrainDeformation=false; experimental branch SHADOW, explicit trials only). Main PTOControl=true verified separately, no new PTO acceptance here.

| Stage | Current evidence | Exit criteria |
|---|---|---|
| T0 — Foundation/model | RC StateContract, ordinary pneumatic footprint, surface classification, slip/sink/wetness response, virtual demand and legacy live baseline | Reuse, re-audit assumptions against final actuator; never equate model demand to verified deformation |
| T1 — MAIN native contract | live exact one/adjacent vertex transactions, exact staged persistence, independent ray convergence | Preserve passed evidence; no routine repetitions |
| T2 — Private agricultural lifecycle | immediate two-DOWN/two-UP full closure live; full settled automatic cycle and HUD CI #1932 PASS | Next live workedAuto: 4 native calls, 4 settled confirmations, real pass credit, fresh pass, all49 exact original, zero debt/credit |
| T3 — Wheel/fine contract (parallel critical path) | manual fine scan inconclusive, auto targeting CI PASS | same-wheel contact and before/after differential ray evidence; establish what actual native fine surface can be observed/controlled, avoid unsupported claims |
| T4 — Real demand admission | shadow planner, >=75% broad coverage screen, shape/reconciliation, private candidates | bounded regional scheduler, actual wheel target provenance/quantum, clear contacts/exclusivity, per-region conflict and no duplicate ownership; pilot broad-only disposable region, no synthetic demand |
| T5 — Recovery in real gameplay | tool profiles, real pass accounting, exact private recovery | live ownership/paid epoch and remaining credit continuity, regional queues, proportionate passes and no spurious flattening; save/reload and interruption of real partially recovered terrain |
| T6 — Playable experimental release | not achieved | representative dry/wet/frozen fields and dirt, load/slip/width and speed invariance, clipping/crista/overdepth, performance and long-session save reliability, no incompatible writers, rollback/backup instructions; reconcile product PR |
| T7 — Expanded parity and optional recovery | earlier foundations, incomplete | AI/Courseplay/implement wheels, dual/twins/tracks, maintenance, natural recovery; separately bounded inferred worked-area regrading of unknown holes using robust reference and natural slope/ditch masks; retire True AI Tracks only when parity proven |

T2/T3 are next, not a requirement to re-run earlier native/persistence experiments. T4 is the major gap between current research and real traffic deformation. If ray/fine contract remains unavailable, preserve native narrow-wheel behavior; consider a scoped hybrid first release only with explicit limitations and no coarse MAIN substitution. The desired 10–12cm rut scale is a later calibrated design objective, not a verified safe fine or MAIN command. A playable candidate should be evaluated by meaningful field work and extended driving, not an endless series of isolated microbenchmarks. T6 must not be advertised as final completion if T7 remains. Exact release scope and ordering subject to owner review.

### Delivery priority update (2026-12-04)

T2 preparation now live PASS, automatic UP remains pending. User explicitly wants a playable module instead of repeated isolated tests; prioritize T4/T5 in parallel, consolidate remaining live acceptance, no repeated primitive/lag/persistence/preparation tests. Scope a first playable release around safely supported terrain regions, preserving native narrow ruts where fine authority is unproven; optional later expansion not a hidden completion requirement. See TERRAIN_RESUME delivery-priority update. This is a planning decision, not production write approval.

## 0.2.x — Crop/vegetation interaction candidate

Research before commitment:
- speed/load/footprint damage;
- wetness sensitivity;
- steering/lateral scrub;
- off-field grass/meadow interaction;
- possible functional absorption of CropDestructionAnywhere.

## 0.3.x — Surface contamination candidate

Research target:
- replace RealDirtColor's current-target color model with persistent per-wheel/body material contamination;
- use Mud/RC authoritative contact state where available;
- preserve GIANTS Washable dirt amount as a separate quantity;
- save/network persistent contamination;
- retain existing `dirtColor` shaders as the first presentation backend.

## Drivetrain improvement research

Parallel research, not a separate physics owner:
- enrich RMS AUTO/lock decision semantics using the audited Realistic 4x4 requirements;
- pursue an RMS public/provider boundary rather than another `updateDifferential` writer;
- keep CTIS/tyre pressure as a separate future capability.

## Later candidates

- richer surface contamination visuals beyond `dirtColor`;
- furrow interaction;
- visual-effect consolidation;
- unified state-driven HUD.

These are candidates, not promises. Every module must justify ownership and maintenance cost.
