# O que fica registrado quando a roda volta à mesma faixa

## RE TESTE 0.0.1.5 • 24/12/2026

O RE observa dois aspectos diferentes do terreno. A malha principal (MAIN) fornece a altura geral. A camada fina (FINE) registra variações locais. Um código dessa camada não permite deduzir a profundidade em milímetros nem a altura física da roda.

**O que mudou na gravação.** Na 0.0.1.4, uma segunda passagem pelo mesmo recorte de 5 × 5 células podia ser descartada como duplicada. Se tivesse mudado a superfície, a conferência ao salvar descartava também o primeiro registro. Na 0.0.1.5, uma segunda passagem estável substitui a primeira quando a leitura anterior à segunda passagem coincide com o resultado da primeira nas 25 células. O RE mantém o par de leituras mais recente, sem combinar estados intermediários. O arquivo continua na versão 1. O limite permanece em três recortes.

**O que mudou na recarga.** Entre os recortes carregados, o observador dá preferência a um recorte à frente da roda no qual o código voltou ao valor anterior, sem conflito local. Confere o entorno de novo ao se aproximar. Se a primeira leitura da roda atingir uma borda intacta, continua procurando dentro do limite já existente de 24 consultas de contato por tentativa. Faz no máximo uma consulta adicional de código por recorte, na célula afetada em que o motor indicou contato. Funciona durante as observações naturais já previstas para solo úmido e deslocamento lento. Não há comando novo.

A linha `REVISIT` associa o último código salvo, o código ao reabrir, o código antes da passagem, o código no contato e o código após estabilização. A diferença de altura entre o contato e a malha principal também pode refletir a tolerância da colisão e o afundamento do pneu. A ausência da linha não prova que a marca desapareceu.

**Proteções.** Um recorte cruzado novamente sai da seleção para o ensaio isolado. A proteção vale também durante a espera anterior à primeira escrita. Um código perdido que reapareça sozinho não basta para transferir o registro a outra gravação. A malha fina recusa uma máscara que inclua a colisão da malha principal. A restauração automática continua bloqueada.

## Evidências e limites

Nos registros de 22/12, quatro passagens completas produziram 45 mudanças em 32 posições distintas. O primeiro contato caiu numa posição alterada em três das quatro. Os dez pontos fixos da leitura de carga não coincidiram com essas 32 posições. São sessões distintas. Esses dados não demonstram que uma passagem antiga deveria estar presente naquela carga.

No ensaio local, as coordenadas e as mudanças registradas foram usadas em quatro recortes. As células ausentes e a volta ao valor inicial na recarga foram simuladas. O código reconheceu os três contatos em células alteradas e distinguiu a borda intacta. O código não recria as leituras físicas ausentes. Falta confirmar no FS25 se uma marca visível e a resposta da roda persistem ao reabrir o mesmo slot.

## Reprodução sem arquivos de jogador

- `lua5.4 tests/terrain_fine_revisit_harness.lua` reproduz o segundo registro, a recarga, a entrada pela borda, o contato e a gravação seguinte usando dados sintéticos.
- `lua5.4 tests/terrain_fine_density_replay_harness.lua` verifica o cancelamento antes da primeira escrita quando a referência perde a validade.
- `lua5.4 tests/terrain_wheel_collision_probe_harness.lua` verifica a separação entre as consultas de colisão.

[Recuperação com implementos](2026-12-24-arado-rolo-diagonal.md) · [Ramo experimental](https://github.com/rafaaelalves/FS25_RealismExtensions/pull/64)
