# Etapas do lançamento

## Caminho até a primeira versão pública · 22/12/2026

[Estado e evidências](PROJECT_STATUS.md) · [Escopo escolhido](../superpowers/specs/2026-12-17-re-singleplayer-design.md) · [Plano de execução](../superpowers/plans/2026-12-17-re-singleplayer.md)

| Ordem | Entrega | Condição para avançar |
|---|---|---|
| 1 · concluída em Lua | Reproduzir a perda e verificar a proteção das células vizinhas | O teste reproduziu os dois recortes e detectou as falhas introduzidas de propósito. |
| 2 · em andamento | Persistência dos sulcos, [#59](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/59) e [#63](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/63) | Separar códigos FINE, aparência, contato e altura MAIN. Demonstrar recarga física segura. |
| 3 · verificação parcial em Lua | Ciclo agrícola e segurança | Reparar a faixa trabalhada, conservar a outra, semear, carregar novamente e repetir com IA local. |
| 4 | Controle por carreira e perfil público | TDP imediata, terreno por escolha com aviso de backup, sem comandos de pesquisa. Medir desempenho e testar falhas. |
| 5 | Candidata reproduzível | Repetir os cenários essenciais no ZIP identificado, revisar compatibilidade e instruções de reversão. |
| Depois | TDP V1.7/V2, duplos, esteiras, oficina, efeitos e multiplayer | Avaliar em trabalhos separados. Nenhuma dessas pesquisas amplia automaticamente o escopo desta entrega. |

A [#2163](../tests/2026-12-22-fine-inversao-2163.md) confirmou a inversão de uma célula. A [#2164](../tests/2026-12-22-fine-raios.md) mostrou que o raio exclusivo da malha fina não encontrou superfície nos dez pontos medidos. O ensaio parado terminou. A etapa 2 continua aberta para investigar o efeito físico em células alteradas por passagem natural. A [simulação de cultivo](../tests/2026-12-22-cultivo-diagonal.md) já confirmou a preservação dos registros fora da faixa trabalhada após duas recargas. O [roteiro do jogador](CURRENT_HANDOFF.md) informa quando há teste pendente.

[Prioridades antigas e pesquisas por módulo, em inglês](../archive/2026-12-17/ROADMAP.md)
