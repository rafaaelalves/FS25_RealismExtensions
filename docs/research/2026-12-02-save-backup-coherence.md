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
| Both files absent | NO_PREVIOUS_STATE; warn once, start empty observation, do not reconstruct or claim earlier ruts; next successful save can establish a new pair |

Pair ID is deterministic content fingerprint of both exported snapshots, not a cryptographic digest, engine transaction or external generation registry. XML field is additive to v2/v5; no automatic rollback, file deletion or overwriting mixed copies. Same data can share ID. It does not verify every byte after serialization or authenticate contents. No persistent agricultural credit yet. Need verify actual GIANTS backup inclusion, save callback ordering and precision in real game, then design paired native/RE witness and bounded repair policy. Preserve user ability to play; no additional repeated agricultural roundtrip needed. Current working experimental SHADOW profile stays non-autonomous. Tests use mocked XML and real journal/history; not proof of GIANTS backup behavior.

## Missing-state follow-up

User's actual procedure is ZIP entire savegame2, delete current folder, extract older copy. Terrain XMLs are per-save via missionInfo.savegameDirectory; no search or copy from modSettings, other slots or later backups. NO_PREVIOUS_STATE is not an error classification or proof of fresh career. Log boot assessment always; localized nonblocking INFO notification on local HUD when available, with log fallback on dedicated server. Legacy incomplete distinct from bound conflict. Current SHADOW profile stays non-writing except explicit disposable trials; other profiles set nativeDamageQuarantined for the current mission on absence/incomplete/conflict. This is not a universal future production admission policy. A next successful save may create a coherent new baseline from observations, not recover previous history. README includes EN/PT-BR instructions. Experimental console saveState distinguishes boot state and current disk header state; neither proves actual native height match. Missing both still fundamentally ambiguous. No new native writer; no automatic terrain reset or migration from outside folder. UI timing, actual GIANTS save/backup inclusion still require game validation.

## REPAIR2: actual payload verification

Paired saves now encode numeric values as canonical 17-digit decimal strings and hash the normalized serialized payload of both files, including all sampled history surface heights, geometry heights, ownership/fence flags, counts and manifest, plus map ID. The pair is parsed and re-fingerprinted after writing and on load. Header equality alone no longer proves integrity for REPAIR2. Older REPAIR1 and unbound XML retain legacy readers; they are upgraded on a successful paired save. Standalone legacy APIs remain old-format and cannot update either member of a paired save. Same-state backups can share an ID; no monotonic timestamp. Still a non-cryptographic mismatch detector, not an atomic GIANTS transaction or a whole-heightmap checksum. Full parse at inspection can add save/load cost; profile before release. Native checks, absent-state policy, and no production writer admission remain unchanged.
