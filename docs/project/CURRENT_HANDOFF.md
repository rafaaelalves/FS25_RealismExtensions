# Teste do terreno no FS25 · 18/12/2026

**O que enviar aqui** — basta o `log.txt` completo da sessão com a **#2161**. Copie o arquivo logo após sair, antes de abrir o jogo outra vez. O `ModMixer.log` é opcional. Pode enviar mesmo se aparecer erro. Não precisa procurar linhas, mandar a carreira, gravar vídeo ou interpretar o resultado.

**Se já fez o teste com a #2161, encerre aqui.** Os registros da #2160 já foram analisados. O comando estava correto. A versão anterior parou sem informar se o jogo escreveu o valor. A #2161 separa a resposta do jogo da leitura do terreno.

## Se ainda não fez o teste com a #2161

1. **Use uma cópia nova da pasta inteira do backup anterior ao teste da #2160.** Descarte a cópia usada na tentativa anterior. Mantenha a carreira original e o backup intactos. Se o backup não existir mais, pare aqui e avise. Não é preciso cultivar outra área.
2. Com o jogo fechado, guarde o ZIP anterior fora de `mods`. Baixe o [artefato oficial da #2161](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/50313367246/artifacts/17233664754). Extraia **só o pacote externo** e coloque `FS25_RealismExtensions.zip` fechado em `mods`. Se já recebeu esse ZIP interno, use-o diretamente. Deixe uma única cópia do RE e mantenha os outros mods como estavam.
3. Desative o salvamento automático. Abra **apenas a cópia** em modo individual. Aguarde a fazenda terminar de carregar. Fique no trator parado, na mesma posição do último teste. Não dirija, cultive ou ative outro modo de terreno.
4. Abra o console e digite **uma única vez** o comando abaixo. Ele tenta alterar uma célula e devolver seu valor original. Em caso de falha, a alteração pode permanecer. A palavra `COPY` não cria uma cópia.

   ```text
   reTerrainTrial fineRawRoundTrip COPY
   ```

5. Aguarde dez segundos com o jogo rodando. **Saia sem salvar**, mesmo se o comando for recusado. Não repita o comando. Descarte a cópia de teste.
6. Envie aqui o arquivo `Documentos/My Games/FarmingSimulator2025/log.txt`. Se o jogo salvou automaticamente ou se o trator estava em outra posição, acrescente uma frase contando isso. Não publique o log em uma issue aberta, pois ele pode conter caminhos pessoais.

O teste mede a escrita e a restauração de um valor. Você não precisa enxergar um sulco ou passar a roda por cima dele.

[Resultado da sessão anterior e análise da mudança](../tests/2026-12-18-ensaio-fine.md) · [Estado do projeto](PROJECT_STATUS.md)
