# Fixed-point MAIN collision lag, 2026-12-03

Prior live test established immediate ray lag in both directions and agreement by save callback (30.266s / 42.531s wall-clock upper observations). It did not measure ordinary gameplay convergence independently of save.

New bounded observer uses validated pre-write ray and exact measured MAIN witness, same 3x3 positions. Three repeats per point each scan; first eight distinct mission update ticks, then scheduled 250ms, 500ms, 1s, 2s, 4s, 8s, 15s, 30s, 45s, 60s. At most 32 scans; no backfill of skipped ticks. Agreement needs all nine valid, absolute ray-MAIN residual and differential movement error <=0.1mm, three consecutive agreeing distinct observations spanning at least 100ms. Invalid sample resets confirmation, unexpected MAIN/context/clock change invalidates. Logs last observed mismatch, first agreement of final streak and confirmation; times relative to immediate post-write scan, mission update clock, not precise physics update or wall clock. Timeout does not prove permanent mismatch. No ongoing monitoring after unload; one patch only. Never authorizes terrain edits, loaded wheel or fine displacement claims.

When next requested, use a fresh disposable copy, on foot, wheels clear, same modlist and map:
```
reTerrainTrial collisionLag 0.0038910505836576 COPY
```
Requires valid aligned pre-write ray; one DOWN only; automatically observes without saving or needing other commands. Leave game running unpaused, no activity at patch. Wait for RESULT (max60 advancing mission seconds); quit without saving and send logs. Optional collisionLagStatus read-only. No repeat of staged save experiment. Normal staged commands also collect optional lag evidence if used in future. This research command discards its in-memory witness; no save/UP authorization. Do not activate writer on career. Next steps investigate loaded wheel/native fine displacement and normal staging conflict safety; not a production settling gate yet.
