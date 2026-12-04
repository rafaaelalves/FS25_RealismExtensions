# Terrain research — restart checkpoint (2026-12-04)

This is a navigation and decision checkpoint, not a replacement for the chronological evidence in [CURRENT_HANDOFF.md](CURRENT_HANDOFF.md). Read both before changing terrain code. Recheck live GitHub head, CI and PR status; historical build IDs below are not promises that they remain latest.

## Branches and reproducibility

- RE: `rafaaelalves/FS25_RealismExtensions`, branch `feat/terrain-native-transaction-v1-2026-10-23`, product draft PR #64 targeting main (not mergeable at checkpoint), CI PR #86 targeting test baseline. Do not merge the CI PR or casually rebase/remove the product conflict. Latest verified functional head `8ccf19a29a5f58cca9bae2d96aeb12e75daa03c5`, [CI #1932](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/47217944512) passed all harnesses, XML/source declarations, ZIP verification and artifact upload. This is **automated** acceptance, not new in-game acceptance.
- RC: `rafaaelalves/FS25_RealismCompatibility`, PR #59 branch `feat/rms-beta3-compat-2026-11-28`, head observed `670f8a400f9d25af9b37915ef106f2fe858fa123`. Last RE live evidence used RC merge `95512a8039743e1434ce27a2f4c6d7b77c59e3d0`, run46322741602, not necessarily today's RC head. Do not change or update RC silently during terrain experiments. Consult its own current handoff and audit docs before RC work. Owner explicitly prefers compatibility/bridges over repairing upstream mods in RC; documented temporary RMS exception is not a precedent, remove when upstream allows.
- Last known stable experimental profile FS25 1.25.1.0, Estância São Carlos, savegame2, 194 distinct mod packages in staged tests, MR0.26.10.08/Mud1.4.2/RMS beta.3/RH1.6.5.1-Beta-2/TireWear1.2.2.70/Soil1.0/FarmKit1.0.0.3, RC and RE; keep comparable profile and verify actual loaded mods in each log. No blanket compatibility certification. Known independent ManualAttach exit error, Cutter ordering drift, CBI duplicate specialization, MR+Mud widthRadius pointer warning with telemetry still functioning. No recurring RMS_Utils.lua:980 spam on tested beta.3.
- Preserve full save backup (exit, ZIP whole savegameN, restore entire folder). Research COPY means disposable save; the command cannot verify backup isolation. Never save experimental physical modifications unless the specific runbook explicitly calls for persistence. Never delete sidecars/markers to bypass integrity.

## Evidence matrix (do not conflate these levels)

| Capability | Evidence / status | Remaining limitation |
| --- | --- | --- |
| Single MAIN DOWN/UP and adjacent two-vertex reverse | Live verified exact readback | Not fine wheel mesh |
| Agricultural two DOWN, partial UP, fresh passes, terminal UP | Live #1889, log(20261202-110736).txt, 4 calls, all49 original, measured debt and credit zero | Private ledger, no career ownership or persisted credit |
| Persistence DOWN and UP | Live run47008815247, logs 134640/142234/142457 Dec3, V3 witness exact 9/9 after distinct process restarts; REPAIR2 restored history1501/geometry938 | Not general persistent agricultural credit |
| Normal staged save source admission | Live #1913 log(20261203-161417).txt two normal saves MATCHED GIANTS_STAGING | Refusal-marker promotion not tested live; marker not archive |
| MAIN ray update lag | Same #1913 log, vertex376:363, measured .0038909912109375m, immediate stale, next observation22.675ms aligned, confirmed130.609ms, no save | Not fixed latency or loaded-wheel proof |
| Manual fine ray sampling | Same #1913, 81 unchanged points, zero accepted contacts, INCONCLUSIVE | No negative conclusion about fine access |
| Automatic fine targeting | Probe V6 CI #1915 PASS | Not live |
| Settled two-vertex private adapter | CI #1923 PASS | Not live |
| Full settled agricultural preparation and UP | CI #1927 PASS | Not live |
| Automatic private agricultural UP admission | CI #1929 PASS | Not live, not production autonomy |

## Design rules and ownership

Read [OWNERSHIP.md](OWNERSHIP.md), [ARCHITECTURE.md](ARCHITECTURE.md) and relevant audits. RE consumes MR drivetrain, MR/Mud traction, Mud sink/wetness/resistance, TireWear, SoilCompaction and RMS; do not recreate them. Native wheel deformation and MAIN geometry are distinct: logical history cells .2m, MAIN grid 1m on tested map, fine pitch .125m hypothesis only. Current MAIN footprint gate requires broad >=75% coverage; narrow normal wheels are typically fine-only, not authority to lower coarse MAIN. No demonstrated direct fine-cell read/write/persistence contract; arbitrary dense ray samples are not fine cells. Do not solve clipping by indiscriminately deepening/broadening MAIN or changing native wheel scale.

Key implementation: TerrainAbsoluteHeightPlanner / MainFootprintGate (read-only wheel targets/coverage/shape); GeometryJournal / QuantizedHeightBudget (verified provenance/paid depth); AbsoluteVertexCandidate / AbsoluteRecoveryCandidate (native single-quantum transactions); WorkedPatchShadow / PassTracker / WorkedRecoveryPlanner / Executor (real completed work, private credit and exact recovery); MainSettledSequence / MainSettledPatch (asynchronous ray confirmation); AbsoluteSetterCalibration (research adapters); TerrainPersistence / AbsolutePersistenceWitness (save provenance and separate experimental proof). Native step nominal .0038910505836576m vs measured .0038909912109375m, exact target and measured debit; no cumulative tolerance widening. Measured terminal continuation only after prior accounted partial recovery, never first UP. Three distinct ray samples spanning >=100ms + fresh recheck, residual/differential <=.1mm, repeat spread <=50um. No fixed 23ms delay. Failure/ambiguous setter: quarantine, stop, no retry, no refund, no rollback by assumption. Production stays SHADOW/no new automatic native MAIN writes. Normal game saves cannot be vetoed by research cancellation.

Save pairs REPAIR2 canonical decimal17 exact contents and same ID; V3 research witness separate, not career ownership. GIANTS tempsavegame sibling path permitted only same mission/map/info owner. Refusal marker blocks fresh-state interpretation, but cannot guarantee original files survive GIANTS promotion. Whole-folder backups. If pre-RE backup has neither sidecar, no ownership/old reference; do not invent historical debts. Future optional inferred worked-area regrading for unknown depressions is a separate mechanism requiring robust references/masks and preservation of natural terrain; do not silently reactivate old smoothing.

## Latest follow-up after CI #1929

Cal V10 adds optional localized HUD milestones for workedAuto, samples contact clearance on every distinct update while its 500ms window is active, requires exact waiting-phase halo and rejects hidden pass starts during preparation. CI #1932 PASS, ZIP artifact ID15780710166. Check latest head and CI, use only approved ZIP. No new live evidence yet; notices are optional, logs remain authoritative.

## Latest live evidence — second session 2026-12-04

[Full evidence](../research/2026-12-04-settled-preparation-save-interruption.md): same RE #1932, newer RC/Mud/WR/RH, third mission 202 mods. workedAuto admitted at295:332; two exact measured DOWNs settled151.013/143.904ms, READY depth7.782mm. Preparation live PASS; no accepted tillage/UP, frozen classification. Save callback interrupted; staged refusal marker written, GIANTS saved savegame2. **Restore complete pretest backup or discard copy, no marker deletion.** No promotion/reload proof. No immediate repeat: improve preflight/actual tillage admission diagnostics, then remaining automatic UP validation in disposable copy with autosave off. Earlier instructions below historical.

## Earlier live evidence (2026-12-04; superseded by second session above)

[Full analysis](../research/2026-12-04-fine-contact-and-worked-admission.md): correct #1932, fineAuto selection and completion live PASS, actual3 same-wheel contacts16.56–20.07mm below ray, all81 unchanged, frozen RE classification air -2.94C. Limited negative result; not proof against fine access. workedAuto refused at outer halo vertex377:390 before writes; no automatic cycle exercised. Next test ONLY workedAuto, same approved functional ZIP, fresh disposable site (suggest previous center313:390, confirm actual admission), preferably unfrozen, no AI/CP working, no save. Exact FRESH_HALO_REQUIRED refusal before arm does not consume one-shot; may relocate once without restarting, no deletion of journal. Future fine comparison when unfrozen/deformable, not repeat now. Older instructions below document original test plan, not current next test.

## Original live acceptance — no repeat of earlier passed experiments

Use green CI artifact, same modlist, fresh disposable copy, no save/restart. Detailed current [live acceptance runbook](../research/2026-12-03-live-acceptance-runbook.md) supersedes older command sequences. Roadmap T0–T7 in ROADMAP.md. Test `fineAuto` FIRST in a separate place, then `workedAuto 0.0038910505836576 COPY` after fine RESULT/abort. See [runbook](../research/2026-12-03-worked-settled-recovery.md) and [fine observation](../research/2026-12-03-fine-wheel-observation.md). Fine: arm on foot near tractor, straight <=7km/h within12m, no implement, keep moving clear; actual same-wheel contact required. Worked: on foot at field point, all vehicles clear, wait WORKED START READY, implement performs actual tillage over mark, lift and move entire combination clear (> guard radius and contact footprint), wait automatic UP confirmation before next pass (HUD partial/complete notices if available; logs authoritative). Subsequent real passes until final WORKED FULL RESULT matched=true / WORKED AUTO GATE COMPLETE. No manual UP, no repeated persistence/lag/old agricultural trials. If refusal/timeout, preserve log; do not keep trying same copy. Fine may remain inconclusive; no need to repeat blindly. Full runbook details evolve with code; recheck current head first.

## Priorities after acceptance

1. Validate automatic full private cycle and fine target/contact evidence; isolate genuine blockers, not endless tiny diagnostics.
2. For a playable release, design region-scoped admission from real broad footprint demand, bounded budgets and conflict guards, not synthetic console-only demand; evaluate workload/performance and loaded contact completeness. Preserve narrow rut ownership with native fine path until proven controllable. No career activation until real evidence and save/ownership contract complete.
3. Close production epoch/paid-credit continuity, AI/implement/player parity, dual/track, freeze/wetness and recovery of unknown holes only as distinct explicitly bounded features. Reconcile branch conflicts before release. Test practical gameplay over short controlled isolated tests where possible.
4. Owner wants to return to playing: consolidate future experiments; automate repeated commands by default, retain exact build/log/line evidence and distinguish CI vs live. Every functional commit must update CURRENT_HANDOFF and relevant research/runbook; keep this checkpoint current when milestones change. If context limit is near, open new chat from repository, not from assumptions or chat memory alone.

## Suggested new-chat instruction

"Abra o RE e RC no GitHub. Leia docs/project/TERRAIN_RESUME.md, CURRENT_HANDOFF.md, OWNERSHIP.md, e os documentos correspondentes do RC. Confira head/CI/PR antes de trabalhar. Continue da próxima etapa registrada, sem repetir testes aprovados e sem ativar escritas em carreira. Documente cada avanço e suas limitações no repositório."
