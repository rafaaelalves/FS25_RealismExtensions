# Primeira versão pública do RE em singleplayer

**Decisão de produto de 17/12/2026.** Entregar TDP nativa e terreno jogável juntos, conforme a [issue #63](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/63). O jogador deve colher, preparar o solo, salvar, recarregar e semear sem perder os sulcos que deixou intactos nem recriar o estrago que acabou de reparar. O cenário de referência é um campo próprio no FS25. A versão do pacote será escolhida na preparação da candidata. TDP V1.6 identifica uma funcionalidade.

## Alternativas e escolha

- **Entrega conjunta em singleplayer**, escolhida pelo responsável. Mantém a experiência completa e exige fechar a persistência antes de publicar.
- **TDP primeiro** permitiria distribuir antes o subconjunto já usado em jogo. Deixaria de fora o objetivo principal de terreno.
- **Multiplayer na estreia** acrescentaria controle remoto, sincronização, reconexão e testes de servidor. Fica para [#46](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/46).

## Limites do produto

Aplicar a [matriz de responsabilidades de main](../../project/OWNERSHIP.md). RE seleciona modo, relação e acelerador da TDP e desenha o HUD. RC adapta o estado aos especialistas. MR fornece carga e tração, Mud fornece umidade e afundamento, SoilCompaction mantém a compactação, Reifen o desgaste dos pneus e RMS as falhas. ModFixes é independente. Manter Dynamic PTO e outros escritores de terreno fora da comparação. Preservar a implementação independente, sem importar código ou recursos de terceiros.

Proposta de suporte inicial para validação em campo próprio com RC e provedor 2/2 da combinação documentada em [PROJECT_STATUS](../../project/PROJECT_STATUS.md). Sem provedor válido o terreno deve ficar inerte, com diagnóstico e sem impedir a TDP standalone nas configurações compatíveis. Não divulgar outras combinações sem teste. A IA local e implementos precisam funcionar na mesma área. Sem autorização para alterar terreno de terceiros. Reparos automáticos de NPCs, novas oficinas, duplos separados, esteiras, efeitos de superfície e TDP V2 seguem fora do caminho crítico.

## Ativação por carreira

Decisão do responsável para carreiras novas e existentes. A TDP fica disponível desde o início. O terreno começa desligado, inclusive na primeira carga de um save de pesquisa. A opção de jogo deve explicar que mudanças físicas podem sobreviver à remoção do mod e recomendar backup da pasta inteira. Cancelar mantém tudo desligado no terreno. Confirmar vale só para aquela carreira. Proponho salvar a escolha na própria pasta do save e voltar ao estado desligado se ela estiver ausente ou inválida. Ao desligar, bloquear novas alterações, respeitar a operação em andamento e manter os dados confirmados para recarga. Desligar não restaura o terreno anterior. Nunca inferir consentimento de mapa, número do slot, presença de histórico ou comando de experimento.

## Como julgar o terreno

1. **MAIN** é a altura da malha principal. Cada redução precisa de altura original, proveniência, confirmação da leitura e estabilização da colisão. O trabalho agrícola efetivo só pode devolver a profundidade confirmada no trecho coberto. A inclinação natural e edições externas prevalecem. Suspender a operação diante de divergência e impedir nova escrita ambígua. Proibido recalcular a referência a partir do sulco atual.
2. **FINE** é o deslocamento fino nativo. A perda de códigos após carregar é mensurável. A aparência e o contato da roda precisam de observação independente. Um decalque, um contador ou a mudança de um número isolado não comprovam recuperação. O ensaio de escrita reversível é descartável. A implementação de produção depende dos resultados físicos. Sem prova, manter gravação FINE automática bloqueada e o lançamento pendente se o sintoma persistir.
3. **Save íntegro** significa que o mapa, o histórico e o diário de geometria pertencem à mesma gravação. Arquivos FINE auxiliares nunca autorizam escrita por si. Recusar divergência, cópia parcial, trabalho superveniente e alteração de proprietário. Tratar saves novos, saves anteriores sem RE e a recarga de uma gravação íntegra. Não prometer reconstrução de experiências antigas sem referência confiável. Para reverter alterações físicas, restaurar a pasta completa do backup.
4. **Aceite em jogo** exige dois trechos comparáveis, um trabalhado e outro preservado. Conferir a mesma faixa antes e depois de recarregar, fotografar de posição comparável e medir contato, altura e trabalho. Concluir preparo e semear sem atolar em condições normais. Verificar que patinagem em solo realmente úmido ainda produz consequência maior que tráfego leve. Impedir escavação contínua pela IA, danos fora da área e custo crescente após estabilização.
5. **Distribuição** exige pacote único, identificado, com controles normais e sem console de pesquisa, calibração manual ou confirmação COPY. O perfil público deve bloquear terreno em rede. Proponho declarar o ZIP exclusivo de singleplayer e testar essa restrição. A sinalização atual de multiplayer no XML não comprova suporte. Conservar a TDP, seus intertravamentos e o estado do HUD após sair e retornar.

## O que depende de ensaio

O método de atualização física da malha fina, a calibração por mapa e o orçamento de desempenho devem resultar de medições. Se o motor só aceitar o código e não alterar o contato, interromper o avanço para restauração em lote. Investigar o canal físico no mesmo caso. Se os sulcos sobreviverem por outro mecanismo comprovado, dispensar o escritor FINE. O critério é o comportamento observado, com duas faixas de controle e evidência de recarga. Manter pasta de carreira original intacta durante toda a pesquisa. Não habilitar automaticamente o experimento em um save de uso normal.
