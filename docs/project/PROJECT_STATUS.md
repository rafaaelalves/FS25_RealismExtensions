# Project status

## 17/12/2026 · TDP e terreno para singleplayer

**Lançamento bloqueado pela persistência jogável dos sulcos.** A TDP V1.6 está integrada. A altura principal sobreviveu em uma amostra, mas foram registrados sulcos visíveis que desaparecem e rodas voltando a afundar após recarregar. Falta verificar o efeito físico da malha fina, terminar o ciclo agrícola e entregar a opção de terreno por carreira.

[Próximo teste e decisões por resultado](CURRENT_HANDOFF.md) · [Escopo](../superpowers/specs/2026-12-17-re-singleplayer-design.md) · [Plano](../superpowers/plans/2026-12-17-re-singleplayer.md) · [Responsabilidades](OWNERSHIP.md)

### Qual código consultar

| Projeto | Referência | Como usar |
|---|---|---|
| RE principal | [6ada949](https://github.com/rafaaelalves/FS25_RealismExtensions/tree/6ada949ebf85ee1c04115a92e780ec189a509b55) · mod 0.0.1.0 | TDP ligada, terreno desligado. Cenários individuais da TDP aceitos. Sem validação de rede. |
| RE pesquisa | [48beecc](https://github.com/rafaaelalves/FS25_RealismExtensions/tree/48beecc4be1e83f05b60cc24a89f70b3629b119d) · mesma versão XML | Canal `terrain-integrated-playtest`, atuador `SHADOW`, ensaios explícitos em cópia. [CI #2158](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/49980375618) e [#2159](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/49980382391) passaram. Sem resultado em jogo desse commit no material consultado. |
| RC | `main@3155865` 0.2.0.14 · [candidata #66](https://github.com/rafaaelalves/FS25_RealismCompatibility/pull/66) 0.2.0.16, fonte [eb0c95b](https://github.com/rafaaelalves/FS25_RealismCompatibility/blob/eb0c95b6ce5162d4bfdad9df332061d835b08023/docs/project/PROJECT_STATUS.md) | Manter o ZIP 0.2.0.16 do ensaio de dezembro, identificado no relato como build de PR `5500f9e`. Não confundir SHA de integração com ponta do ramo. Conferir API/contexto 2/2 e pontes ativas. |
| ModFixes | `main@62c3bc0` só com apresentação · [candidata #1](https://github.com/rafaaelalves/FS25_ModFixes/pull/1) 0.2.0.0, [7058aa4](https://github.com/rafaaelalves/FS25_ModFixes/blob/7058aa4897808a9d15febb344420fe64aeaf43c8/docs/validation/2026-12-12-integrated-live.md) | Correções independentes. Conservar durante a comparação se já estava ativo. O log de versão sozinho não identifica o arquivo. Os erros de contato durante reconfiguração do Fiat ainda não têm autor confirmado. |

**Ambiente do relato #2154.** RC 0.2.0.16, MR 0.26.10.08, Mud 1.4.5.0, Wheel Replacement original 1.0.3.3, Reifen 1.2.2.70, RMS beta.5 e ModFixes 0.2.0.0. Usar o log de inicialização de cada sessão para conferir o que realmente carregou. Não trocar pneus usados entre veículos. O [estudo RC de RMS beta.5](https://github.com/rafaaelalves/FS25_RealismCompatibility/blob/eb0c95b6ce5162d4bfdad9df332061d835b08023/docs/audits/2026-12-15-rms-beta5-source-stack-audit.md) preserva MR como responsável pela demanda mecânica. Medir a TDP sob carga antes de certificar essa combinação.

### Evidência em ordem de decisão

| Origem | O que ficou demonstrado | Limite |
|---|---|---|
| [#59](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/59) e [#63](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/63) | A recuperação antiga por TARGET falhou no campo apesar dos contadores. | Abandonar a repetição de passadas e a elevação aditiva sem referência. |
| [#2095](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/48beecc4be1e83f05b60cc24a89f70b3629b119d/docs/research/2026-12-11-wwr-fine-density-and-live-main-acceptance.md) | Quatro vértices em dois locais, 20 reduções e 16 recuperações confirmadas. Cada sulco passou de 19,45 para 3,89 mm residuais. | Faltaram fechamento e recarga no mesmo teste. |
| [#2120](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/48beecc4be1e83f05b60cc24a89f70b3629b119d/docs/project/TERRAIN_RESUME.md) | 12 reduções e 6 recuperações. Oito referências recarregadas sem desvio de altura. | Houve perda visual. O perfil forte de 10 passos não foi validado por esse resultado. |
| [#2154, primeira análise](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/48beecc4be1e83f05b60cc24a89f70b3629b119d/docs/tests/2026-12-17-passive-fine-persistence.md) | Comando duplicado recusado, MAIN desligado e arquivo regional vazio. | Sem nova escrita MAIN. Zero amostras regionais não mede retenção. |
| [#2154, análise posterior](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/48beecc4be1e83f05b60cc24a89f70b3629b119d/docs/tests/2026-12-17-fine-raw-loss-roundtrip.md) | Nos dois recortes de 5×5 salvos, 14 + 14 células voltaram ao valor anterior. Só o primeiro recorte estava sem conflitos. | O segundo contém 11 conflitos. Nenhum dos dois comprovou deslocamento físico independente. |

Fontes disponíveis nesta retomada incluem código, histórico Git, issues, PRs, CI e análises versionadas. Os chats e logs brutos anteriores não estavam disponíveis para releitura. Os achados de jogo acima são os registrados pela equipe. Não somar contadores de carregamentos diferentes.

**Verificação local de 17/12.** Nos snapshots da tabela, Lua 5.4 em processos isolados passou em 18/18 testes do RE principal, 101/101 do RE experimental, 46/46 invocações Lua do fluxo de RC candidato e 1/1 do ModFixes candidato. Também passaram análise sintática Lua, leitura XML e presença dos scripts declarados. Esses testes simulam GIANTS. A validação física depende do FS25.

**Novo teste de integração do RE** · [4ca2114](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/4ca2114a43947db33d06327c745b3a0e25af328f/tests/terrain_fine_reload_roundtrip_harness.lua) sobre `48beecc` · [CI #2160 aprovado](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/50149181368). A suíte ampliada passou localmente em 102/102. O cenário usa coordenadas e contagens do relato com códigos sintéticos. Integra captura, gravação e recarga do testemunho, comando de console, escolha segura e inversão. Falhou como esperado em três cópias adulteradas de propósito, uma sem exclusão dos conflitos, outra sem inversão e outra sem releituras. Nenhum script distribuído mudou.

### Trabalho que fica separado

- [#52](https://github.com/rafaaelalves/FS25_RealismExtensions/pull/52) instrumenta conexão e alimentação sob demanda. [#50](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/50), [#48](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/48) e [RC #26](https://github.com/rafaaelalves/FS25_RealismCompatibility/issues/26) ficam para evolução da TDP. A alimentação do HM10 sob o corte 0,78 permanece sem comprovação.
- [Auditorias de dezembro](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/402d343a7f4470e9d72d4ca541fb291cc6d61502/docs/audits/README.md), [Cargo #87](https://github.com/rafaaelalves/FS25_RealismExtensions/pull/87) e [WWR no RC #65](https://github.com/rafaaelalves/FS25_RealismCompatibility/pull/65) informam decisões futuras. Evitar alterações na combinação durante a comparação de terreno.
- [#46](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/46) acompanha multiplayer. O XML atual declara suporte. O pacote público planejado deve restringir o uso a singleplayer.

## Arquivo histórico · até outubro de 2026

As referências a versões, prioridades, branches e próximos passos abaixo valem para suas respectivas datas.

### Mainline — PTO V1.6 accepted for personal singleplayer (2026-10-13)

- **RE main:** `5c6d51cbddab7ffe9ddde1289b7f80e88b18ecd3` (V1.5 PR #39, V1.6 PR #45 **MERGED**); **RC main:** `e55dd9e141c7b536b63da799677c02d14c8a3efc` after profile bridge PR #25 merge at `f04d28c` and subsequent documentation. Both main CI workflows succeeded.
- **Config:** `PTOControl=true`, `TerrainDeformation=false`. Current mod `version=0.0.1.0`; PTO `V1.6` is a feature milestone and not a mod semantic-version bump.
- **Game evidence:** Fiat/Heizohack 1000 RPM normalization: MR normalized ratio matches physical shaft/1000 across ~723 and ~820 RPM; Horsch shaftless PowerConsumer, Berthoud inputPto 500 raw, Krone 540E/540 connected input and MR active kW vary as designed in observed snapshots.
- **Remaining PTO evidence limits:** HM10 feed rollers/written woodchips not observed across MR cutoff `0.78` [RC #26](https://github.com/rafaaelalves/FS25_RealismCompatibility/issues/26); dedicated multiplayer control/sync not available [RE #46](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/46); no universal implement support assertion.
- **Terrain:** baseline `TerrainDeformation` remains intentionally disabled in production. Latest corrective proposal PR #44 is **not** gameplay-validated; historical references are contaminated by other ruts and native `TARGET` callbacks often yield zero physical center movement. The crop harvest→recovery→seeding acceptance failure remains the main open gameplay blocker, not the PTO.
- **Next:** [Roadmap review after PTO V1.6](2026-10-13-POST-PTO-V16-ROADMAP-REVIEW.md): evaluate repair physics + native TARGET no-ops, research PTO V2 implement-specific behavior, and keep wheel/ballast/parts inventory/workshop as separate viable-capability research. Do not merge the experimental terrain chain on CI alone.

## Historical snapshots retained below

## Native PTO consolidation checkpoint (2026-10-09)

- Draft PR #33 selectively ports the native PTO feature onto main without importing experimental terrain or recovery code.
- Main-based companion bridge is RC draft PR #16; both consolidated branches passed Lua/XML/harness/ZIP CI gates.
- PTOController/HUD/manual governor are included; PTOControl is enabled on this candidate branch only.
- Runtime evidence: non-PTO cultivator classification, 540-RPM VariPack, 1000-RPM Heizohack, operator selector/interlock, MR+RE/RMS+RE bridges and 273 detailed MRPTO causality samples have been observed with the paired October 9 builds. Outstanding release gates: AI-powered implement in game, save/reload of nondefault mode and throttle, and final smoke of the terrain-disabled build. CI alone cannot satisfy these gates.
- RE #34 merged into `main` at `cbb9a941`: terrain is disabled by default and specialization registration is inert. This PTO candidate preserves `PTOControl=true`, `TerrainDeformation=false` and RC StateContract 2/2; dedicated harness guards the defaults.
- Canonical experimental terrain branch remains `feat/terrain-recovery` and is not merged as part of PTO.
- Sections below retain earlier terrain-baseline history.

## Current release line

- Version: `0.0.1.0`
- Phase: TerrainDeformation baseline integrated; completion work reopened
- Production terrain default: TerrainDeformation disabled, verbose and performance diagnostics disabled; this candidate explicitly enables PTOControl only.
- Safety gate: disabled TerrainDeformation does not register its vehicle specialization or wrap `TypeManager.validateTypes`; development terrain branches intentionally opt in.
- TerrainDeformation: integrated into `main` via PR #24, runtime-validated as a baseline, **not yet complete**

## Baseline validated

- StateContract v2 / RC normalized state path.
- Pressure-driven pneumatic FootprintModel for ordinary wheel contexts.
- TerrainResponseModel with bounded pressure/wetness/slip/sink response and authoritative sink anchoring.
- Event-driven TerrainDeformation engine with stationary wheelspin, spatial history, coalesced native jobs and server-only writes.
- Savegame response-history persistence with geometry-consistency guard.
- SurfaceResponse v6 field/dirt/gravel/hard classification.
- Captured runtime session:
  - FIELD_SOFT / FIELD / FIELD_FIRM deformation;
  - DIRT_COMPACTED and HARD blocked under ordinary conditions;
  - DIRT_WET gated by wetness/slip;
  - 37,986 accepted brushes, 36,798 submitted, 5,056 GIANTS jobs, 0 failed jobs;
  - 244.519 m3 callback-confirmed displaced volume;
  - stationary wheelspin active;
  - 12,483 history cells restored after reload;
  - RC speed/slip state reuse validated.

## TerrainDeformation completion blockers

- Remove the current low-speed/update-cadence rutting bias.
- Validate single vs dual/twin footprint/load/pressure behavior.
- Implement grouped crawler/track support; current FootprintModel intentionally rejects crawlers.
- Validate player, GIANTS AI, Courseplay and wheeled implements with True AI Tracks disabled.
- Resolve True AI Tracks native visual-track permission vs physical-deformation ownership before retirement.
- Re-run the terrain capability against audited FarmKit / True AI Tracks / MudSystemPhysics / SoilCompaction / Reifen / RC precedents before closure.
- Keep performance/persistence stability after these changes.

## Project rule reinforced

RE is capability-driven and audit-driven. External-source audits must be actively cross-checked against implementation before a module is declared complete. The project goal is not merely to add missing effects, but to recover selected FarmKit functionality and selectively absorb/improve external-mod capabilities with clearer ownership, richer behavior and less redundant computation.

## Not current ownership goals

- replacing MR drivetrain/traction;
- replacing Mud sink/stuck/resistance;
- replacing RMS mechanical ownership;
- replacing SoilCompaction agronomic compaction;
- reproducing MoistureSystem.
