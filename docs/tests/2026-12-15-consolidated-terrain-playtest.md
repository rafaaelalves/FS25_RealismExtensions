# Consolidated copied-save terrain acceptance — 15 December 2026

This candidate consolidates the changes since the last live-tested #2120. It is not production-ready. Use the exact CI-green commit/build, on a separate disposable copy of the entire career folder. Do not change RC, PTO, map or mod stack for this first comparison. Keep the original save untouched. Disable autosave manually during the validation so the planned save is identifiable.

## One normal gameplay session and one reload

1. Load the copy, wait for journal ready and read-only FINE discovery. On an owned field in a controlled vehicle, run `reTerrainTrial careerPlaytestStrong 0.0038910505836576 COPY` once (the quantum is the already calibrated map value, not universal). `reTerrainTrial validation` prints the baseline. No command concatenation. If scope is not ready, drive onto the owned parcel; authorization polls without writing outside its guards.
2. Work normally in wet/unfrozen soil. Drive a repeated wheel route, leaving the contact area clear long enough for native settlement. Include broad-supported and narrow tracks. Observe visible shape, wheel contact, ridge/clipping, FPS relative to comparable ordinary gameplay. If no new MAIN steps are counted, record the gate via `reTerrainTrial careerStatus`; do not manufacture support or change the quantum.
3. Cultivate only part of the tracked area, leaving a recognizable untreated strip. Observe recovered and untouched areas. Lift the implement and drive away from the rut, let work close and native lease settle. Run `reTerrainTrial validation` and record a screenshot if convenient. Save once when lease is idle / saveBoundary=CLEAN. Wait for Game saved successfully and the RE promoted pair report if the session rearms. Quit.
4. Reload that same copy. Before driving over or working the marked area, inspect both strips and run `reTerrainTrial validation`. Let incremental FINE comparison finish (RE FineRegional RELOAD). Compare paired IDs, certified MAIN debt, and FINE retained/changed counts; capture whether visible traces survived. If FINE witness reports initial candidates, do not activate the strong profile or cultivate before a separate optional isolated replay decision. A raw-code difference is not proof of physical depth or authorship.
5. If desired after baseline evidence, reassert continuous COPY and continue normal gameplay. Send the complete game logs and ModMixer logs from both sessions; no manual transcription required. Do not run the isolated FINE setter unless separately requested. If ambiguous native edit/quarantine, stop using the disposable copy for further writes.

## Acceptance gates

- No unexpected native attempts, ownership drift or quarantine; pair promoted and reloaded without conflict. Same owned original heights. MAIN DOWN/UP counters and paid/partial/completed proof counts consistent.
- Wet broad demand may reach 38.91mm (10q) on this map, narrow/majority remains bounded; not required if physical demand is insufficient. No severe crest, clipping, spontaneous sliding or unsupported shape.
- Partial tillage reduces only eligible worked MAIN references, leaves untreated strip intact. No stale wheel demand after reload. Retained FINE observations carried forward; lost raw values diagnosed but not automatically restored.
- Actual wheel contact and appearance, native FINE restore behavior and frame cost require live evidence. A quiet high-certainty witness may not be captured in one session; don't classify this as automatic native write proof.
- Do not promote or enable production by CI alone. Production profile remains separate, including explicit decision on FINE write feature. No assumption that visual decals are FINE or that a MAIN ray proves wheel contact.


## 17-Dec-2026 — build correction and actual RC baseline

The operator reports RC 0.2.0.15 installed. Keep it unchanged for the consolidated terrain comparison; RC PR66 has since advanced to 0.2.0.16 (RMS beta.5 arbitration), which is a separate live acceptance stream. The 0.2.0.15 source at dd2dc83a has provider API/wheel-context 2/2, supported by this RE branch; exact installed ZIP and active specialist versions still need the next boot log. Do not assume RMS beta.5 compatibility on 0.2.0.15. Keep stock WR, do not activate used-wheel transfer, and defer optional candidate mods (Alive Terrain, Manual Coupling, ProMechanic, New Foliage) until this test is complete. Preserve WWR as research only; MAIN/FINE separation remains necessary.

CI #2152/#2153 stopped at the PTO release gate because the explicit experimental channel was renamed without updating its two dependent harnesses. Correct their exact expected channel (production still requires nil and disabled terrain). All 101 top-level harnesses and Lua syntax passed locally with liblua 5.4 on the exact branch source and these two test edits; actual ZIP workflow and GIANTS live acceptance are separate gates. No runtime/config or production-main change in this correction.
