# Plano de implementação do RE para o modo individual

> **Para execução por agentes** — Usar `superpowers:executing-plans` ou `superpowers:subagent-driven-development` por tarefa. Marcar cada verificação concluída com `[x]`.

**Objetivo** — Publicar TDP nativa e terreno que conserve os sulcos entre sessões, responda ao preparo e permita semear. Cada carreira deve oferecer ativação explícita do terreno com aviso de backup.

**Arquitetura** — Preservar a TDP da base principal. Aproveitar o diário de alturas MAIN e o trabalho agrícola confirmado do ramo experimental. Tratar os dados FINE como observações até medir seu efeito físico e validar a restauração.

**Tecnologia** — FS25, GIANTS Engine, Lua 5.4 nos testes, XML, GitHub Actions. [Escopo e escolhas](../specs/2026-12-17-re-singleplayer-design.md) · [Evidências e versões](../../project/PROJECT_STATUS.md) · [Ensaio de campo](../../project/CURRENT_HANDOFF.md).

## Restrições globais

- [#63](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/63) e [#59](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/59) orientam o aceite em campo. Não liberar uma versão apenas com TDP. Multiplayer fica fora.
- A tarefa 1 partiu de `48beecc`. Para as tarefas 2 e 3, consultar a revisão de pesquisa indicada no [estado do projeto](../../project/PROJECT_STATUS.md). Os módulos de terreno citados abaixo pertencem ao ramo experimental. Base de distribuição em `main@6ada949`. Reconfirmar os SHAs antes de integrar. [#64](https://github.com/rafaaelalves/FS25_RealismExtensions/pull/64) é pesquisa e [#86](https://github.com/rafaaelalves/FS25_RealismExtensions/pull/86) é comparação para CI.
- Usar apenas cópias descartáveis nos testes de jogo. Nenhuma chave de pesquisa, comando ou número de slot autoriza a versão pública. Preservar integridade de pares, titularidade, proteção de contato, fila exclusiva, limites de cobertura e declive. Nunca elevar a partir de histórico especulativo.
- [Responsabilidades](../../project/OWNERSHIP.md) da base principal prevalecem. Não importar conteúdo externo, adicionar carga artificial à TDP, trocar RC durante uma comparação ou tornar ModFixes obrigatório.
- Cada mudança de comportamento começa com uma regressão que falha. Executar o teste isolado, corrigir, executar a suíte completa, registrar os resultados e fazer um commit por entrega. Não promover resultado simulado a evidência de jogo.

## Pontos de revisão

| Risco | Exigência | Tarefa |
|---|---|---|
| Um recorte conflitante está mais perto do trator | Excluir o recorte inteiro antes de selecionar a célula | 1 |
| Um código foi restaurado sem alterar contato | Exigir comprovação física e visual separada | 2 |
| Cultivo parcial, troca de dono ou edição externa | Preservar faixa intocada e abandonar referência divergente | 3 |
| Save interrompido ou opção de outra carreira | Nenhuma alteração sem consentimento válido e dados coerentes | 4 |
| Terreno indisponível ou controle em rede | Preservar TDP em SP e bloquear o perfil público em MP | 5 |

## 1 · Reproduzir a perda de 17/12 em Lua

**Concluído em simulação.** O [teste 4ca2114](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/4ca2114a43947db33d06327c745b3a0e25af328f/tests/terrain_fine_reload_roundtrip_harness.lua) está em `test/fine-reload-2026-12-17`, baseado em `48beecc`. O ramo só acrescenta o teste. Para reproduzir, executar os comandos desta etapa nesse ramo. O ramo de pesquisa incorporou esses testes e acrescentou a verificação do retorno do motor.

**Arquivo novo** em `tests/terrain_fine_reload_roundtrip_harness.lua`. Usar os módulos reais `TerrainFineDensityObservation`, `TerrainFineDensityWitness`, `TerrainFineDensityProbe`, `TerrainFineDensityReplay` e `TerrainControlledWriteTrial` de `scripts/terrain/`. Simular XML e ambiente nativo em memória. Os valores são sintéticos, com as contagens observadas.

- [x] Criar duas amostras 5×5, salvar com `W.save(info,pair)`, recarregar com `W.load(info)`. Sem raio, exigir `#W.replayPlan()==0`, um único plano bruto de 14 células e exclusão da área mais próxima com 14 perdas e 11 conflitos.
- [x] Exigir zero escrita com par trocado, trabalho posterior, comando malformado ou tentativa física. Autorizar uma vez `fineRawRoundTrip COPY`. Verificar a célula escolhida, bit alto, três leituras estáveis em cada fase, exatamente duas escritas inversas, vizinhança e MAIN preservadas. Recusar segunda tentativa.
- [x] Confirmar que o teste falha com a exclusão de conflitos removida em cópia temporária. Repetir com a inversão omitida e com as releituras de estabilização ignoradas. Rodar `lua5.4 tests/terrain_fine_reload_roundtrip_harness.lua` no código original e a suíte abaixo. Resultado local de 102/102. Apenas o teste mudou.

## 2 · Determinar o que o FS25 restaura

**Arquivos** em `scripts/terrain/TerrainFineDensityReplay.lua`, `TerrainFineDensityProbe.lua` e `TerrainWheelCollisionProbe.lua` do mesmo diretório. Guardar achados por build em `docs/tests/`.

- [x] Verificar a tentativa em jogo da #2160. A seleção foi correta e o motor recebeu a chamada. A parada não permitiu comprovar a leitura de retorno. [Diagnóstico e comparação](../../tests/2026-12-18-ensaio-fine.md).
- [x] Reproduzir a ambiguidade em Lua e revisar a #2161. A revisão distinguia o valor antigo do novo, mas ainda exigia a contagem.
- [x] Conferir a [#2162](../../tests/2026-12-19-fine-sem-retorno.md). O valor foi alterado e os três campos vieram vazios. Código equivalente à #2161.
- [x] Reproduzir a interrupção e testar o ciclo de ida e volta na #2163, com resposta vazia apenas no ensaio em cópia, duas leituras independentes, vizinhança estável e registro das alturas disponíveis.
- [x] Comparar a [sessão de 22/12](../../tests/2026-12-22-identificacao-re.md) com a de 18/12 e reproduzir o comportamento dos dois ZIPs em Lua. A mesma #2162 foi carregada nas duas sessões.
- [x] Confirmar a [execução 50434855257](../../tests/2026-12-22-fine-inversao-2163.md) no FS25. Em 22/12 às 12h36 o RE completou 32 → 0 → 32 com o recorte preservado. Encerrar o ensaio bruto.
- [x] Verificar as três leituras do alvo. A altura MAIN de referência foi 151,3694 m. Todas as leituras de deslocamento ficaram indisponíveis. O leitor descartou o motivo devolvido pelo sensor.
- [x] Implementar a comparação automática da [#2164](../../tests/2026-12-22-fine-raios.md) em cinco pontos por recorte, em duas fases. Os testes incluem máscara ausente, idêntica ou sobreposta a MAIN, retorno nulo, resposta tardia e proteção contra nova escrita pelo diagnóstico.
- [x] Conferir a [execução 51099752521](../../tests/2026-12-22-fine-raios.md). Em dez pontos e duas fases houve 20 impactos MAIN e 20 respostas FINE sem impacto. Os códigos eram 32. Não repetir o ensaio parado.
- [ ] Em `TerrainFineDensityObservation.lua`, separar células alteradas e estáveis nas leituras já feitas antes e depois da passagem. Preservar o motivo de cada rejeição sem tratar MAIN como FINE. Simular primeiro retorno nulo, zero impactos, impacto válido tardio e falha do controle. Vincular o resultado à mesma célula e passagem. Se o raio não medir nem a faixa alterada, mudar a validação para contato da roda e aparência com controle, mantendo a exigência de prova independente para restaurar.
- [ ] Antes de medir persistência, confirmar que o caminho reaberto é o que recebeu a gravação. Nas sessões de 22/12 o FS25 avisou que lia um ZIP e salvaria em uma pasta.
- [ ] Em outra cópia, exigir que a própria passagem tenha gerado evidência física salva e que a recarga indique perda correspondente. Só então testar a recuperação física isolada. Comparar aparência e contato em faixa de controle com o mesmo equipamento, carga, pressão, umidade e percurso. Guardar a observação anterior à primeira nova passagem. Não usar a nova marca da roda como prova de restauração.
- [ ] Se só os códigos mudarem, investigar atualização da malha e colisão. Se houver deslocamento sem contato ou sem aparência persistente, isolar a diferença. Sem prova, manter bloqueada a restauração automática. Registrar a decisão antes de projetar ampliação.

## 3 · Fechar o ciclo agrícola e a recarga

**Arquivos** em `scripts/terrain/` — `TerrainGeometryJournal.lua`, `TerrainPersistence.lua`, `TerrainCareerMainAdmission.lua`, `TerrainRegionalPilot.lua`, `TerrainFineRegionalCapture.lua` e `TerrainFineDensityWitness.lua`. Começar pelos testes de persistência, trabalho e recuperação existentes.

- [x] [Simular cultivo diagonal parcial e duas recargas](../../tests/2026-12-22-cultivo-diagonal.md) no código da #2164. O teste independente invalidou as observações tocadas, inclusive pendentes, e o recorte sobreposto. O recorte distante foi conservado. O arquivo regional não concedeu autorização física.
- [ ] Integrar o teste independente à suíte do próximo ramo de desenvolvimento. Não promover o arquivo observacional de até 512 blocos a prova de autoria. Se a tarefa 2 exigir restauração FINE, projetar o registro físico e limites a partir das medições antes de ampliar escritas.
- [ ] Em `tests/terrain_persistence_sequence_harness.lua` e `tests/terrain_regional_pilot_harness.lua`, cobrir gravação interrompida entre alteração e confirmação, arquivos de gerações trocadas, troca de dono e edição externa. `inspectSavePair(info)` deve impedir retomada inconsistente. Nenhuma operação pendente pode virar dívida confirmada. Trabalho antigo não financia nova recuperação.
- [ ] Em cópia limpa, criar duas faixas por tráfego real, preparar só uma com cultivador ou arado e acabamento. Aguardar fila vazia, salvar e sair. Na recarga verificar faixa intacta e trecho recuperado antes de dirigir. Concluir preparo, semear e recarregar outra vez. Exigir menor profundidade onde houve trabalho, retorno ao relevo original ao concluir, sem apagamento da outra faixa, degrau ou atolamento normal. No solo muito úmido, distinguir afundamento do Mud de escavação persistente.
- [ ] Comparar jogador, implemento rebocado e ajudante GIANTS ou Courseplay na mesma área, sem True AI Tracks. Em `tests/terrain_actor_policy_harness.lua` verificar curva e patinagem parada. Sem escavação infinita, escrita fora do terreno próprio ou dano gradual por trabalhar. Deixar manutenção NPC desligada.

## 4 · Ativar por carreira sem depender do console

**Proposta de implementação após a prova física.** Criar `scripts/terrain/TerrainCareerSettings.lua`, registrar em `modDesc.xml` antes de `scripts/Core.lua`. Usar `scripts/Config.lua` para separar os perfis. Localizar controles em EN e PT-BR.

- [ ] Criar `tests/terrain_career_settings_harness.lua`. Exercitar duas carreiras na mesma sessão, save antigo, XML ausente/corrompido, recusa, aceite, saída sem salvar, troca de mapa, ausência de provedor e MP. Provar primeiro a falha por ausência da opção. Verificar zero chamadas de escrita em todos os estados recusados.
- [ ] Oferecer controle nas configurações da partida com aviso “Faça backup da pasta inteira da carreira. Alterações do terreno podem permanecer depois de remover o mod.” Botões Ativar e Cancelar. Confirmar apenas na carreira aberta. Proponho `load(info)`, `setEnabled(enabled)`, `isEnabled()`, `save(info)` e `reset()` em `RealismExtensionsTerrainCareerSettings`. Persistir somente com o save normal em `realismExtensionsSettings.xml`, versão 1, mapa e booleano. Cancelar não altera o estado anterior.
- [ ] Separar consentimento de autorização física. A autorização requer SP local, provedor validado, área própria, referência segura e calibração comprovada daquele mapa. Mapa sem calibração não escreve. Não preencher `COPY` automaticamente nem apenas trocar `SHADOW`. Ao desligar, cessar admissões, concluir ou isolar a operação em curso, preservar pares e revalidar ao voltar. Nunca reconstruir uma altura antiga sem sua referência.
- [ ] Validar na interface de uma carreira nova e uma existente. Confirmar que a TDP funciona antes e depois de alternar o terreno. Nenhuma ativação migra entre slots e a opção persiste na recarga correta. Registrar teste e alteração no mesmo commit.

## 5 · Integrar e validar a candidata

- [ ] Criar ramo de integração a partir da principal atualizada. Em 18/12, `git rev-list --left-right --count 6ada949...097f567` retornou 37 e 1257. `git merge-tree --write-tree 6ada949 097f567` apontou conflitos em `docs/project/PROJECT_STATUS.md`, `docs/project/ROADMAP.md` e `docs/tests/2026-10-18-011600-eligibility-reference-retry.md`. Reavaliar após as mudanças. Preservar evidências datadas e a matriz de TDP da principal. Integrar apenas o caminho aprovado, sem publicar o perfil experimental.
- [ ] Em `tests/pto_release_gate_harness.lua` e `tests/terrain_pto_coexistence_harness.lua`, distinguir perfis principal, pesquisa e público. Reprovar perfil público com ensaio habilitado, comandos de escrita acessíveis, MP ou terreno ligado sem escolha. Em `modDesc.xml` propor `multiplayer supported="false"` e verificar recusa também em Lua. Sem provedor válido, terreno inerte e TDP standalone preservada.
- [ ] Repetir em SP engate, HUD, bloqueio de troca sob carga e retorno de IA. Fiat/HM10 deve manter relação física 1000 com referência MR 540. Krone deve reagir ao engate. Horsch sem cardã não pode criar TDP mecânica. Berthoud 500 não comprova família física. Confirmar ausência de carga duplicada com RC/RMS beta.5. Não exigir pesquisa de vazão V2.
- [ ] Comparar o mesmo percurso com terreno desligado e ligado, incluindo sessão prolongada, pausa e recarga. Registrar tempos de quadro medianos e p95, memória, tamanho do save, custo de gravação, fila e contagens após repouso. Repetir controle se houver diferença. Bloquear crescimento contínuo, filas presas, travamento perceptível ou regressão sustentada além da variação do controle. Se inconclusivo, medir novamente antes de promover.
- [ ] Atualizar `README.md`, `CHANGELOG.md`, versão em `modDesc.xml` e `scripts/Config.lua`, dependências verificadas, ativação, limitações, backup e reversão. Rodar `.github/workflows/build.yml`, conferir raiz, textura da TDP, SHA em `scripts/BuildInfo.lua` e checksum. Testar o próprio ZIP extraído do artefato em cópia, guardar evidências e revisar a candidata antes de tag ou publicação. Se o SHA ou ZIP mudar, revalidar o que foi afetado.

## Verificação reproduzível

A partir da raiz do checkout correspondente, com Lua 5.4 e Bash. Em 22/12 a revisão experimental `12670ab` contém 103 testes e a base `6ada949` contém 18.

```bash
set -euo pipefail
find scripts tests -name '*.lua' -print0 | xargs -0 -n1 luac5.4 -p
for f in tests/*_harness.lua; do lua5.4 "$f"; done
git diff --check
```

Para cada sessão registrar separadamente versão do jogo, mapa, mods ativos, SHA e checksum, estado antes/depois, resultado, log e decisão. Só fechar #63 quando o perfil público passar no jogo. A publicação requer uma decisão própria do responsável.
