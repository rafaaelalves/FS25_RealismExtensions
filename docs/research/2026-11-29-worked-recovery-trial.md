# Disposable agricultural MAIN recovery trial

Use a disposable clone, not the career. Do not save at any point. FS25 1.25.1.0 / Estancia Sao Carlos known q only. SHADOW, TerrainDeformation, TerrainRecovery, TerrainCausalRecovery and controlled trial enabled. No other terrain writers. Start with a fresh unaltered field patch on foot, away from wheels and old journal observations (7x7). Choose reachable straight path of a cultivator or plow. Do not use a prior absolute trial in this Lua session.

```
reTerrainTrial probe
reTerrainTrial status
reGeoMark
reGeoSnap beforeAbsolute
reTerrainTrial absoluteCheck
reTerrainTrial workedStart 0.0038910505836576 COPY
```

Require WORKED START READY calls=2. Drive a cultivator across the marked vertex with real positive processed area and adequate coverage; continue straight beyond it, lift implement and stop safely away from the patch (all wheels at least ~5 m from marker), allow pass tracker idle closure. Do not re-mark (the trial remembers the original grid vertex). Within 5 minutes of mission clock:

```
reTerrainTrial workedStatus
```

Require state=OBSERVING steps>=1, actual WORKED PASS CREDIT. If insufficient, another genuine pass may contribute, or end the experiment and send logs; do not force credit. A native deformation submission anywhere or any 7x7 height drift aborts the private experiment; legitimate native work may trigger this conservative diagnostic restriction. No global engine lock or exact processed-pixel guarantee.

```
reTerrainTrial workedApply COPY
reGeoSnap afterWorked
```

Expected WORKED RESULT matched=true calls=3 down=2 up=1, residual approximately one measured quantum, actual raise ~3.891mm and remaining credit reported. This is intentional partial recovery, not complete repair. WAIT_CLEAR_CONTACTS may be resolved by moving away before the one-shot UP. Any FAILED result or physical attempt means stop, no retries. Quit without saving, send both logs. No claim of persistence, fine displacement, collision, automatic agricultural release. Separate staged persistence protocol remains pending.
