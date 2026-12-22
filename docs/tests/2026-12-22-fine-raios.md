# Resultado da #2164 · a consulta da malha fina retornou zero impactos

**Ensaio parado encerrado em 22/12 às 12h51.** As 20 comparações chegaram ao motor. Nos mesmos pontos em que MAIN encontrou terreno, a consulta exclusiva de deslocamento retornou zero e nenhuma chamada de resposta. Isso explica o `NA` desta sessão. A profundidade do sulco não foi medida.

[Orientações ao jogador](../project/CURRENT_HANDOFF.md) · [Código testado](https://github.com/rafaaelalves/FS25_RealismExtensions/tree/12670ab60d9523e753bab5b272a45e80afc65236) · [Compilação](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/51099752521)

## O que o jogo registrou

FS25 1.26.0.0. A linha 1806 confirma o RE `12670ab` na execução `51099752521`. O par foi reconhecido e oito referências MAIN foram carregadas sem rejeições. Os dois recortes são os mesmos das sessões anteriores. No primeiro havia 14 perdas sem conflitos e no segundo 14 perdas e 11 conflitos. Nenhum admitia restauração física. As linhas 1803 e 2197–2200 registram essas verificações. O RC permaneceu na compilação `8710949`, com Mud 1.4.6.0. Entre os 246 nomes de mods com identificador de arquivo nas três sessões de 22/12, só o RE mudou.

| Leitura | Carga · linhas 2201–2210 | Após 5,006 s · linhas 2260–2269 |
|---|---:|---:|
| Coordenadas distintas por fase | 10 | As mesmas 10 |
| Células com código bruto 32 | 10 | 10 |
| MAIN · máscara 256, um impacto válido | 10 | 10 |
| FINE · máscara 1024, zero impactos | 10 | 10 |
| Maior diferença absoluta entre a altura principal e o raio MAIN | 0,0153 mm | 0,0153 mm |

O recorte de 5 × 5 fornece cinco pontos por fase, nos cantos e no centro. São dez posições medidas duas vezes. Os resultados coincidem por coordenada entre as duas fases. Na célula `10290:11210`, o mapa e o raio MAIN indicaram 151,3694 m em ambas. A diferença máxima da tabela compara dois métodos de leitura da malha principal no mesmo instante. Ela não mede afundamento nem variação entre fases.

As máscaras estavam presentes e separadas. O [diagnóstico de raios](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/12670ab60d9523e753bab5b272a45e80afc65236/scripts/terrain/TerrainWheelCollisionProbe.lua#L331-L407) devolveu `fineRay=NO_HIT fineY=NA fineCount=0 fineHits=0`. Isso distingue uma consulta sem impacto de uma exceção, um contador ausente ou um impacto rejeitado pela geometria. A segunda rodada não mudou o resultado. O [agendamento](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/12670ab60d9523e753bab5b272a45e80afc65236/scripts/terrain/TerrainFineDensityWitness.lua#L278-L333) termina nessa rodada. Mesmo com o jogo aberto por mais tempo, não houve novas medições pareadas. Não houve tentativa de escrita FINE nem execução de comando de terreno no registro.

## Comparação com as passagens anteriores

As sessões da [#2162](2026-12-22-identificacao-re.md) e da [#2163](2026-12-22-fine-inversao-2163.md) registraram respectivamente 30 e 15 alterações naturais em 22/12. Treze posições aparecem nas duas sessões, totalizando 32 coordenadas distintas. Nenhuma coincide com os dez pontos pareados da #2164. O ensaio artificial da #2163 compartilha uma coordenada com a #2164 e deve ser analisado separadamente. Os registros antigos guardaram apenas alturas indisponíveis. Não há contagens que permitam atribuir o mesmo motivo àquelas leituras.

A linha 425 informa que o jogo abriu a carreira de um ZIP e salvaria em uma pasta. Antes de testar persistência, verificar em cópia descartável que a pasta gravada é a fonte da recarga e que o par corresponde à nova gravação. O aviso sozinho não explica as perdas. Os erros do CBI6800CT ocorreram na inicialização e o erro do ManualAttach na saída, fora das duas rodadas.

## Decisão de desenvolvimento

- Encerrar a espera em veículo parado. Não usar altura MAIN, contato da roda ou código 32 como substituto de uma medida de deslocamento.
- Na próxima investigação, diferenciar células efetivamente alteradas pelo tráfego das vizinhas estáveis no mesmo recorte. A [observação de passagem](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/12670ab60d9523e753bab5b272a45e80afc65236/scripts/terrain/TerrainFineDensityObservation.lua#L51-L88) já mede antes, depois da saída das rodas e após estabilização. Hoje ela descarta o motivo da falha. Preservar a contagem e o motivo das consultas existentes, separando os grupos sem adicionar uma nova escrita. Verificar em Lua antes de solicitar outra sessão.
- Se os pontos alterados também derem zero impactos com o controle MAIN válido, encerrar o uso desse raio como critério de profundidade nessa configuração. Priorizar a validação do contato da roda e da aparência em faixas comparáveis, sem converter a diferença de contato em profundidade. Se houver impactos válidos, exigir correspondência com a mudança de código e estabilidade antes de estudar a recarga.
- Manter a restauração automática bloqueada. A [verificação do cultivo em Lua](2026-12-22-cultivo-diagonal.md) cobre a preservação de observações fora da área trabalhada. O aceite físico da [#63](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/63) segue aberto.

## Verificação técnica

Os 103 testes passaram localmente e no GitHub. Foram ampliados os testes do sensor e da recarga. A simulação inclui máscara sobreposta, resposta atrasada, mudança de par ou sessão, duas coletas limitadas e nenhuma escrita pelo diagnóstico. O ZIP interno da #2164 foi conferido contra a soma oficial e os arquivos do ramo. Em relação à #2163 mudam somente a identificação e os scripts `Core.lua`, `TerrainFineDensityWitness.lua` e `TerrainWheelCollisionProbe.lua`.

SHA-256 do arquivo `FS25_RealismExtensions.zip` de 440.873 bytes, `065e3ef23f3b44a0a8f8930bdfa5bbb53c5fe411c24ee4d43cfa35549a8942f0`.
