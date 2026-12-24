# RE TESTE 0.0.1.6 • 24/12/2026

[Prévia de uma marca de roda](../testing/2026-12-24-previa-malha-fina.md) · [Versões e cuidados com a carreira](../../README.md) · [Retorno à faixa e limites da camada fina](../testing/2026-12-24-retorno-malha-fina.md) · [Arado com rolo e diagonais](../testing/2026-12-24-arado-rolo-diagonal.md)

A prévia manual repõe temporariamente os valores de uma marca e verifica a reversão. A simulação cobriu quatro passagens dos registros. A aparência e a resposta da roda seguem sem comprovação no jogo. A reposição automática permanece bloqueada. Use apenas a cópia descartável e saia sem salvar.

## Histórico técnico anterior

# Project status

Updated: 2026-12-04

## Current experimental terrain branch (2026-12-03)

For current development, see [TERRAIN_RESUME.md](TERRAIN_RESUME.md) and [CURRENT_HANDOFF.md](CURRENT_HANDOFF.md). CI #1932 passes on the private automatic agricultural cycle including EN/PT-BR notifications and tightened admission; first live workedAuto refused fresh halo, second passed both settled DOWNs but was interrupted by a successful GIANTS save before any UP; restore intact pretest backup or discard copy. [Second session evidence](../research/2026-12-04-settled-preparation-save-interruption.md); fineAuto targeting and completion now live verified, with no sampled change under frozen classification. See [live evidence](../research/2026-12-04-fine-contact-and-worked-admission.md). MAIN single/adjacent edits, exact agricultural closure, staged persistence and independent ray convergence were validated live in earlier builds. Production MAIN writer stays disabled; fine access and live credit/ownership remain release blockers. Sections below describe historical main/PTO checkpoint, not the current experimental branch defaults. Main Config.lua separately verified TerrainDeformation=false and PTOControl=true. See ROADMAP revised T0–T7 stages and the [next live runbook](../research/2026-12-03-live-acceptance-runbook.md).

## Native PTO consolidation checkpoint (2026-10-09)

- Draft PR #33 selectively ports the native PTO feature onto main without importing experimental terrain or recovery code.
- Main-based companion bridge is RC draft PR #16; both consolidated branches passed Lua/XML/harness/ZIP CI gates.
- PTOController/HUD/manual governor are included; PTOControl is enabled on this candidate branch only.
- Runtime evidence: non-PTO cultivator classification, 540-RPM VariPack, 1000-RPM Heizohack, operator selector/interlock, MR+RE/RMS+RE bridges and 273 detailed MRPTO causality samples have been observed with the paired October 9 builds. Outstanding release gates: AI-powered implement in game, save/reload of nondefault mode and throttle, and final smoke of the terrain-disabled build. CI alone cannot satisfy these gates.
- RE #34 merged into `main` at `cbb9a941`: terrain is disabled by default and specialization registration is inert. This PTO candidate preserves `PTOControl=true`, `TerrainDeformation=false` and RC StateContract 2/2; dedicated harness guards the defaults.
- Canonical experimental terrain branch remains `feat/terrain-recovery` and is not merged as part of PTO.
- Sections below retain earlier terrain-baseline history.

## Current release line

- Version: `0.0.1.0`
- Phase: TerrainDeformation baseline integrated; completion work reopened
- Production terrain default: TerrainDeformation disabled, verbose and performance diagnostics disabled; this candidate explicitly enables PTOControl only.
- Safety gate: disabled TerrainDeformation does not register its vehicle specialization or wrap `TypeManager.validateTypes`; development terrain branches intentionally opt in.
- TerrainDeformation: integrated into `main` via PR #24, runtime-validated as a baseline, **not yet complete**

## Baseline validated

- StateContract v2 / RC normalized state path.
- Pressure-driven pneumatic FootprintModel for ordinary wheel contexts.
- TerrainResponseModel with bounded pressure/wetness/slip/sink response and authoritative sink anchoring.
- Event-driven TerrainDeformation engine with stationary wheelspin, spatial history, coalesced native jobs and server-only writes.
- Savegame response-history persistence with geometry-consistency guard.
- SurfaceResponse v6 field/dirt/gravel/hard classification.
- Captured runtime session:
  - FIELD_SOFT / FIELD / FIELD_FIRM deformation;
  - DIRT_COMPACTED and HARD blocked under ordinary conditions;
  - DIRT_WET gated by wetness/slip;
  - 37,986 accepted brushes, 36,798 submitted, 5,056 GIANTS jobs, 0 failed jobs;
  - 244.519 m3 callback-confirmed displaced volume;
  - stationary wheelspin active;
  - 12,483 history cells restored after reload;
  - RC speed/slip state reuse validated.

## TerrainDeformation completion blockers

- Remove the current low-speed/update-cadence rutting bias.
- Validate single vs dual/twin footprint/load/pressure behavior.
- Implement grouped crawler/track support; current FootprintModel intentionally rejects crawlers.
- Validate player, GIANTS AI, Courseplay and wheeled implements with True AI Tracks disabled.
- Resolve True AI Tracks native visual-track permission vs physical-deformation ownership before retirement.
- Re-run the terrain capability against audited FarmKit / True AI Tracks / MudSystemPhysics / SoilCompaction / Reifen / RC precedents before closure.
- Keep performance/persistence stability after these changes.

## Project rule reinforced

RE is capability-driven and audit-driven. External-source audits must be actively cross-checked against implementation before a module is declared complete. The project goal is not merely to add missing effects, but to recover selected FarmKit functionality and selectively absorb/improve external-mod capabilities with clearer ownership, richer behavior and less redundant computation.

## Not current ownership goals

- replacing MR drivetrain/traction;
- replacing Mud sink/stuck/resistance;
- replacing RMS mechanical ownership;
- replacing SoilCompaction agronomic compaction;
- reproducing MoistureSystem.
