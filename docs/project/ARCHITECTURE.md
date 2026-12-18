# Arquitetura do Realism Extensions

## Como os dados chegam ao RE

Os mods especialistas calculam o estado físico. O RealismCompatibility (RC) resolve sobreposições e expõe um provedor. O RE consulta esse provedor para modelar o relevo. No sentido inverso, o RE publica o estado da tomada de potência (TDP) para o RC adaptar as relações usadas por MR e RMS. A [matriz de responsabilidades](OWNERSHIP.md) define quem controla cada função.

- [Contrato de rodas da base principal](../../scripts/api/StateContract.lua). A função `discoverProvider()` procura `RealismCompatStateProvider` no ambiente do RC. A base exige versão 2 da API e do contexto de rodas. `getWheelContext(vehicle, wheel, hints)` devolve `nil` quando os dados não são válidos.
- [Contrato de rodas do ramo de pesquisa](https://github.com/rafaaelalves/FS25_RealismExtensions/blob/097f5675aa64ab8173a79f804cde38d6655a10f7/scripts/api/StateContract.lua). A revisão examinada aceita os pares 1/1 e 2/2. Versões misturadas ou desconhecidas são recusadas. O suporte de uma interface não certifica o comportamento físico de todas as combinações.
- [Contrato da TDP](../../scripts/api/PTOContract.lua). A API de versão 1 expõe disponibilidade, estado por veículo e revisão do estado. A interface da TDP tem numeração própria.

## Terreno experimental

A malha principal (MAIN) registra altura e referência por vértice. Uma solicitação na fila não comprova que a altura mudou. O diário separa operações pendentes de alterações confirmadas. A recuperação depende de trabalho agrícola efetivo na área e de uma referência ainda válida.

A camada fina (FINE) possui observações próprias. A captura regional e os recortes de 5×5 têm finalidades distintas. O ensaio de uma célula usa o recorte local, verifica vizinhos e tenta desfazer a escrita. A validade do código lido, o aspecto do sulco e o contato da roda são três verificações diferentes. Consulte a [análise da escrita](../tests/2026-12-18-ensaio-fine.md).

## Regras para módulos

1. Declarar a função, os dados necessários e o comportamento quando estiverem ausentes. Bloquear operações dependentes de dados inválidos.
2. Permitir desativação independente. Respeitar o estado mantido por outros mods e consumir as interfaces acordadas.
3. Documentar unidades e origem de cada campo com evidência de código ou de execução. Não inferir uma unidade física a partir de um nome.
4. Registrar os diagnósticos necessários para validar cada transição. Separar alterações pretendidas das que foram observadas.
5. Descobrir veículos por eventos, reaproveitar leituras dentro do período de validade, limitar trabalho por região e por atualização e evitar repetir cálculos quando o estado não mudou.
6. Evitar percorrer a frota inteira a cada quadro, reescrever física inalterada e enviar operações de terreno sem limite.

Uma substituição de outro mod precisa de benefício demonstrável em coerência, desempenho, manutenção ou qualidade dos dados. Reduzir a quantidade de mods por si só não justifica a troca.
