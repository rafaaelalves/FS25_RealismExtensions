# RE TESTE • 0.0.1.4

**Somente em uma cópia descartável, em modo individual.** Para a carreira principal, use [RE CARREIRA 0.0.1.1, somente TDP](https://github.com/rafaaelalves/FS25_RealismExtensions/tree/safe/pto-career-2026-12-23). Feche o FS25 antes da troca. Mantenha apenas um `FS25_RealismExtensions.zip` em `mods` e confira o título e a versão no seletor.

Guarde o backup completo fora do jogo. A sessão começa em observação e pode gravar arquivos auxiliares. Alterações de altura podem sobreviver à remoção do mod. A autorização da cópia vale só na sessão atual.

## Arado com rolo e trabalho em diagonal

Na simulação de uma faixa com três pontos de 38,91 mm, o arado com rolo recuperou nove dos dez níveis em cada ponto. Uma passada de grade rotativa completou o reparo. O perfil forte é necessário para formar sulcos dessa profundidade no cenário simulado. A edição padrão continua limitada a cinco níveis por ponto.

Ferramentas largas em diagonal agora podem trabalhar faixas que antes eram recusadas pelos cantos vazios do retângulo. O limite continua em 120 células candidatas por evento.

- [Mudanças da 0.0.1.4 e resultados](docs/testing/2026-12-24-arado-rolo-diagonal.md)
- [Como reproduzir e quais limites ainda valem](docs/testing/2026-12-23-arado.md)
- [Critério de acabamento com grade rotativa](docs/testing/2026-12-23-acabamento-power-harrow.md)
- [Ramo de teste e pendências da primeira versão](https://github.com/rafaaelalves/FS25_RealismExtensions/issues/63)

Não há nova coleta de logs solicitada. Os ensaios #2163 e #2164 já terminaram. A persistência visual da malha fina, a colisão e a resposta das rodas após reabrir a carreira ainda precisam de comprovação no FS25. A restauração automática da malha fina continua bloqueada.

## Desenvolvimento

O [fluxo de compilação](.github/workflows/build.yml) valida o código e monta o ZIP. Consulte as [decisões](docs/decisions/) e [auditorias](docs/audits/). Os procedimentos de diagnóstico das versões anteriores ficam no histórico do Git.
