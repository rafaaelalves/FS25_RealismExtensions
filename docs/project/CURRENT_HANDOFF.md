# Teste de terreno no FS25 · #2163

**Depois de testar a #2163, envie apenas o `log.txt` completo.** Se já tiver esse registro, envie-o sem repetir o teste. Em 22/12 o jogo carregou a #2162, que parou depois de alterar uma célula. Descarte a cópia usada. O próximo teste mede se o RE consegue desfazer a alteração sem mudar a vizinhança.

## Antes de abrir o jogo

1. Faça **uma nova cópia descartável da pasta inteira do backup anterior à #2160**. Mantenha o backup e a carreira original intactos. Se não tiver o backup, pare aqui e avise.
2. Com o jogo fechado, guarde o RE anterior fora de `mods`. Coloque só o novo `FS25_RealismExtensions.zip` em `mods`, **sem descompactar o mod**. Se usar o [pacote externo do GitHub da #2163](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/50434855257/artifacts/17287613639), extraia dele apenas o ZIP do mod. Mantenha o RC, o Mud e os demais mods como em 22/12.
3. **Confirme o ZIP da pasta `mods` antes de abrir a carreira.** No Windows, clique com o botão direito no arquivo e abra **Propriedades**. Em **Tamanho**, leia os bytes entre parênteses. O valor esperado é **439.534 bytes**. A #2162 tem 439.035 bytes. Ignore o campo “Tamanho em disco”. O número 0.0.1.0 no jogo é igual nas duas versões.
4. Se o tamanho divergir, pare antes de testar. Confira se há uma pasta descompactada com o mesmo nome, outro ZIP do RE ou um sufixo como `(1)` no arquivo baixado. Se precisar de ajuda, envie o tamanho encontrado.

## Uma tentativa

1. Desative o salvamento automático. Abra **somente a cópia** no modo individual. Aguarde o carregamento. Fique no trator parado na mesma posição. Não ative outro modo de terreno.
2. Digite uma vez no console o comando abaixo. A palavra `COPY` confirma que você preparou a cópia. O RE não cria uma para você e pode parar antes de desfazer a alteração.

   ```text
   reTerrainTrial fineRawRoundTrip COPY
   ```

3. Feche o console e aguarde dez segundos com o jogo rodando, sem dirigir. **Saia sem salvar e descarte a cópia**, inclusive se houver erro ou recusa. Não repita o comando.
4. Antes de abrir o FS25 de novo, copie `Documentos/My Games/FarmingSimulator2025/log.txt` e envie aqui, em privado. Não precisa interpretar o log, enviar o ModMixer, procurar um sulco ou gravar vídeo.

[Análise de 22/12 e identificação dos pacotes](../tests/2026-12-22-identificacao-re.md) · [Estado do projeto](PROJECT_STATUS.md)
