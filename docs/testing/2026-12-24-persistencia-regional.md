# O sulco sumiu ao reabrir a partida

**RE TESTE 0.0.1.7 · Uso exclusivo em cópia descartável, em modo individual.** A reposição é manual e vale para a sessão. Não existe reversão por tempo. O FS25 pode guardar alterações se houver salvamento. A carreira principal deve continuar com o RE CARREIRA 0.0.1.1.

## Como verificar a faixa que já foi salva

1. Feche o jogo. Preserve uma cópia completa da pasta do slot logo após a passagem, antes de qualquer novo salvamento. Use uma duplicata descartável desse slot. O arquivo `realismExtensionsFineRegional.xml` precisa acompanhar o restante do save. Não misture arquivos de partidas diferentes.
2. Deixe um único `FS25_RealismExtensions.zip` em `mods`. Selecione **RE TESTE 0.0.1.7**, desative o salvamento automático e abra a duplicata. Aguarde cerca de 15 segundos com o jogo em execução. O RE compara os registros com o solo atual.
3. Entre num veículo parado na mesma parcela própria, de preferência a 10–20 m da faixa. Não trabalhe o solo nem passe sobre a faixa antes do comando. Afaste ajudantes e outras máquinas da área. Observe a faixa antes da reposição.
4. Digite **uma vez** no console e feche o console.

   ```text
   reTerrainTrial fineRestore COPY
   ```

5. Aguarde parado até o aviso final. Milhares de células podem levar mais de um minuto. O aviso de início confirma que há uma seleção. O aviso final informa quantas foram conferidas. Compare o relevo sob a mesma luz e câmera. Depois do aviso de conclusão, pode cruzar a faixa devagar para observar a roda. **Saia sem salvar**, mesmo se o resultado for bom.

O RE não detecta se a partida é uma cópia. O comando de célula única e a prévia antiga são ensaios diferentes. Não os execute nesta sessão. O arquivo dos recortes pequenos pode estar vazio.

| Mensagem | Significado |
| --- | --- |
| `REGIONAL_LOAD_IN_PROGRESS` | A comparação está em andamento. Aguarde o fim da leitura antes de usar o comando. |
| `FRESH_RELOAD_REQUIRED` | Houve passagem registrada ou trabalho. Saia sem salvar e use a duplicata original. |
| `NO_CLEAR_LOCAL_RESET_CELLS` | Não há seleção elegível nas proximidades. Distância, contato, acesso ou ausência de valores compatíveis podem impedir a reposição. |
| `REGIONAL_SAVE_REQUIRED` ou `REGIONAL_SOURCE_CHANGED` | O RE não confirmou os arquivos de origem. Preserve o backup. |
| `FINE_RESTORE_ARMED` | A seleção está pronta. O campo `cells` indica o total previsto. `skipped` conta candidatos excluídos pela seleção local. |
| `PASS_REGIONAL_CODES_PHYSICAL_UNVERIFIED` | Os códigos selecionados foram verificados. O jogo ainda precisa demonstrar o efeito visual e físico. |
| `STOP` ou aviso de interrupção | A faixa pode estar parcialmente modificada. Saia sem salvar e descarte a duplicata. |

Para consultar o andamento, use `reTerrainTrial fineReplayStatus`. Para parar, use `reTerrainTrial cancel`. Cancelar interrompe as próximas escritas e deixa os valores já aplicados. Se o jogo fechar ou salvar durante o procedimento, descarte a duplicata.

## O que o registro do dia 24 comprovou

O primeiro ensaio executou o comando de ida e volta em uma célula. O valor passou de 32 para 0 e voltou a 32. A consulta de colisão da camada fina não retornou altura. Esse ensaio não deveria deixar um sulco.

Na segunda sessão, houve passagem em campo, salvamento bem-sucedido e recarga. A análise usa a compilação de teste da execução [51546730874](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/51546730874).

| Etapa | Evidência |
| --- | --- |
| Antes de salvar | `nativeLowered=0`, `mainSettledDown=0`, nenhum passe de implemento registrado. O RE não confirmou rebaixamento novo da malha principal. |
| Salvamento | O par de arquivos principais foi validado. A amostra pequena ficou com zero recortes. O arquivo regional guardou **3.441 células em 103 blocos**. |
| Recarga | As 3.441 células foram lidas. 370 valores coincidiram e **3.071 divergiram (89,25%)**. Não houve falha de leitura nem mudança do bit superior. |
| Primeiras oito divergências | Todas passaram de 0 para 32 em pontos vizinhos. O log não discrimina os outros 3.063 pares de valores. |
| Comportamento da 0.0.1.6 | A comparação descartava as divergências da memória ativa. Somente as 370 coincidências entraram no conjunto que podia ser salvo novamente. A edição não reaplicava a faixa. |

As 370 coincidências podem incluir solo que já estava neutro. A porcentagem se refere às células observadas, não à proporção de sulcos perdidos. A amostra pequena dependia de uma passagem previsível num quadrado de 5 × 5. Uma tentativa expirou, outra teve novo contato durante a estabilização e a terceira não terminou antes do salvamento.

O ponto da divergência está entre a última conferência no salvamento e a leitura da camada nativa na recarga. Os dados não distinguem se o FS25 omitiu a camada ao gravar, reinicializou o mapa ao carregar ou se houve intervenção de outro componente. Os avisos do ModMixer sobre atrito de roda não demonstram limpeza da malha.

### Três caminhos diferentes

- **Altura principal (MAIN).** A edição de pesquisa inicia em observação. O perfil de escrita autorizado separadamente limita o rebaixamento a cinco níveis por ponto ou dez no perfil forte. Esses limites não explicam a divergência da malha fina na sessão analisada.
- **Relevo fino (FINE).** O RE lê a camada `terrainDisplacement`. A malha do teste tinha 12,5 cm por célula. O valor não é uma profundidade em centímetros. A hipótese de reinicialização em 32 é coerente com os oito exemplos e com a [auditoria do Wet Weather Ruts](../research/2026-12-11-wwr-fine-density-and-live-main-acceptance.md). Um valor 32 também pode corresponder a uma mudança legítima.
- **Desenho do pneu.** O RE observa os pontos de `TireTrackSystem` em memória. A gravação regional não contém esse desenho. O comando não o redesenha. Uma marca pode perder a textura mesmo se o relevo voltar.

## O que mudou no código

O [registro regional](../../scripts/terrain/TerrainFineRegionalCapture.lua) abre a versão 1 e grava a versão 2 com as referências ausentes separadas das leituras atuais. A nova versão revalida o mapa, o par de arquivos, a propriedade e os códigos. Trabalho agrícola, inclusive a baixa velocidade, invalida a área afetada. Uma passagem medida pode substituir registros antigos. O limite continua em 512 blocos de 8 × 8. Esse registro cobre uma parte das marcas observadas em solo úmido, sem varredura do mapa inteiro.

A [reposição](../../scripts/terrain/TerrainFineRegionalRestore.lua) exige o comando manual. O RE seleciona blocos próximos em um raio máximo de 30 m na parcela própria, respeitando margens e a exclusão de contatos. Altera apenas os seis bits inferiores quando voltaram a 32 e o bit superior coincide. Não utiliza a amostra de outro ponto para inventar altura. A posição da faixa, o estado do solo e os controles de segurança podem reduzir a seleção.

A cada quadro, o RE altera no máximo oito células individualmente. Confere o endereço e o valor de cada uma, lê a vizinhança de 5 × 5 e verifica os blocos com borda em três leituras espaçadas. Um retorno incompleto interrompe a escrita. Quando o jogo não devolve nenhum dos três campos, o RE exige confirmação independente da área e do valor. Ao fim, percorre todos os alvos para conferir os códigos e a estabilidade da altura principal.

### Como avaliar o resultado

- **Relevo e resposta da roda retornaram.** A reposição regional merece avançar para a ativação por carreira com opção de desligar e proteção contra cultivo.
- **Só o relevo visível retornou.** A colisão precisa de validação independente. O desenho dos pneus continua separado.
- **Os valores foram confirmados e a faixa continuou plana.** O código da camada, sozinho, não bastou para esse cenário. A prioridade passa à altura principal para os sulcos físicos.
- **O comando foi recusado.** Não houve comprovação sobre o efeito da escrita.

Os testes locais substituem o motor e a API XML. Na simulação com as contagens do registro, as 3.071 diferenças foram configuradas como retornos a 32. As 370 células preservadas ficaram intactas. Os testes também cobrem mudança de propriedade, contato, cultivo lento, resposta parcial, arquivo trocado, alteração vizinha e perda tardia. O resultado visual e a física desta versão ainda não foram verificados no FS25.

[Teste de persistência](../../tests/terrain_fine_regional_persistence_harness.lua) · [Teste do comando](../../tests/terrain_fine_regional_restore_harness.lua)
