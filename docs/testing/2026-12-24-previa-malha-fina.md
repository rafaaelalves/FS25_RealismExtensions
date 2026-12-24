# Prévia da marca de roda após a recarga

**RE TESTE 0.0.1.6 · Somente em cópia descartável, em modo individual.** Quem está começando uma carreira deve usar [RE CARREIRA 0.0.1.1](https://github.com/rafaaelalves/FS25_RealismExtensions/tree/safe/pto-career-2026-12-23). Não há pedido de novos logs.

O comando opcional repõe temporariamente os valores de uma marca já registrada. Dá para comparar o mesmo pedaço de solo antes, durante e depois da prévia. O jogo pode não exibir diferença mesmo que os valores tenham sido escritos. O comando não cria uma marca em terreno sem histórico.

## Como observar na cópia

1. Guarde o backup completo fora do jogo. Use uma cópia descartável com os arquivos originais do RE e a marca registrada antes da recarga. Desative o salvamento automático para o ensaio. Não combine com outros comandos de terreno.
2. Na cópia usada nos ensaios anteriores da Estância São Carlos, o centro do recorte elegível ficava em **X 262,56 e Z 377,06** nas coordenadas internas do jogo. O quadrado tem cerca de **63 cm de lado**. A posição muda em outros registros. O RE procura o recorte elegível mais próximo.
3. Antes de trabalhar o solo ou passar de novo sobre a marca, pare com o veículo na mesma parcela própria, a cerca de 10 a 20 m do recorte. Afaste as demais máquinas, levante o implemento e enquadre a faixa na câmera. Não mova o veículo durante a prévia.
4. Digite uma vez no console e feche o console para o tempo do jogo avançar.

   ```text
   reTerrainTrial finePatchPreview COPY
   ```

5. Com a operação aceita, o console mostra a quantidade de células e o centro do recorte. Aguarde o aviso para observar por **15 segundos de jogo**. A montagem e a reversão levam tempo adicional. Com 14 células são pelo menos 24 segundos ao todo. Ao receber a confirmação dos valores iniciais, **saia sem salvar**.

### Se a operação parar

- Uma recusa antes de começar deixa o solo intacto. A causa pode ser ausência do registro, acesso à parcela, contato próximo, cultivo ou divergência na recarga. Não force a operação.
- Para encurtar uma prévia em andamento, use `reTerrainTrial cancel`. O RE espera a última mudança se estabilizar e tenta desfazer em ordem inversa apenas o que aplicou. Aguarde o resultado. Para consultar o estado, use `reTerrainTrial fineReplayStatus`.
- Se surgir um aviso de interrupção, ocorrer salvamento ou o jogo fechar durante o processo, **descarte a cópia**. Uma alteração parcial pode ter ficado no solo. O mod não impede o jogo de salvar e não desfaz alterações quando a referência perde a validade.

## O que foi verificado

Os registros anteriores mostram 14 células perdidas num recorte sem conflito e 14 em outro com 11 divergências. A versão anterior confirmou no FS25 a ida e a volta de **uma** célula. Os resultados abaixo são de simulação local com a interface do jogo substituída.

| Cenário | Resultado |
| --- | --- |
| Recorte sintético com 14 perdas e 11 controles | 14 reposições e 14 reversões. Todos os 25 valores iniciais conferidos |
| Recorte com 11 divergências | Nenhuma escrita |
| Uma das 14 mudanças já preservada pelo jogo | 13 reposições e 13 reversões. A célula preservada ficou intocada |
| Quatro passagens distintas extraídas dos registros | 10, 15, 5 e 15 reposições, seguidas das respectivas reversões |
| Alteração de altura, contato, cultivo, mapa ou arquivos trocados e resposta incompleta do motor | Interrupção sem nova tentativa |

Para as quatro passagens, os valores alterados vieram dos registros. As células ausentes, a perda na recarga e o comportamento da API foram simulados. Essas passagens e os dois recortes da recarga pertencem a observações distintas. Os arquivos pessoais não acompanham o teste. Para reproduzir os casos sintéticos, execute `lua5.4 tests/terrain_fine_reload_roundtrip_harness.lua` na raiz do ramo.

## Limites técnicos

- Uma tentativa por sessão, em um único recorte de 5 × 5 células. A prévia exige pelo menos duas perdas confirmadas. O alcance máximo é de 30 m e a margem de segurança da parcela pode reduzi-lo.
- A operação usa apenas os seis bits inferiores de cada valor. O RE confere o par de arquivos de histórico e geometria antes de cada escrita. A releitura pode causar pausas em históricos grandes. Não há conversão estimada em metros.
- Antes e depois de cada alteração, o RE verifica o recorte completo. Cada etapa exige mais três leituras estáveis separadas por pelo menos 100 ms. Se os três campos de retorno do motor estiverem ausentes, a área de uma célula e a leitura exata precisam ser confirmadas de forma independente. Um retorno parcial bloqueia a operação.
- O resultado `PASS_PATCH_RESTORED_PHYSICAL_UNVERIFIED` confirma a volta dos valores originais e a estabilidade da altura principal. Quando havia leitura de colisão inicial, ela também deve voltar à tolerância prevista. O resultado não comprova aparência, resposta das rodas ou persistência física.

A restauração automática permanece bloqueada. O critério para avançar na camada fina é o jogo reproduzir a marca e a resposta física no mesmo local. Se a mudança ficar restrita aos códigos, a recuperação da altura principal com implementos continua como caminho jogável experimental, sem prometer persistência da camada fina.

[Retorno à faixa](2026-12-24-retorno-malha-fina.md) · [Arado com rolo e recuperação em diagonal](2026-12-24-arado-rolo-diagonal.md)
