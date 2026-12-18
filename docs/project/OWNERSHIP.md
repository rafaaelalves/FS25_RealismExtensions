# Responsabilidades dos mods

Esta matriz orienta as decisões do RE. Se a implementação divergir, resolver a diferença antes de ampliar a funcionalidade. Para substituir uma responsabilidade existente, registrar a decisão de arquitetura em [decisões](../decisions/) antes de implementar.

## Tomada de potência

| Função | Responsável | Papel do RE |
|---|---|---|
| Modo, relação efetiva da TDP, acelerador manual e painel | RE, TDP V1.6 | Controlar e publicar o estado. Há um adaptador para o jogo base. |
| Conversão da relação para MR e RMS | RealismCompatibility (RC) | Fornecer o estado da TDP ao RC. |
| Carga mecânica, torque e combustível | MoreRealistic (MR) ou GIANTS | Respeitar a carga existente, sem acrescentar carga sintética. |
| Desgaste e falhas da caixa e da embreagem | RealisticMechanicalSystems (RMS), quando ativo | Consultar os efeitos já calculados. |
| Controle alternativo Dynamic PTO | Dynamic PTO, em outra configuração | Usar apenas um controlador. Com a TDP nativa do RE, manter Dynamic PTO desativado. |

## Rodas, solo e colheita

| Função | Responsável | Papel do RE |
|---|---|---|
| Transmissão e caixa de marchas | MR | Consumir o estado. |
| Tração e atrito | MR e Mud, coordenados pelo RC | Consumir a resposta física. |
| Umidade, lama, afundamento, resistência e atolamento | MudSystemPhysics | Usar o estado local no cálculo de relevo. |
| Desgaste e raio estrutural dos pneus | Reifenverschleiss e RC | Consumir os valores normalizados. |
| Compactação agronômica persistente | SoilCompaction | Preservar a simulação existente. |
| Degradação de subsistemas mecânicos | RMS | Consultar o estado. |
| Processamento da colheita | RealisticHarvesting | Integrar apenas quando houver necessidade demonstrada. |
| Sulcos geométricos provocados por patinagem e arraste | RE em pesquisa | Confirmar a altura e recuperar somente alterações atribuíveis ao RE. |
| Rastros de IA e implementos | True AI Tracks em configurações externas | Avaliar substituição. Manter True AI Tracks desligado na comparação isolada do RE. |

## Assuntos fora do primeiro lançamento

| Função | Referência atual | Decisão |
|---|---|---|
| Interação com culturas por velocidade, carga e umidade | Jogo base ou FarmKit | Pesquisar depois. |
| Dano à vegetação fora do campo | Vários mods | Avaliar separadamente. |
| Sujeira das rodas e partículas de lama | Mud | Evitar duplicação. |
| Poeira de implementos e borrifo em estrada | FarmKit | Avaliar depois. |
| Som espacial do motor | FarmKit, integração com soundExpansion em aberto | Auditar antes de alterar. |
| Derramamento de carga | RealPhysics LoadSpill | Manter externo. |
| Painel unificado de realismo | Sem responsável único | Possível consumidor de estados existentes. |

ModFixes mantém correções independentes para versões específicas de outros mods. O RE não depende dele. Consulte o [estado do projeto](PROJECT_STATUS.md) para a combinação usada em cada teste.
