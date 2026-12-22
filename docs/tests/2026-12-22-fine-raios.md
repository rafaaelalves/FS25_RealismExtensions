# Comparação automática das alturas ao carregar a carreira

A [#2163](2026-12-22-fine-inversao-2163.md) confirmou a sequência de escrita e inversão em jogo. A **#2164** procura a causa das três leituras indisponíveis. O resultado no FS25 ainda está pendente.

[Roteiro do jogador](../project/CURRENT_HANDOFF.md) · [Código revisado](https://github.com/rafaaelalves/FS25_RealismExtensions/tree/12670ab60d9523e753bab5b272a45e80afc65236) · [Compilação](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/51099752521)

## O que procurar no log

1. Conferir `[RealismExtensions] BuildIdentity` com execução `51099752521` e revisão `12670ab`. A versão no XML continua 0.0.1.0.
2. Conferir o par reconhecido e os recortes de `RE FineWitness | RELOAD`. Em cada recorte carregado com sucesso, procurar cinco linhas `RAY_PAIR` com `phase=LOAD` e cinco com `phase=DELAYED`. A segunda leitura ocorre a partir de cinco segundos de simulação. Com os dois recortes do teste anterior, são 20 linhas. O limite é de 60 raios adicionais se os três recortes possíveis estiverem presentes.
3. Comparar o mesmo `cell` entre fases, em especial `10290:11210` se o recorte anterior estiver presente. Conferir `raw` e `mainM` antes de interpretar mudanças. A referência MAIN vem do mapa. `mainY` e `fineY` são as alturas dos impactos de dois raios independentes. Os campos `Count` e `Hits` distinguem o número devolvido pela chamada do número de respostas recebidas antes de ela terminar.

| Resultado | Interpretação e decisão |
|---|---|
| `MASK_MISSING`, `MASK_INVALID`, `MAIN_MASK_UNVERIFIED`, `MASK_EQUALS_MAIN` ou `MASK_OVERLAPS_MAIN` | A seleção independente não foi garantida. Verificar a definição das máscaras antes de discutir altura. |
| `API_MISSING`, `RAY_QUERY_FAILED` | Conferir a disponibilidade e o contrato da função de consulta. |
| `NO_HIT`, `NO_RETURN`, `NO_COUNT_WITH_HIT`, `RAY_NOT_SINGLE_HIT` | Comparar as contagens com o controle MAIN. Uma resposta sem contagem continua sem validação. Se só a fase tardia funcionar, investigar o momento de inicialização. |
| `RAY_NOT_TERRAIN_ROOT`, `RAY_GEOMETRY_INVALID` | A identidade ou a geometria do impacto falhou. Preservar a rejeição. |
| `OK` nos dois raios | Comparar alturas com o valor da malha principal. Mesmo uma diferença reproduzível não demonstra por si só contato da roda ou persistência de um sulco. |
| Sem pares completos | Conferir `RAY_STOP`, `LOAD_SKIPPED`, `RELOAD_UNAVAILABLE` e os motivos de leitura por ponto. A ausência de dados não representa deslocamento zero. |

O diagnóstico usa os quatro cantos e o centro do recorte, inclusive em recortes com conflito. Consultar um ponto não concede autorização para restaurá-lo. As medições ficam apenas no log. O ensaio não precisa de comandos, passagens, alterações de terreno ou gravação da carreira.

## Verificação técnica

Os 103 testes passaram localmente e no GitHub. Foram ampliados os testes do sensor e da recarga. A simulação inclui máscara sobreposta, resposta atrasada, mudança de par ou sessão, duas coletas limitadas e nenhuma escrita pelo diagnóstico. O ZIP interno da #2164 foi conferido contra a soma oficial e os arquivos do ramo. Em relação à #2163 mudam somente a identificação e os scripts `Core.lua`, `TerrainFineDensityWitness.lua` e `TerrainWheelCollisionProbe.lua`.

SHA-256 do arquivo `FS25_RealismExtensions.zip` de 440.873 bytes, `065e3ef23f3b44a0a8f8930bdfa5bbb53c5fe411c24ee4d43cfa35549a8942f0`.
