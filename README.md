# RE TESTE • 0.0.1.2

Apenas para uma cópia descartável em modo individual. Mesmo em observação, esta edição pode gravar arquivos auxiliares. Nunca carregar a carreira principal com ela. A sessão começa sem autorização para escrever a altura. [Correção do último nível de acabamento e limites](docs/testing/2026-12-23-acabamento-power-harrow.md). A persistência visual da malha fina e o comportamento no FS25 continuam em aberto.

Feche o jogo antes de trocar o arquivo FS25_RealismExtensions.zip. Mantenha uma única edição na pasta mods e confira o título na seleção. A remoção de um mod não desfaz alterações antigas de altura. Antes de mudar uma carreira existente, guarde uma cópia integral da pasta.

---

## Documentação anterior a 23/12/2026

# FS25 Realism Extensions · diagnóstico de leitura do terreno

**Use apenas uma cópia descartável em modo individual.** Guarde o backup completo fora da pasta do jogo. O diagnóstico é automático. Não execute comandos de terreno nem salve a cópia.

[Qual ZIP usar, como testar e o que enviar](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/docs/re-singleplayer-release-2026-12-17/docs/project/CURRENT_HANDOFF.md) · [Estado do projeto](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/docs/re-singleplayer-release-2026-12-17/docs/project/PROJECT_STATUS.md)

## O que este ramo testa

Na #2163 o FS25 confirmou a sequência 32 → 0 → 32. As três medições físicas da malha fina ficaram indisponíveis. Esse ensaio de escrita está encerrado.

O [diagnóstico de leitura](docs/superpowers/specs/2026-12-22-fine-ray.md) usa os recortes que a carreira já contém. Compara a altura principal e os dois raios nos mesmos pontos, ao carregar e após cinco segundos de simulação. Registra os motivos de falha sem alterar o terreno ou o formato da carreira. A persistência visual dos sulcos e o contato com a roda permanecem em investigação.

## Desenvolvimento

O [fluxo de compilação](.github/workflows/build.yml) valida os arquivos, executa os testes e monta o ZIP. O código e os recursos do projeto devem ser próprios. Consulte as [decisões](docs/decisions/) e [auditorias](docs/audits/).

Os documentos herdados do ramo de terreno, inclusive a [apresentação anterior](docs/archive/2026-12-19/README-terrain.md), preservam o histórico de pesquisa. Para acompanhar a primeira versão pública, siga o [plano em português](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/docs/re-singleplayer-release-2026-12-17/docs/superpowers/plans/2026-12-17-re-singleplayer.md).
