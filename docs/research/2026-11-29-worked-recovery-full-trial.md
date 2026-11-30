# Full disposable agricultural MAIN recovery trial

Do not repeat the successful partial-only trial #1880. This is a new opt-in test of residual credit transfer, real new pass evidence and exact terminal restoration. Use disposable clone of original save, never save during this test. FS25 1.25.1.0, known Sao Carlos q. SHADOW + TerrainDeformation + TerrainRecovery + TerrainCausalRecovery + controlled trial enabled. No other native terrain writers. Fresh 7x7 reference on foot on a workable field, no old journal observations and loaded contacts clear. No earlier absolute experiment in same session.

```
reTerrainTrial probe
reTerrainTrial status
reGeoMark
reGeoSnap beforeAbsolute
reTerrainTrial absoluteCheck
reTerrainTrial workedStartFull 0.0038910505836576 COPY
```

Require WORKED START READY and WORKED FULL START. Two equal verified DOWN (~7.782mm). Ten minutes mission clock total. Do not re-mark. Cultivate across marked center, raise implement and move all wheels >5m away, wait for pass to close. Prefer same tool as successful #1880 (65% profile). Run:

```
reTerrainTrial workedStatus
```

Require WORKED FULL STATUS state=OBSERVING ups=0 ready=true. Then:

```
reTerrainTrial workedApply COPY
reGeoSnap afterWorkedPartial
```

Require WORKED FULL PARTIAL matched=true calls=3, remainingDepthM~0.003891, retainedCreditM~0.001167 for full 65% coverage. No automatic second UP. At least one fresh completed pass after the partial UP is mandatory. With 65% full coverage, expect two further passes: after first ~0.00369644 credit (95% residual), after second full measured residual. Check workedStatus after each; do not force credit. When FULL STATUS ups=1 ready=true (measuredTerminal=true if residual below nominal), all contacts clear:

```
reTerrainTrial workedApply COPY
reGeoSnap afterWorkedFull
```

Require WORKED FULL RESULT matched=true calls=4 down=2 up=2 remainingDepthM=0 remainingCreditM=0 ORIGINAL_HALO_EXACT. Independent snap relative to beforeAbsolute should show no meaningful height change. WAIT_CLEAR_CONTACTS or insufficient credit are pre-attempt refusals; resolve normally. Any FAILED or unexpected write stops experiment, no retry. Quit without save, send both logs. Not a persistence, fine mesh, collision or production test; same conservative native submission guards may reject otherwise legitimate work. The old workedStart remains partial-only.
