# Sessão de 22/12 · o jogo carregou o RE #2162

**O ensaio da #2163 continua pendente.** A sessão de 22/12 reproduziu a parada da #2162 com o RC e o Mud atualizados. A causa de o jogo ainda carregar o arquivo anterior não aparece nos registros. A próxima comparação usa a combinação de 22/12 e troca apenas o RE.

[Roteiro para conferir o arquivo e testar](../project/CURRENT_HANDOFF.md) · [Correção da #2163](2026-12-19-fine-sem-retorno.md)

## Como distinguir os arquivos

Os dois ZIPs internos têm o mesmo nome e exibem a versão 0.0.1.0. A coluna de tamanho se refere aos bytes do arquivo do mod fechado, sem o pacote externo do GitHub.

| RE | Tamanho | Início do commit em `scripts/BuildInfo.lua` | Execução |
|---|---:|---|---|
| #2162 · observado em 18 e 22/12 | 439.035 bytes | `387fb9e` | [50313375985](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/50313375985) |
| #2163 · ensaio pendente | 439.534 bytes | `39ada10` | [50434855257](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/50434855257) |

O tamanho serve para diferenciar rapidamente esses dois pacotes. Para confirmar o conteúdo, a soma SHA-256 do ZIP interno da #2163 é `4d3a23f5b30a59ff8b52581693a4a9583f448e6b16bfc2cb68a3dc6954804d33`. Para saber qual deles o jogo efetivamente carregou, vale a linha `[RealismExtensions] BuildIdentity`.

## O que foi medido no FS25 1.26.0.0

| Linhas do log | Resultado |
|---|---|
| 359, 683, 1826 e 2662 | O identificador do arquivo listado pelo jogo coincide com o de 18/12. O RE carregado informa `86/merge`, execução 50313375985. |
| 1823 e 2215–2218 | Par reconhecido, oito referências MAIN carregadas, zero rejeitadas. As mesmas 14 candidatas do primeiro recorte. O segundo continuou excluído pelos 11 conflitos. |
| 2244–2247 | RC 0.2.0.18, compilação `8710949` do PR #66, e Mud 1.4.6.0. Em 18/12 eram RC 0.2.0.16 e Mud 1.4.5.0. |
| 2272–2278 | Um comando, uma escrita na célula `10290:11210`. As duas leituras confirmaram 0 após 32, com área e total de leitura iguais a 1. Os três campos da escrita ficaram vazios. A #2162 registrou `receipt=UNKNOWN` e `STOP SET_PIXEL_COUNT_UNVERIFIED`. Nenhuma inversão. |
| 2314–2363 | Depois da parada, três observações passivas registraram 10, 15 e 5 células alteradas. As 30 coordenadas alteradas são distintas e nenhuma é o alvo do ensaio. Vinte passaram de 32 a 0. As demais tiveram valores intermediários. MAIN permaneceu estável e não houve pares de leituras do raio de deslocamento. |

As passagens posteriores mostram alterações da malha fina com contato observado. A ausência de leituras do raio impede concluir quanto a superfície física se deslocou. Os dados não medem o efeito da inversão. O ModMixer registrou inicialização saudável e zero vetos aplicados. O aviso de ordem do cortador, os erros do CBI6800CT na carga e o erro do ManualAttach na saída não explicam a condição de parada reproduzida em Lua.

## Verificação fora do jogo

Os ZIPs internos foram conferidos contra as somas oficiais. Os scripts extraídos dos dois pacotes foram executados no mesmo cenário simulado de recarga com escrita sem retorno. A #2162 reproduziu a interrupção. A #2163 completou 32 → 0 → 32 com três verificações temporizadas de 25 células em cada direção. Essa comparação não valida o efeito físico no jogo.

Na próxima análise, verificar a execução 50434855257 antes de avaliar a inversão. Se o arquivo conferido e a identidade carregada divergirem, investigar a pasta ativa e o processo de instalação antes de solicitar outra escrita. Com o arquivo confirmado, aplicar os [critérios de leitura da #2163](2026-12-19-fine-sem-retorno.md#como-decidir-com-o-próximo-log).
