# Save backup coherence — requirements and first implementation (2026-12-02)

Owner requirement: a restored backup must not be treated as a fresh world or a newer save. A consistent older snapshot is legitimate. No external monotonically increasing save ID, no absolute folder identity, no automatic terrain rewriting during load. Prefer continued gameplay with RE geometry authority disabled over corrupting the save.

| Scenario | Policy |
|---|---|
| Complete older backup, both bound RE files included | accept their common pair ID, still validate native heights, map, unit, manifest and provenance |
| History newer than journal, or reverse | refuse both imports, quarantine MAIN, retain existing sidecars |
| One bound member missing | same refusal; no invented journal |
| Both unbound old-format files | existing migration/native checks; pairing not proven |
| Both RE files coherent but GIANTS heightmap different | existing native readback downgrade/rejection; pairing does not prove engine coherence |
| Pending/quarantined geometry at save | do not advance history alone |
| Second XML save interrupted | may leave mixed pair; refuse next load/save, not atomic |
| Both files absent | cannot distinguish truly new save from backup omitting both; unresolved, no claim of detection |

Pair ID is deterministic content fingerprint of both exported snapshots, not a cryptographic digest, engine transaction or external generation registry. XML field is additive to v2/v5; no automatic rollback, file deletion or overwriting mixed copies. Same data can share ID. It does not verify every byte after serialization or authenticate contents. No persistent agricultural credit yet. Need verify actual GIANTS backup inclusion, save callback ordering and precision in real game, then design paired native/RE witness and bounded repair policy. Preserve user ability to play; no additional repeated agricultural roundtrip needed. Current working experimental SHADOW profile stays non-autonomous. Tests use mocked XML and real journal/history; not proof of GIANTS backup behavior.
