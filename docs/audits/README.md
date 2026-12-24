# Audit workspace

One subdirectory per audited external mod.

Minimum audit record:
- exact mod name/version/hash or source commit;
- source availability/license/governance;
- hooks/overwrites/listeners;
- state read/writes;
- overlap with target stack;
- unique phenomena worth retaining;
- performance architecture;
- UI/input footprint;
- multiplayer/persistence behavior;
- recommendation: KEEP, INTEGRATE, FUNCTIONALLY REPLACE, ABSORB, or DO NOT USE.

Never infer an absorption decision from feature similarity alone.

## Candidate mod triage — 2026-12-16

- [Alive Terrain 1.0.0.0](alive-terrain/2026-12-16-alive-terrain-1000.md) — study; do not install beside current owners.
- [New Foliage 0.3.0.0](new-foliage/2026-12-16-new-foliage-0300.md) — optional map/content expansion, disposable save first.
- [Manual Coupling 1.0.0.0](manual-coupling/2026-12-16-manual-coupling-1000.md) — third mutually exclusive coupling stack, not recommended.

## Candidate mod triage — 2026-12-17

- [Alive Terrain 1.0.0.0 (same-version update)](alive-terrain/2026-12-17-alive-terrain-1000-same-version-update.md) — independent recovery/winch study; terrain unchanged.
- [ProMechanic 1.0.0.0](pro-mechanic/2026-12-17-pro-mechanic-1000.md) — study physical workshop; do not install alongside RMS/MR/WR/Reifen/Mud owners.

## Candidate mod triage — 2026-12-18

- [RealClutch 1.0.0.0](realclutch/2026-12-18-realclutch-1000.md) — isolated test candidate; prove RC/MR/RMS governor composition before adoption.
- [Manual Coupling 1.0.0.0 (same-version update)](manual-coupling/2026-12-18-manual-coupling-1000-same-version-update.md) — reopen independent alternative C evaluation; previous PTO toggle defect fixed, remaining state/MP/braking gates; not a companion to A/B.
- [JDA ADS + ProMechanic bridge 1.0.0.0](ads-pm-bridge/2026-12-18-ads-pm-bridge-1000.md) — architecture study; keep RMS and previous ProMechanic decision, no wheel lifecycle fix. ADS dev API cross-check only, exact ADS release ZIP not verified.
- [Reproducible source-stub fixtures](2026-12-18-candidate-source-fixtures.md) — 3 supplied archives, no engine/runtime certification.
- [Manual Coupling resubmission (2)](manual-coupling/2026-12-18-manual-coupling-1000-same-version-update.md#re-submission-verification--2026-12-18) — byte-identical to (1); assessment unchanged.
- [Tagesfinanzen 1.0.0.0](tagesfinanzen/2026-12-18-tagesfinanzen-1000.md) — KEEP candidate, recommend copied-save SP trial; read-only financial ledger, German/euro presentation and farm-ID lifecycle caveat; no RC/RE patch.

## Candidate mod triage — 2026-12-19

- [Manual Coupling 1.2.0.0](manual-coupling/2026-12-19-manual-coupling-1200.md) — SP persistence and AI improvements; remaining native-connection, brakes and MP gates; alternative C only.

## Candidate mod triage — 2026-12-22

- [Manual Coupling 1.2.1.0](manual-coupling/2026-12-22-manual-coupling-1210.md) — partial-hose MP and persistence improved; no-port false success and socket convergence/authority remain; alternative C only, not a companion to A/B.
- [Alive Terrain 1.4.0.0](alive-terrain/2026-12-22-alive-terrain-1400.md) — high-value RE terrain study, actual height readback and restore protection improved; MAIN vs FINE distinction, native reload persistence not proven, no extra owner in stack.
- [Real Strain 1.1.0.0 (Gerçek Hayat)](real-strain/2026-12-22-real-strain-1100.md) — reject active stack, selectively learn moisture smoothing, differentiated wheels and caching; confirmed unload radius recovery bug.
- [Reproducible source fixtures](2026-12-22-candidate-source-fixtures.lua) — all nine checks passed with Lua 5.3 stubs. Extract supplied exact archives into mc-new, alive-new, gercek-new, then run this fixture from their parent directory. No vendor sources/assets included, no game/MP/performance certification.
- RC 0.2.0.17 candidate unchanged; no newly accepted coexistence contract, no new RC/RE runtime, build or version bump. RE terrain follow-up priorities and test design in Alive Terrain audit.

## Candidate mod triage — 2026-12-22, second batch

- [Alive Terrain 1.5.1.0](alive-terrain/2026-12-22-alive-terrain-1510.md) — supersedes 1.4.0.0 disposition; removed rendered rut water, compact history, new tire wear and automated rescue. More ownership overlap; valuable ideas, no fix for RE fine-height reload.
- [New Foliage 0.4.0.0](new-foliage/2026-12-22-new-foliage-0400.md) — OPTIONAL content: hemp and products/swath/bale, UTF-8 path roundtrip, capacity report; partial registration rollback still absent. RH 1.6.5.4 knows hemp.
- [Field Health 1.6.0.0](field-health/2026-12-22-field-health-1600.md) — priority KEEP candidate for distinct diseases/pests, rotation and spatial crop loss; trial on copied save, PF/AI/access boundaries and save integrity require live evidence.
- [Echter Schnee 1.0.0.2](echter-schnee/2026-12-22-echter-schnee-1002.md) — conditional KEEP candidate for actual winter; visual wheel overlap, native salt memory, explicit RWP soil water writer. Mud 1.4.6 wheel tint yields to snow, composition not certified. No benefit assumed on snowless maps.
- [Fruits v1.5 bundle](fruits/2026-12-22-fruits-v15.md) — four SP-only mods; optional independent horticulture, separate placeable crops/workers; dependencies and hashes documented. Do not install outer ZIP. Cross-check spray types with Field Health, fill/type slots with New Foliage, native loose harvest/crew fees with actual game economics.
- [Source fixtures](2026-12-22-second-batch-source-fixtures.lua) — seven isolated fixture groups pass. Extract archives into alive, field, snow, foliage and fruits/<inner ZIP basename>; run Lua 5.3 fixture in their parent. CRC verified across 5 outer + 4 inner ZIPs, 77 vendor Lua and 225 vendor XML parsed; no vendor source/assets redistributed, no engine/MP/performance certification.
- Stack order of evaluation: Field Health first; Echter Schnee only where snow matters and RWP/Mud provider composition can be verified; New Foliage if additional crop content is desired; Fruits separate scenario; Alive Terrain research only. No new accepted conflict needing RC patch. RC 0.2.0.17 candidate PR #66 and RE main unchanged. Keep RE terrain persistence validation isolated.

## Candidate mod triage — 2026-12-24

- [Alive Terrain 1.10.0.0](alive-terrain/2026-12-24-alive-terrain-11000.md) — regular stack still rejected; now priority research for native terrainDisplacement persistence. Actual source fixture proved exact stub bit copy and reproduced equal-sum blind spot. Current regional RE trial remains independent. No runtime changes.
