# Consolidated MAIN persistence and collision observation (2026-12-02)

Use one disposable copy of the original save. Goal: demonstrate exact persisted DOWN and UP, REPAIR2 XML actual engine serialization, and whether a terrain-filtered synchronous physics ray follows the physical MAIN changes. No repeated agricultural pass test. Two saves and two complete process restarts are necessary to distinguish persisted depression from an UP that only exists in RAM. Normal gameplay save remains untouched.

Prerequisites: green CI for this build, SHADOW research profile, no previous experimental witness in clone, fresh unowned patch, on foot and all wheels clear. Pause unrelated terrain activity. Use familiar Sao Carlos quantum 0.0038910505836576 only for the tested map. Do not use another map's q.

## Session 1

```
reTerrainTrial saveState
reTerrainTrial probe
reTerrainTrial status
reGeoMark
reGeoSnap beforeAbsolute
reTerrainTrial absoluteCheck
reTerrainTrial collisionMain beforeDown
reTerrainTrial absoluteStageDown 0.0038910505836576 COPY
reTerrainTrial collisionMain afterDown
reTerrainTrial absolutePersist COPY
```

Require ROUNDTRIP RESULT matched=true calls=1 phase=DOWN, STAGED WITNESS READY and successful explicit arm. Record exact native snapped center from ROUNDTRIP RESULT or MainRay. Manually save, check WITNESS SAVED and TerrainSavePair MATCHED. Quit game completely. If a ray is incomplete, preserve log; it is optional observation, not write authority. If physical/witness check fails stop, no save/retry.

## Session 2 (same clone)

```
reTerrainTrial saveState
reTerrainTrial absoluteVerify
reTerrainTrial probe
reGeoMark <exact center x> <exact center z>
reGeoSnap beforeAbsolute
reTerrainTrial absoluteCheck
reTerrainTrial collisionMain reloadedDown
reTerrainTrial absoluteStageUp 0.0038910505836576 COPY
reTerrainTrial collisionMain afterUp
reTerrainTrial absolutePersist COPY
```

Verify exactStage=true version=3 stage=RECOVERY_DOWN match=true maxDriftM=0 before UP. If not, stop. Require UP matched=true calls=1 and arm. Manually save, check witness and pair logs, quit completely.

## Session 3 (same clone)

```
reTerrainTrial saveState
reTerrainTrial absoluteVerify
reGeoMark <same exact center x> <same exact center z>
reTerrainTrial collisionMain reloadedUp
```

Require RECOVERY_UP match=true exactStage=true version=3 maxDriftM=0. Quit without saving. Retain all three game logs (and ModMixer logs if available); do not overwrite prior session log. Optionally inspect savegame folder for realismExtensionsTerrain.xml, realismExtensionsGeometryJournal.xml, realismExtensionsAbsolutePersistenceWitness.xml. No need to edit or manually mix files.

Ray assessment: compare center mainY/rayY at identical coordinates across labels. Compare differential deltaRay vs deltaMain, not only absolute offset. Require both directions and stable neighboring controls, stable repeat span and non-missing terrain hit. Approximate numerical comparison target <=0.1mm, provisional observation only. Ray might query a MAIN-based collider or exclude fine wheel displacement. Not proof of actual loaded-wheel geometry or visual clipping. Existing contact command can be used later during gameplay. No automatic acceptance of native writes. Ordinary RE pair may contain zero entries, since staged test uses a PRIVATE journal; do not claim persistence of owned career recovery or agricultural credit from empty pair.

Reference: https://gdn.giants-software.com/documentation_scripting_fs25.php?category=19&function=516&version=engine ; official FS25 synchronous raycastClosest; terrain mask usage in PlayerGroundState engine docs.
