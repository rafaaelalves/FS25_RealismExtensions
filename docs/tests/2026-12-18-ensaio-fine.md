# O que aconteceu com a célula de terreno no teste de 18/12

**Histórico da #2160.** A [análise seguinte](2026-12-19-fine-sem-retorno.md) esclareceu a escrita. Não repetir as versões desta página.

**A tentativa chegou ao motor do FS25. O resultado da escrita ficou indeterminado.** A #2160 interrompeu o ensaio antes da operação inversa. A #2161 registra separadamente o retorno do motor e a leitura do valor que ficou na célula. Ainda não há um resultado da #2161 no jogo nos arquivos desta análise.

[Instruções para quem joga](../project/CURRENT_HANDOFF.md) · [Alteração analisada](https://github.com/rafaaelalves/FS25_RealismExtensions/commit/097f5675aa64ab8173a79f804cde38d6655a10f7) · [Código da verificação](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/097f5675aa64ab8173a79f804cde38d6655a10f7/scripts/terrain/TerrainFineDensityProbe.lua#L77-L107)

## O que os registros mostram

Sessão de 18/12/2026, FS25 1.26.0.0, Estância São Carlos. Os números indicam linhas do `log.txt` recebido. Os arquivos brutos ficam fora do repositório.

| Linhas | Observação | Consequência |
|---|---|---|
| 1794–1800 e 2208–2210 | RE `4ca2114`, execução `50149181368` (#2160), RC 0.2.0.16 `5500f9e`. Histórico e diário formam um par. | A sessão antecede a mudança na escrita. |
| 2180–2185 | O diário de alturas MAIN recuperou oito referências e rejeitou zero. A malha fina FINE tem 16.384 células por lado, espaçamento de 12,5 cm e seis canais. | As oito referências e as zero células do histórico mecânico na linha 1798 são medidas distintas. |
| 2183–2184 | No recorte `10292:11208`, 14 células voltaram ao código anterior, sem conflitos. No recorte `10213:11214`, 14 voltaram e 11 divergiram. | O segundo recorte inteiro foi excluído. Nenhum dos dois tinha prova independente de deslocamento físico. São as mesmas amostras de 17/12, sem somar novamente as perdas. |
| 2195, 2200 e 2238 | Arquivo regional vazio, solo descongelado, nenhuma passada de trabalho registrada no resumo. | A amostra local de 5×5 veio do arquivo de observações pontuais. O arquivo regional vazio não a invalida. |
| 2240–2244 | Uma entrada de console correta, uma seleção de célula e duas mensagens iguais de confirmação. Alvo `10290:11210`, valor 32 → 0. | Há uma única tentativa registrada. Os valores são códigos, sem conversão em centímetros. |
| 2245–2247 | `STOP WRITE_OR_RAW_READBACK_UNVERIFIED AFTER_NATIVE_ATTEMPT` às 11:11:19.488. Saída às 11:11:56.554, sem gravação observada nesse intervalo. | A interrupção ocorreu antes da verificação de estabilidade e da inversão. O tempo de espera foi suficiente. Tratar a cópia como descartável. |

As oito especializações duplicadas do CBI6800CT aparecem na inicialização (503–510). A falha `delete(nil)` em Manual Attach ocorre durante a saída (2248–2261), depois da interrupção. O `ModMixer.log` registra uma mudança na ordem dos ganchos de corte e alertas de registro de funções. Não mostra o retorno de `executeSet`, nem estabelece relação causal com a célula. Nenhuma conclusão sobre FPS decorre dessas contagens.

## Por que a #2161 muda a investigação

O único arquivo de execução alterado entre os dois commits é `TerrainFineDensityProbe.lua`. Na #2160, uma exceção, uma contagem incorreta, uma resposta diferente do alvo ou uma leitura divergente terminavam na mesma mensagem. O diagnóstico antigo não permite escolher entre essas causas.

Na #2161, o primeiro valor de `executeSet` pode coincidir com os seis bits anteriores (`PREVIOUS`) ou solicitados (`TARGET`). O RE continua exigindo uma célula, o valor completo lido por `getDensityAtWorldPos` com o bit superior preservado e confirmação dos seis bits por `executeGet`. A rotina de verificação do recorte continua exigindo três leituras estáveis antes de inverter e três após a inversão. Uma interrupção após tentativa de escrita impede novas tentativas na sessão.

**Verificação independente em Lua 5.4.** Usei o [teste de integração](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/097f5675aa64ab8173a79f804cde38d6655a10f7/tests/terrain_fine_reload_roundtrip_harness.lua) em cópias temporárias das duas versões. Mantive as contagens dos dois recortes, simulei o alvo `10290:11210` com 32 → 0 → 32, sem medição física, e variei a resposta do motor. A distribuição das outras células é sintética. Cada linha foi exercitada nas duas versões.

| Comportamento simulado | #2160 | #2161 |
|---|---|---|
| Grava e devolve o código anterior | Parada genérica | Ciclo completo |
| Grava e devolve o código solicitado | Ciclo completo | Ciclo completo |
| A célula permanece inalterada | Parada genérica | `RAW_READBACK_UNVERIFIED` |
| A chamada lança uma exceção | Parada genérica | `SET_EXCEPTION` |
| A contagem indica duas células | Parada genérica | `SET_PIXEL_COUNT_UNVERIFIED` |
| A resposta numérica é desconhecida | Parada genérica | `SET_RETURN_UNRECOGNIZED` |
| A resposta está ausente | Parada genérica | `SET_RETURN_UNRECOGNIZED` |

A hipótese do retorno anterior reproduz o erro e outras cinco condições também o reproduzem. Não há evidência suficiente para atribuir a causa real à primeira hipótese. Os 103 testes originais da #2161 passaram localmente. O [fluxo #2161](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/50313367246) passou no GitHub. O ZIP interno conferido tem SHA-256 `4ec430024e18b36500d2506f268deab00ab63fc0709b5e8999a3cded9ba7f937`. A identidade, os scripts Lua de execução, o ícone e o descritor correspondem ao código esperado.

## Como decidir com o próximo log

1. Conferir `BuildIdentity` do RE e separar os carregamentos. Se aparecer `4ca2114`, o arquivo continua sendo da versão antiga. Se aparecer outro SHA, conferir o código antes de classificar.
2. Sem `ARMED`, procurar a primeira recusa, par, recorte, titularidade e posição. Sem tentativa de escrita, não atribuir falha ao motor.
3. Com `RE FineSetter`, comparar `before`, `target`, `receipt`, `setArea`, `setTotal`, `raw`, `getSum`, `getArea`, `getTotal` e `verifiedRaw`. Identificar se a falha ocorreu na ida, no intervalo ou na volta. Se houver `STOP`, reproduzir a primeira divergência em Lua antes de pedir novo ensaio.
4. Com duas leituras coerentes e `PASS_RAW_ROUNDTRIP_PHYSICAL_UNVERIFIED`, encerrar a dúvida sobre o ciclo de códigos nessa amostra. Avançar para a medição de relevo, contato e aparência. Não repetir o ensaio de códigos nem autorizar restauração em lote com esse resultado.
