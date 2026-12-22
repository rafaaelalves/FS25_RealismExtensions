# Retomada do desenvolvimento

**O [roteiro do jogador](CURRENT_HANDOFF.md) informa quando há teste pendente.** Para retomar o desenvolvimento, comece pelo [estado do projeto](PROJECT_STATUS.md) e pela [última análise de campo](../tests/2026-12-22-fine-raios.md).

A primeira versão pública reunirá a tomada de potência (TDP) e os sulcos recuperáveis no modo individual. A TDP deve ficar disponível desde o início. Cada carreira precisa de uma escolha explícita para o terreno, com aviso de backup. O [escopo](../superpowers/specs/2026-12-17-re-singleplayer-design.md) registra as decisões e o [plano](../superpowers/plans/2026-12-17-re-singleplayer.md) indica as tarefas concluídas e as pendentes.

## Como evitar a repetição de testes

- Confirmar a versão carregada pela linha `BuildIdentity` de RealismExtensions. O XML de várias compilações indica o mesmo número. O identificador de RealismCompat pertence a outro mod.
- Conferir se já existe resultado da mesma versão na mesma condição. Se existir, analisar esse registro antes de pedir outra sessão. Só pedir novo teste quando houver uma pergunta que o material existente não responde.
- Manter uma única versão indicada no roteiro do jogador. Ao mudar de versão, atualizar na mesma revisão o estado do projeto, o resultado anterior, o roteiro e a tarefa correspondente no plano. Separar dados observados em jogo de resultados simulados.
- Registrar a primeira divergência e a ação que ela determina. Evitar pedir que o jogador transcreva medições presentes no log. Remover dados pessoais dos resumos destinados ao repositório público.

## Termos usados no projeto

| Termo | Significado |
|---|---|
| TDP ou PTO | Tomada de potência. O código e o console usam a sigla inglesa PTO. |
| MAIN | Malha principal de altura do terreno. A palavra `main` em minúsculas também identifica o ramo principal do Git. |
| FINE | Camada de deslocamento fino do terreno. Um código dessa camada não informa sozinho a profundidade em metros. |
| Diário | Registro das alterações de altura confirmadas e de suas referências originais. |
| Recorte | Conjunto local de 5×5 células comparadas antes e depois de carregar uma carreira. |
| Par | Histórico e diário pertencentes à mesma gravação. O arquivo de observações FINE é adicional. |

[Contexto original de setembro, em inglês](../archive/2026-12-17/CONTEXT.md)
