# Acabamento experimental da grade rotativa no MAIN

Após recarregar a cópia da carreira, uma passada de grade rotativa cobria 55% do último desnível. Salvar e recarregar descartava esse crédito e o sulco de 3,891 mm persistia no ensaio.

O observador de carreira agora considera o acabamento integral ao encerrar uma nova passada válida de `POWER_HARROW` com `surfaceFinish01 = 1` e cobertura dos 64 pontos da célula. O desnível deve coincidir exatamente com a última elevação medida de uma recuperação parcial comprovada, com a propriedade e a altura atuais ainda verificadas. Os demais casos mantêm o cálculo anterior. O crédito permanece na sessão. A autorização de escrita, a verificação de colisão, o formato salvo e o canal FINE seguem inalterados.

## Verificação

Execute `lua5.4 tests/terrain_regional_pilot_harness.lua`. O ensaio usa os callbacks de arado e cultivador, o rastreador de passadas e o diário com exportação e importação em memória. Verifica dois níveis restantes, cobertura de 56/64 pontos, disco, perfil ausente ao fechar a passada, imitado ou alterado, comprovante incompleto e perda de propriedade. A passada integral deve encerrar apenas o último nível e preservar os dois vizinhos.

A cobertura é uma estimativa geométrica. As alturas e colisões do motor são simuladas. Ainda falta confirmar o resultado físico em uma cópia descartável no FS25.
