# Estado do RE

## 22/12/2026 · TDP e terreno no modo individual

**Lançamento bloqueado pela persistência jogável dos sulcos.** A TDP V1.6 está integrada. O diário preservou oito referências de altura. O jogador relatou que, após a recarga, sulcos visíveis desapareceram e as rodas voltaram a afundar. Falta verificar o efeito físico da malha fina, terminar o ciclo agrícola e entregar a opção de terreno por carreira.

[Roteiro para quem joga](CURRENT_HANDOFF.md) · [Escopo](../superpowers/specs/2026-12-17-re-singleplayer-design.md) · [Plano](../superpowers/plans/2026-12-17-re-singleplayer.md) · [Responsabilidades](OWNERSHIP.md)

### Última sessão e ação pendente

A [#2164](../tests/2026-12-22-fine-raios.md) completou as duas rodadas no FS25. A malha principal teve 20 impactos válidos. O raio de deslocamento fino teve zero em 20 consultas. Os dez pontos estavam com código 32 nas duas leituras. A [#2163](../tests/2026-12-22-fine-inversao-2163.md) já havia confirmado a escrita e a inversão de uma célula.

**Sem teste pendente para o jogador.** A próxima investigação deve comparar células alteradas pelo tráfego com vizinhas estáveis. Manter a restauração física automática bloqueada. Antes de medir persistência, confirmar a origem da recarga, pois o jogo informou que abriu um ZIP e salvaria em uma pasta.

### Qual código consultar

| Projeto | Referência | Como usar |
|---|---|---|
| RE principal | [6ada949](https://github.com/rafaaelalves/FS25_RealismExtensions/tree/6ada949ebf85ee1c04115a92e780ec189a509b55) · mod 0.0.1.0 | TDP ligada, terreno desligado. Cenários individuais da TDP aceitos. Sem validação de rede. |
| RE experimental | [#2164 · 12670ab](https://github.com/rafaaelalves/FS25_RealismExtensions/tree/12670ab60d9523e753bab5b272a45e80afc65236) | Ramo `diag/fine-ray-readonly-2026-12-22`. Diagnóstico em cópia concluído, sem comandos. |
| RE anterior | [#2163 · 39ada10](https://github.com/rafaaelalves/FS25_RealismExtensions/tree/39ada10e5199fcd353c0babf94201064455ef62b) · mesmo número de versão no XML | Ramo `fix/fine-raw-readback-2026-12-19`, derivado de `097f567`. Ensaio reversível concluído em cópia descartável. |
| RC | [PR #66](https://github.com/rafaaelalves/FS25_RealismCompatibility/pull/66) · 0.2.0.18 · [execução 51062703890](https://github.com/rafaaelalves/FS25_RealismCompatibility/actions/runs/51062703890) | Em 22/12, o RC carregado foi `8710949` com Mud 1.4.6.0. As três sessões de 22/12 usaram a mesma combinação. |
| ModFixes | `main@62c3bc0` só com apresentação · [candidata #1](https://github.com/rafaaelalves/FS25_ModFixes/pull/1) 0.2.0.0, [7058aa4](https://github.com/rafaaelalves/FS25_ModFixes/blob/7058aa4897808a9d15febb344420fe64aeaf43c8/docs/validation/2026-12-12-integrated-live.md) | Correções independentes. Conservar durante a comparação se já estava ativo. O log de versão sozinho não identifica o arquivo. Os erros de contato durante reconfiguração do Fiat ainda não têm autor confirmado. |

**Sessões #2160 e #2162 conferidas em 18/12, pela data dos registros.** RC 0.2.0.16, MR 0.26.10.08, Mud 1.4.5.0, Wheel Replacement 1.0.3.3, Reifen 1.2.2.70, RMS beta.5 e ModFixes 0.2.0.0. Usar o log de inicialização de cada sessão para conferir o que realmente carregou. Não trocar pneus usados entre veículos. O [estudo RC de RMS beta.5](https://github.com/rafaaelalves/FS25_RealismCompatibility/blob/eb0c95b6ce5162d4bfdad9df332061d835b08023/docs/audits/2026-12-15-rms-beta5-source-stack-audit.md) preserva MR como responsável pela demanda mecânica. Medir a TDP sob carga antes de certificar essa combinação.

### Evidência em ordem de decisão

| Origem | O que ficou demonstrado | Limite |
|---|---|---|
| [#59](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/59) e [#63](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/63) | A recuperação antiga por TARGET falhou no campo apesar dos contadores. | Abandonar a repetição de passadas e a elevação aditiva sem referência. |
| [#2095](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/48beecc4be1e83f05b60cc24a89f70b3629b119d/docs/research/2026-12-11-wwr-fine-density-and-live-main-acceptance.md) | Quatro vértices em dois locais, 20 reduções e 16 recuperações confirmadas. Cada sulco passou de 19,45 para 3,89 mm residuais. | Faltaram fechamento e recarga no mesmo teste. |
| [#2120](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/48beecc4be1e83f05b60cc24a89f70b3629b119d/docs/project/TERRAIN_RESUME.md) | 12 reduções e 6 recuperações. Oito referências recarregadas sem desvio de altura. | Houve perda visual. O perfil forte de 10 passos não foi validado por esse resultado. |
| [#2154, primeira análise](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/48beecc4be1e83f05b60cc24a89f70b3629b119d/docs/tests/2026-12-17-passive-fine-persistence.md) | Comando duplicado recusado, MAIN desligado e arquivo regional vazio. | Sem nova escrita MAIN. Zero amostras regionais não mede retenção. |
| [#2154, análise posterior](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/48beecc4be1e83f05b60cc24a89f70b3629b119d/docs/tests/2026-12-17-fine-raw-loss-roundtrip.md) | Nos dois recortes de 5×5 salvos, 14 + 14 células voltaram ao valor anterior. Só o primeiro recorte estava sem conflitos. | O segundo contém 11 conflitos. Nenhum dos dois comprovou deslocamento físico independente. |
| [#2160 · 18/12](../tests/2026-12-18-ensaio-fine.md) | Os mesmos dois recortes foram localizados. Só a área sem conflitos forneceu candidatas ao ensaio. | Uma tentativa interrompida. A #2160 deixou a escrita em aberto. |
| [#2162 · 18/12](../tests/2026-12-19-fine-sem-retorno.md) | Escrita confirmada, leitura de uma célula com valor 0. O código do mod equivale ao da #2161. | Sem inversão ou prova física. Não repetir. |
| [#2162 · 22/12 às 12h18](../tests/2026-12-22-identificacao-re.md) | Mesma interrupção com RC e Mud atualizados. Três observações posteriores, 30 células alteradas fora do alvo. | Sem inversão nessa sessão. |
| [#2163 · simulação](../tests/2026-12-19-fine-sem-retorno.md) | Ciclo reversível com três campos vazios e seis verificações temporizadas. | Simulação confirmada no jogo na sessão abaixo. |
| [#2163 · 22/12 às 12h36](../tests/2026-12-22-fine-inversao-2163.md) | Duas escritas inversas na mesma célula e 25 células verificadas. | Três leituras físicas indisponíveis. Persistência após salvar, aparência e contato ainda em aberto. |
| [#2164 · 22/12 às 12h51](../tests/2026-12-22-fine-raios.md) | MAIN válido e FINE sem impacto em dez pontos na carga e após 5,006 s. | A profundidade não foi medida. As posições alteradas nas passagens anteriores não coincidem com a amostra. |

As sessões até #2154 foram reconstruídas a partir das análises versionadas. Os relatórios de campo posteriores foram conferidos nos arquivos recebidos. Não somar leituras das mesmas amostras em carregamentos diferentes.

### Testes automatizados

Em 17/12 passaram os 18 testes da base principal do RE, 101 do ramo experimental inicial, 46 execuções da candidata do RC e uma do ModFixes. O [teste de integração da #2160](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/4ca2114a43947db33d06327c745b3a0e25af328f/tests/terrain_fine_reload_roundtrip_harness.lua) elevou a suíte experimental a 102 e detectou regressões introduzidas de propósito na seleção, na inversão e nas releituras. Em 18/12 a suíte da #2161 passou em 103/103, incluindo o contrato de escrita. Em 19/12 a #2163 passou nos 103 testes, com cobertura ampliada em três deles. A #2164 passou nos 103 testes após ampliar a cobertura da leitura física e da recarga. Os dois testes ampliados também passaram com os scripts extraídos do ZIP oficial. Todos esses testes simulam o motor do jogo.

O [teste adicional de cultivo diagonal](../tests/2026-12-22-cultivo-diagonal.md) passou nos scripts da #2164 e identificou sete falhas introduzidas em cópias temporárias. Duas recargas preservaram 42 observações fora da faixa e mantiveram excluídas as 22 tocadas pelo implemento simulado. É uma verificação independente da suíte do GitHub.

### Trabalho que fica separado

- [#52](https://github.com/rafaaelalves/FS25_RealismExtensions/pull/52) instrumenta conexão e alimentação sob demanda. [#50](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/50), [#48](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/48) e [RC #26](https://github.com/rafaaelalves/FS25_RealismCompatibility/issues/26) ficam para evolução da TDP. A alimentação do HM10 sob o corte 0,78 permanece sem comprovação.
- [Auditorias de dezembro](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/ccf6b9292d5b7eb1afe4cbcb0ea52386cfc0e59b/docs/audits/README.md), [Cargo #87](https://github.com/rafaaelalves/FS25_RealismExtensions/pull/87) e [WWR no RC #65](https://github.com/rafaaelalves/FS25_RealismCompatibility/pull/65) informam decisões futuras. Evitar alterações na combinação durante a comparação de terreno.
- [#46](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/46) acompanha multiplayer. O XML atual declara suporte. O pacote público planejado deve restringir o uso a singleplayer.

[Histórico do projeto até outubro, em inglês](../archive/2026-12-17/PROJECT_STATUS.md)
