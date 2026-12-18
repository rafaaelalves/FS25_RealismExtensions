# FS25 Realism Extensions

A modular Farming Simulator 25 project for realism phenomena that are **missing** from the target specialist stack.

RealismExtensions does not try to replace mature systems merely to reduce the mod count. It consumes authoritative state and adds or absorbs missing consequences only where ownership is genuinely missing.

## Current state

**Default behavior on `main`: foundation-only.** TerrainDeformation is
explicitly disabled by default, including verbose/performance diagnostics. The
registration bootstrap is inert while disabled: it does not wrap GIANTS
`TypeManager.validateTypes` or add a specialization to vehicle types. The
experimental `feat/terrain-recovery` branch enables its gameplay modules
intentionally for controlled tests; installing a ZIP built from `main` does
not activate the research feature.

**PTO candidate branch:** this branch opts into `PTOControl=true` while keeping
`TerrainDeformation=false` and disabling terrain diagnostics. PTO can be tested
without creating additional persistent ruts; the separate terrain research
branches retain their explicit opt-in settings.


Version `0.0.1.0` is an active development line.

`TerrainDeformation` has a validated wheel-based baseline in `main`, but the module is intentionally still open while low-speed invariance, dual/twin behavior, crawler support and AI/implement parity are completed.

Start here:
1. `docs/project/TERRAIN_RESUME.md` — concise terrain checkpoint, evidence, and next steps.
2. `docs/project/CURRENT_HANDOFF.md` — exact active development handoff.
3. `docs/project/PROJECT_STATUS.md` — current state and completion blockers.
4. `docs/project/OWNERSHIP.md` — normative phenomenon ownership.
5. `docs/project/ARCHITECTURE.md` — boundaries and module rules.
6. `docs/project/ROADMAP.md` — capability roadmap.

## Relationship with RealismCompatibility

```text
specialist realism mods
        |
        v
FS25_RealismCompatibility
  normalized state/provider
        |
        v
FS25_RealismExtensions
        |
        +--> TerrainDeformation
        +--> future CropInteraction
        +--> future SurfaceEffects
```

RealismCompatibility coordinates overlapping external mods. RealismExtensions owns missing or deliberately absorbed phenomena. Feature modules should reuse normalized authoritative state instead of independently reaching into MoreRealistic, MudSystemPhysics, Reifenverschleiss, RMS, SoilCompaction or Dynamic PTO internals.

## TerrainDeformation

The active terrain module targets one player/AI/implement deformation engine driven by authoritative:
- longitudinal and lateral slip;
- local wetness;
- sink depth;
- load/footprint;
- tire dimensions and pressure;
- surface state;
- freeze/thaw state.

The goal is to make terrain geometry respond to physics already produced by MR + Mud without creating a second traction/sink solver.

The module is also the candidate for functionally absorbing the relevant parts of True AI Tracks after parity is proven.

## Backing up and restoring saves / Backup de saves

The RE terrain history is **per save**, not in `modSettings`. With the terrain module enabled and a successful authoritative save, the following files live inside `savegameN`, alongside the GIANTS save data:

- `realismExtensionsTerrain.xml` — mechanical terrain history.
- `realismExtensionsGeometryJournal.xml` — MAIN geometry provenance and recovery fences (when enabled).

Exit the game, ZIP the **whole** savegame folder and keep it intact. To restore, replace the entire folder rather than merging XMLs from different dates. A complete older backup is valid. An older backup made before RE recorded any terrain state may contain neither XML; RE cannot distinguish that from a first installation. It starts new observation without reconstructing earlier ruts. The game terrain is not rewritten by loading RE history. Mixed paired files are refused; restore both from the same backup. Do not manually delete one to bypass the warning. Built-in GIANTS backup inclusion of extra mod files has not yet been verified. Experimental witness XML, if present, is research evidence, not normal terrain ownership. If `realismExtensionsTerrainSaveRefused.xml` exists, the previous staged save was refused; restore an intact whole-folder backup. The marker is a diagnostic, not a backup of lost XMLs.

**PT-BR:** saia do jogo, compacte a pasta `savegameN` inteira e, ao restaurar, substitua a pasta completa. Os dois XMLs do terreno do RE ficam dentro do save, não em `modSettings`. Um backup feito antes de o RE gravar esses arquivos não terá o histórico anterior. O RE avisa e inicia novo acompanhamento, sem tentar adivinhar ou reparar os sulcos antigos. Se os arquivos forem de gravações diferentes, restaure ambos do mesmo backup. O log registra o diagnóstico; no perfil experimental, `reTerrainTrial saveState` mostra a situação no carregamento e no disco. A notificação local não bloqueia a partida. O comportamento do backup automático da GIANTS ainda precisa ser confirmado.

## Clean-room policy

FarmKit and the other retained external sources are audited to identify useful phenomena, ownership boundaries and implementation precedents. Their code/assets are not copied into this project. Replacement behavior is independently designed and implemented.

See `docs/decisions/` and `docs/audits/` for decisions and source analyses that should survive future context loss.

## Development

CI runs automatically on:
- `main`;
- `feat/**`;
- `fix/**`;
- `perf/**`;
- `test/**`;
- `diag/**`;
- `chore/**`;
- `research/**`;
- pull requests that include non-documentation changes;
- manual `workflow_dispatch`.

Documentation-only changes under `docs/**` or Markdown-only commits are ignored by the automatic push/PR workflow, so they do not build or upload a mod ZIP. Mixed code + documentation commits still run the full CI.

Every successful run:
- runs all Lua harnesses;
- validates `modDesc.xml`;
- validates declared source files;
- builds `FS25_RealismExtensions.zip`;
- verifies the ZIP root;
- records a SHA-256 checksum;
- uploads a 30-day artifact named `FS25_RealismExtensions-<commit SHA>`.

### Updating an existing clone

To update `main`:

```bash
git fetch origin --prune
git switch main
git pull --ff-only origin main
```

To check out a test branch for the first time:

```bash
git fetch origin --prune
git switch --track origin/<branch-name>
```

If the test branch already exists locally:

```bash
git fetch origin --prune
git switch <branch-name>
git pull --ff-only origin <branch-name>
```

For the current v7 test:

```bash
git fetch origin --prune
git switch --track origin/feat/terrain-distance-response-v7
```

If that branch already exists locally, use:

```bash
git switch feat/terrain-distance-response-v7
git pull --ff-only origin feat/terrain-distance-response-v7
```

The `main` branch should remain a coherent, reviewable state. Runtime-test settings belong on focused branches and must be restored to safe production defaults before merge.
