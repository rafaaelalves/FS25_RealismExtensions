# Arado com rolo e faixas diagonais • 0.0.1.4

O objetivo desta edição é recuperar uma faixa já marcada sem perder uma passada por causa da classificação da ferramenta ou do ângulo de trabalho.

## Arado com rolo

O perfil `PLOW_PACKER` já atribui 90% de recomposição, como o arado comum. Na 0.0.1.3, apenas o arado comum aproveitava o saldo exato do penúltimo nível medido. No ensaio de três pontos com uma faixa de 3 m, o arado com rolo recuperou oito dos dez níveis em cada ponto. Ficavam 7,78 mm por ponto e a grade precisava voltar.

A 0.0.1.4 reconhece o perfil pelo caminho de arado ou de cultivador. A confirmação exige o perfil original, a mesma especialização durante a passagem e a identificação correspondente ao encerrá-la. Dois avisos simultâneos sobre a mesma célula contam uma vez. A cobertura completa, a comprovação do trabalho pago e os limites da elevação continuam obrigatórios.

| Resultado do ensaio com arado com rolo | 0.0.1.3 | 0.0.1.4 |
| --- | --- | --- |
| Elevações na primeira passada, três pontos de dez níveis | 24 | 27 |
| Desnível restante em cada ponto | 7,78 mm | 3,89 mm |
| Passadas para concluir o reparo com grade rotativa | 3 | 2 |

O sulco de 38,91 mm usa o perfil forte. O perfil padrão limita a formação a cinco níveis por ponto. A profundidade em milímetros depende da calibração do mapa. Nos 18 cenários de um ponto com dois vizinhos de controle, de dois a dez níveis, a diferença de passadas ocorreu no décimo nível, com e sem recarga. Nos demais, as duas versões terminaram em duas passadas.

## Trabalho em diagonal

O retângulo alinhado ao mapa pode conter mais de 120 células mesmo quando o implemento trabalhou uma faixa estreita. Antes, o observador recusava todo o evento. Agora, quando o retângulo ultrapassa o limite, o RE calcula o intervalo de cada coluna que pode tocar a ferramenta. Se ainda houver mais de 120 candidatas, recusa o evento inteiro antes de acumular trabalho. Cada célula continua sendo medida em 64 pontos. Passar no filtro geométrico por si só não autoriza alterar a altura.

## Reprodução em Lua 5.4

- `lua5.4 tests/terrain_tillage_angle_harness.lua` compara 24 configurações com a varredura completa, incluindo sentidos invertidos, três escalas de mapa e posições fracionárias. Também verifica a rejeição de áreas excessivas.
- `lua5.4 tests/terrain_regional_pilot_harness.lua` passa pelos avisos de trabalho e pelas rotinas de gravação e recarga. Verifica os três pontos desde a formação do sulco até a altura original, o aviso duplicado, a troca de especialização, o perfil imitado e a identificação de operação divergente.

Os ensaios simulam o motor, o contato e a interface XML. A confirmação no FS25 deve distinguir o contato físico da aparência das marcas. A restauração automática da malha fina continua bloqueada. A edição de carreira permanece em 0.0.1.1.
