# FS25 Realism Extensions

A modular Farming Simulator 25 project for realism phenomena that are **missing** from the target specialist stack.

RealismExtensions does not try to replace mature systems merely to reduce the mod count. It consumes authoritative state and adds or absorbs missing consequences only where ownership is genuinely missing.

## Release target · 17 December 2026

**Singleplayer with native PTO and recoverable terrain.** PTO V1.6 is available on the development baseline. Terrain is disabled on `main`. The experimental ZIP is for disposable copies only. The public version will offer terrain separately in each career after a backup warning. This control is planned.

Start with the [current status and tested versions](docs/project/PROJECT_STATUS.md), the [next field check](docs/project/CURRENT_HANDOFF.md) and the [release plan in Portuguese](docs/superpowers/plans/2026-12-17-re-singleplayer.md). Use the [ownership matrix](docs/project/OWNERSHIP.md) and [architecture](docs/project/ARCHITECTURE.md) for integration decisions. The [roadmap](docs/project/ROADMAP.md) separates launch requirements from later research.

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
        +--> native PTOControl (main, enabled)
        +--> TerrainDeformation (main code, disabled)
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

Use the [current handoff](docs/project/CURRENT_HANDOFF.md) to identify the terrain research revision. Old terrain ZIPs and their test commands belong to the dated notes.

The `main` branch should remain a coherent, reviewable state. Runtime-test settings belong on focused branches and must be restored to safe production defaults before merge.
