# FS25 Realism Extensions · ensaio de terreno

**Use apenas uma cópia descartável em modo individual.** Esta versão experimental pode alterar o terreno. Guarde um backup completo fora da pasta do jogo. O comando de teste não cria uma cópia e pode parar antes de desfazer a alteração.

[Qual ZIP usar, como testar e o que enviar](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/docs/re-singleplayer-release-2026-12-17/docs/project/CURRENT_HANDOFF.md) · [Estado do projeto](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/docs/re-singleplayer-release-2026-12-17/docs/project/PROJECT_STATUS.md)

## O que este ramo testa

Na #2162 o FS25 alterou o valor de uma célula da malha fina de 32 para 0. O jogo deixou vazios os três campos de retorno da escrita. O RE interrompeu o ensaio antes de devolver a célula ao valor inicial.

Aqui o ensaio reversível permite os três campos vazios se duas leituras independentes confirmarem a célula e o valor. Verifica o recorte de 5 × 5 logo depois da operação e mais três vezes em cada sentido. Uma divergência interrompe a tentativa. O registro das alturas disponíveis ajuda a investigar o efeito físico. Ainda falta demonstrar a persistência do sulco e o contato da roda.

## Desenvolvimento

O [fluxo de compilação](.github/workflows/build.yml) valida os arquivos, executa os testes e monta o ZIP. O código e os recursos do projeto devem ser próprios. Consulte as [decisões](docs/decisions/) e [auditorias](docs/audits/).

Os documentos herdados do ramo de terreno, inclusive a [apresentação anterior](docs/archive/2026-12-19/README-terrain.md), preservam o histórico de pesquisa. Para acompanhar a primeira versão pública, siga o [plano em português](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/docs/re-singleplayer-release-2026-12-17/docs/superpowers/plans/2026-12-17-re-singleplayer.md).
