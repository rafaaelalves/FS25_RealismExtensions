# Teste de terreno no FS25 · #2163

**Envie apenas o `log.txt` completo da sessão com a #2163.** Se já fez esse teste, basta enviar o arquivo. A #2162 confirmou a escrita de 32 para 0. A pergunta agora é se o RE consegue devolver o valor 32 sem mudar as células vizinhas. As versões anteriores já cumpriram seu papel.

## Antes de abrir o jogo

1. Faça **uma nova cópia descartável da pasta inteira do backup anterior à #2160**. Mantenha o backup e a carreira original intactos. Descarte a cópia da #2162, que pode ter ficado alterada. Se não tiver o backup, pare aqui e avise.
2. Com o jogo fechado, guarde o RE anterior fora de `mods`. Coloque só o novo `FS25_RealismExtensions.zip` em `mods`, **sem descompactar o mod**. Se usar o [pacote externo do GitHub da #2163](https://github.com/rafaaelalves/FS25_RealismExtensions/actions/runs/50434855257/artifacts/17287613639), extraia dele apenas o ZIP do mod. Mantenha os demais mods como estavam.

## Uma tentativa

1. Desative o salvamento automático. Abra **somente a cópia** no modo individual. Aguarde o carregamento. Fique no trator parado na mesma posição. Não ative outro modo de terreno.
2. Digite uma vez no console o comando abaixo. A palavra `COPY` confirma que você preparou a cópia. O RE não cria uma para você e pode parar antes de desfazer a alteração.

   ```text
   reTerrainTrial fineRawRoundTrip COPY
   ```

3. Feche o console e aguarde dez segundos com o jogo rodando, sem dirigir. **Saia sem salvar e descarte a cópia**, inclusive se houver erro ou recusa. Não repita o comando.
4. Antes de abrir o FS25 de novo, copie `Documentos/My Games/FarmingSimulator2025/log.txt` e envie aqui, em privado. Não precisa interpretar o log, enviar o ModMixer, procurar um sulco ou gravar vídeo.

[O que a #2162 mostrou e o que mudou](../tests/2026-12-19-fine-sem-retorno.md) · [Estado do projeto](PROJECT_STATUS.md)
