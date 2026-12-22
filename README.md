# FS25 Realism Extensions

O Realism Extensions (RE) adiciona controle da tomada de potência (TDP) e investiga como manter e recuperar sulcos no Farming Simulator 25.

**Para quem está testando** — [Resultado atual e orientações para o jogador](docs/project/CURRENT_HANDOFF.md). Consulte essa página antes de usar uma compilação experimental. Os comandos dos relatórios anteriores pertencem às respectivas sessões.

## O que funciona hoje

A versão de desenvolvimento da `main` traz a TDP V1.6 ligada e o terreno desligado. O ramo experimental permite ensaios de terreno em cópias descartáveis. Ambos exibem `0.0.1.0` no jogo. Identifique a compilação pelo registro `BuildIdentity` do RE no `log.txt`.

**A primeira versão pública ainda está em desenvolvimento.** O objetivo é jogar em modo individual com a TDP disponível desde o início e escolher em cada carreira se deseja ativar o terreno. Ainda precisamos comprovar que os sulcos sobrevivem à recarga, respondem ao preparo do solo e permitem semear. O controle por carreira e o aviso de backup estão planejados.

- [Estado e evidências](docs/project/PROJECT_STATUS.md) reúne as versões, a última sessão e as limitações.
- [Etapas até o lançamento](docs/project/ROADMAP.md) mostra o que falta e quais pesquisas ficam para depois.
- [Índice técnico](docs/README.md) reúne a arquitetura, as responsabilidades e os testes.

## Relação com os outros mods

O RealismCompatibility (RC) fornece ao RE dados de rodas e solo e adapta a TDP aos mods de física e manutenção. O RE usa esses dados para calcular alterações de relevo. Tração e afundamento continuam com MoreRealistic e MudSystemPhysics. ModFixes reúne correções independentes.

O projeto estuda outros mods para entender o comportamento esperado e desenvolve suas próprias soluções. Não copie código nem recursos de terceiros. Consulte as [decisões](docs/decisions/) e [auditorias](docs/audits/).

## Desenvolvimento

Para atualizar um clone sem alterações locais na linha principal, execute

```bash
git fetch origin --prune
git switch main
git pull --ff-only origin main
```

O [fluxo de compilação](.github/workflows/build.yml) define os ramos e eventos que disparam testes. Alterações restritas à documentação são ignoradas pelos gatilhos automáticos. Cada execução completa verifica Lua, XML, recursos e estrutura do ZIP, grava o identificador da compilação e publica um artefato com o ZIP do mod e sua soma SHA-256 por 30 dias. A validação no jogo é uma etapa separada.
