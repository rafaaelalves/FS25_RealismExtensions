# A #2162 confirmou a escrita de 32 para 0

**O comando estava correto.** O FS25 alterou a célula, mas a chamada de escrita deixou vazios os três campos que o RE consultava. O mod parou antes de restaurar 32. A [#2163](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/50434855257) testa a inversão em uma nova cópia descartável.

[Roteiro único para o jogador](../project/CURRENT_HANDOFF.md) · [Sessão anterior](2026-12-18-ensaio-fine.md) · [Plano de desenvolvimento](../superpowers/plans/2026-12-17-re-singleplayer.md)

## O que o jogo registrou

FS25 1.26.0.0, sessão de 18/12/2026, hora local. A linha 2575 do log identifica a [#2162](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/50313375985), gerada para o PR #86. Comparei os 91 arquivos dos ZIPs do mod dessa execução e da [#2161](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/50313367246) depois de descompactá-los. Só mudou `scripts/BuildInfo.lua`. Não há motivo para refazer a #2161.

| Linhas | Observação | Consequência |
|---|---|---|
| 2572 e 2966–2969 | Par de arquivos reconhecido, oito referências de altura MAIN carregadas, zero rejeitadas. Na malha de 12,5 cm, o primeiro recorte teve 14 perdas sem conflito. O segundo teve 14 perdas e 11 conflitos. | Só o primeiro forneceu candidatas ao teste de código bruto. Nenhum forneceu candidata à restauração física. São as mesmas amostras da sessão anterior. |
| 3055–3059 | Uma execução do comando. Célula `10290:11210`, valor inicial 32 e alvo 0. | As duas mensagens de ativação correspondem à mesma tentativa. |
| 3060 | `setOK=true`, com `setSum`, `setArea` e `setTotal` iguais a `nil`. A leitura direta indicou 0. A segunda leitura indicou soma 0, área 1 e total 1. | O valor mudou no endereço escolhido. O registro não distingue uma função sem retorno de uma que devolveu três valores nulos. A área de leitura sozinha não garante que a escrita atingiu apenas aquela célula. |
| 3061–3064 | `SET_PIXEL_COUNT_UNVERIFIED` após a chamada. Saída cerca de 36 segundos depois. | Não houve inversão nem verificação de estabilidade. Descartar a cópia. |

O ModMixer iniciou sem vetos. RC 0.2.0.16 e ModFixes 0.2.0.0 estavam presentes. Os erros do CBI6800CT apareceram durante a inicialização e o erro do ManualAttach apareceu na saída. A parada do RE decorre diretamente da condição de contagem, reproduzida em Lua sem esses mods. Manter a combinação da sessão durante a comparação.

## O que mudou na #2163

O [leitor de células](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/39ada10e5199fcd353c0babf94201064455ef62b/scripts/terrain/TerrainFineDensityProbe.lua) admite a ausência dos três campos de escrita só no ensaio reversível. A leitura direta e a leitura dos seis canais precisam concordar antes e depois. A área e o total lidos devem ser 1. Resposta parcial da escrita nesse ensaio, valor incorreto, mudança do bit superior ou exceção interrompem o ciclo.

O [controle do ensaio](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/39ada10e5199fcd353c0babf94201064455ef62b/scripts/terrain/TerrainFineDensityReplay.lua) inspeciona o recorte de 25 células imediatamente após cada escrita sem retorno. Em cada sentido ainda exige três verificações separadas por pelo menos 100 ms. O alvo deve ter o valor esperado, as 24 vizinhas devem manter os códigos e a altura MAIN de cada célula deve permanecer dentro da tolerância de 0,01 mm. Ao restaurar, as leituras físicas disponíveis na referência também precisam voltar à tolerância de 0,05 mm. Uma falha após a tentativa bloqueia novas escritas. O mod não tenta compensar uma divergência. A restauração automática segue bloqueada.

O cenário observado reproduziu a parada no código anterior. Com a correção, a simulação completou 32 → 0 → 32. Os 103 testes passaram localmente e no GitHub. Três testes ampliados cobrem o contrato de retorno, a interrupção por divergência e o percurso desde a recarga. O ZIP oficial difere da #2161 apenas nos dois scripts acima e na identificação. SHA-256 do ZIP interno da #2163, pronto para a pasta de mods, `4d3a23f5b30a59ff8b52581693a4a9583f448e6b16bfc2cb68a3dc6954804d33`.

## Como decidir com o próximo log

- Com duas escritas inversas e `PASS_RAW_ROUNDTRIP_PHYSICAL_UNVERIFIED`, encerrar a investigação do ciclo bruto nesse cenário. Usar `RAW_SAMPLES` para comparar a altura principal com as últimas medições do raio de deslocamento antes, durante e depois. `NA` significa leitura indisponível. Os dados não demonstram por si só colisão da roda, aparência ou persistência após salvar.
- Com recusa, interrupção ou falta de conclusão, localizar a primeira condição que falhou e reproduzi-la em Lua antes de solicitar outra sessão. Não repetir o comando na mesma cópia.
