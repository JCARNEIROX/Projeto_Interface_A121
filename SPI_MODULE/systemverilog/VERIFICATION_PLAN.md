# 2. Verification Plan - A121 SPI Master

**Versão:** 0.2, 13/10/2026. **Estado:** plano com implementação UVM/SVA inicial; execução UVM e fechamento de cobertura pendentes.

**Referência:** `Trabalho_Orientado-Specification_VerificationPlan.pdf`, seção 1,
Figura 1 e Tabela 1. O módulo a verificar é [a121_spi_master.sv](rtl/a121_spi_master.sv).

## 2.1 Objetivo

Verificar por simulação que o módulo transmite e recebe palavras de 16 bits em
SPI full-duplex, modo 0 (CPOL=0, CPHA=0), com um único escravo. Verificar também
o controle de ENABLE, SS e o repasse sincronizado de INTERRUPT ao módulo superior.

A simulação verificará o comportamento digital nos pinos. Calibração do radar,
execução do programa interno do A121, cálculo de distância e validação elétrica
na FPGA ficam fora do escopo desta etapa.

## 2.2 Definições que completam a especificação

A seção 1 já define modo 0, full-duplex, um escravo, palavras de 16 bits,
SS ativo baixo, INTERRUPT ativo alto e SCK máximo de 50 MHz. Para tornar os
testes objetivos, propõem-se os seguintes complementos, coerentes com o RTL atual:

- **Reset:** `rst_n` é síncrono, ativo baixo. O RST da Figura 1 corresponde a esse sinal.
- **Ordem:** transmissão e recepção com o bit mais significativo primeiro.
- **TX:** uma palavra e seu `tx_last` são aceitos na subida de `clk` com
  `tx_valid && tx_ready`. O produtor mantém esses sinais até a aceitação.
- **RX:** uma palavra é consumida na subida de `clk` com `rx_valid && rx_ready`.
  Enquanto `rx_ready=0`, a resposta permanece disponível e não se aceita outra palavra.
- **SS:** `tx_last=0` mantém SS baixo entre palavras; `tx_last=1` libera SS depois
  da palavra. Deve haver pelo menos um meio período de SCK de setup e de hold de SS.
- **ENABLE:** `enable_req` é síncrono a `clk` e permanece alto durante a operação.
  Após subir ENABLE, aguardar `STARTUP_CYCLES` antes de aceitar palavras.
  `sensor_ready` indica somente que essa espera terminou; não confirma calibração.
- **Cancelamento:** reset ou `enable_req=0` abortam transferência e resposta
  pendentes, liberam SS e baixam ENABLE/SCK na próxima subida de `clk`.
- **INTERRUPT:** `irq_level` apresenta o nível sincronizado em dois estágios,
  mascarado enquanto `sensor_ready=0`. Uma interrupção não inicia SPI automaticamente.

Esses complementos devem constar na especificação usada na verificação. Não são
requisitos adicionais já escritos no PDF. A correspondência dos outros nomes é:
`A121_SS` = `a121_ss_n`, `A121_SCLK` = `a121_sck`, `INTERRUPT` = `a121_interrupt`.

## 2.3 Ambiente de verificação

A proposta inicial usa um testbench SystemVerilog simples, com testes dirigidos e comparação automática.
A evolução para UVM solicitada em 13/10/2026 está descrita na seção 2.7:

1. **Gerador de estímulos:** fornece clock, reset, pedidos de habilitação e palavras TX.
2. **Modelo de escravo SPI:** captura MOSI nas subidas de SCK; prepara o primeiro
   bit MISO antes da primeira subida e os seguintes após as descidas de SCK.
3. **Monitor e comparador:** observam SS, SCK, MOSI, respostas e handshakes e
   comparam com os valores esperados, sem depender dos estados internos do RTL.

O modelo deve transmitir uma palavra MISO independente da palavra TX. Assim se
verifica o full-duplex sem depender apenas de ligar MOSI a MISO. Os estímulos do
controlador devem mudar fora da borda de amostragem para evitar corridas na simulação.

## 2.4 Matriz de testes

Todos os testes abaixo estão **planejados**. Os identificadores devem ser usados
nos resultados para permitir relacionar cada falha ao comportamento verificado.

| ID | Comportamento | Estímulo | Resultado esperado |
|---|---|---|---|
| VP01 | Reset e repouso | Aplicar reset por pelo menos duas subidas de `clk`. Depois retirar reset mantendo `enable_req=0`. | ENABLE, SCK, MOSI e `rx_data` em zero; SS alto; `sensor_ready`, `tx_ready`, `rx_valid` e `irq_level` baixos. Sem clocks SPI. |
| VP02 | Habilitação e espera inicial | Subir `enable_req`; apresentar TX válido durante a espera, mantendo os dados até a aceitação. | ENABLE sobe; SS continua alto e não há aceitação antecipada. `sensor_ready` sobe após `STARTUP_CYCLES` contados da subida de ENABLE. A palavra é aceita uma única vez quando pronta. |
| VP03 | Modo 0 e frequência | Transferir uma palavra com diferentes divisores. Observar o primeiro bit, todas as bordas e os intervalos de SS. | SCK repousa em zero; MOSI está pronto antes da primeira subida e os próximos bits mudam nas descidas. Exatamente 16 subidas e 16 descidas por palavra completa; sem bordas extras. Setup/hold de SS respeitados. |
| VP04 | Dados full-duplex e ordem dos bits | Enviar padrões conhecidos por TX e um padrão diferente por MISO na mesma transferência. | A palavra reconstruída pelo escravo é igual ao TX aceito, e `rx_data` é igual ao padrão MISO. Os 16 bits chegam em ordem MSB primeiro. |
| VP05 | Aceitação de comandos | Manter `tx_valid=0` em repouso. Depois aceitar uma palavra e mudar `tx_data`/`tx_last` após o handshake. Apresentar a próxima palavra enquanto ocupado e mantê-la até ser aceita. | Nenhuma transferência sem handshake. A palavra em curso usa os campos capturados. `tx_ready=0` durante transferência e resposta pendente. A próxima palavra começa somente após nova aceitação. |
| VP06 | Entrega da resposta | Executar com `rx_ready=1` antecipadamente e também mantê-lo em zero por 5 ciclos após `rx_valid`. | A resposta é consumida uma vez no handshake. Durante a espera, `rx_valid` e `rx_data` permanecem estáveis, SCK parado e nenhuma palavra nova é aceita. |
| VP07 | Uma transação com várias palavras | Enviar três palavras com `tx_last=0,0,1`, incluindo pausas entre elas e na aceitação das respostas. | Um único intervalo de SS baixo, sem pulsos entre palavras; 48 ciclos de SCK no total. SS sobe somente após a última palavra e seu tempo de hold. |
| VP08 | Entrada INTERRUPT | Alterar INTERRUPT entre bordas de `clk`, mantendo cada nível por pelo menos 3 ciclos. Repetir durante a espera inicial. | Depois da partida, `irq_level` acompanha os níveis após duas bordas de amostragem. Durante a espera e desabilitação, permanece zero. IRQ não gera clocks SPI por conta própria. |
| VP09 | Abortos e recuperação | Aplicar separadamente reset e desabilitação durante partida, transferência, resposta pendente e pausa com SS baixo. Depois habilitar e enviar nova palavra. | O cancelamento libera SS, baixa ENABLE/SCK e invalida a resposta. Não reaparece uma resposta antiga. Após nova espera de partida, a próxima palavra completa corretamente. |

**Exemplo de VP07:** usar `16'h3000`, `16'h0000`, `16'h0000` e uma resposta
sintética `16'h1210` na terceira palavra. Isso verifica o formato de transporte
da leitura do ID; não comprova funcionamento com um sensor real.

## 2.5 Valores e cobertura mínima

Usar `16'h0000`, `16'hFFFF`, `16'hAAAA`, `16'h5555`, `16'h8001` e `16'h1234` nos
testes de dados. Emparelhar palavras TX e MISO diferentes, por exemplo
`TX=16'h1234` e `MISO=16'hA55A`, para detectar troca, perda ou deslocamento de bits.

Configuração principal: `clk=50 MHz`, `HALF_PERIOD_CYCLES=4`. Repetir os testes de
temporização com divisores 1 e 3 para cobrir o mínimo e uma contagem ímpar.
Usar `STARTUP_CYCLES=1` e 5 nos testes rápidos de partida, verificando a contagem
em ciclos. Tempos reduzidos em simulação não representam o tempo de partida real.

Verificar as relações:

```text
f_SCK = f_clk / (2 * HALF_PERIOD_CYCLES) <= 50 MHz
t_startup = STARTUP_CYCLES / f_clk
```

Com 50 MHz e divisor 4, SCK é 6,25 MHz; 100000 ciclos equivalem a 2 ms.
As configurações de bancada devem usar os valores reais de clock e espera.

A cobertura será uma lista preenchida durante a execução: VP01 a VP09, todos os
padrões de dados, os três divisores, os dois valores de partida, `tx_last` 0/1,
resposta imediata/retida e todos os pontos de cancelamento de VP09. A evolução UVM adiciona cobertura funcional de dados; a lista de requisitos
e a matriz de parâmetros continuam necessárias para o fechamento.

## 2.6 Critérios de aprovação

- Todos os testes e variações previstos devem terminar com os resultados esperados.
- Cada palavra aceita e não abortada deve corresponder a uma única resposta;
  palavras abortadas não podem produzir uma nova resposta depois da recuperação.
- Não pode haver diferença nos dados, borda SPI extra ou pulso indevido em SS.
- Esperas devem ter timeout no testbench: um teste travado deve ser registrado como falha.
- Registrar ID do teste, parâmetros, resultado PASS/FAIL e motivo da falha; salvar
  forma de onda para análise quando necessário.

O testbench existente em [tb/a121_spi_master_tb.sv](tb/a121_spi_master_tb.sv)
pode ser reaproveitado na etapa seguinte, conferindo sua cobertura contra esta
matriz. Resultados anteriores não marcam automaticamente estes testes como aprovados.
A implementação UVM inicial foi acrescentada na revisão 0.2; sua execução continua pendente.

## 2.7 Evolução para UVM e assertions

O ambiente [uvm/README.md](uvm/README.md) implementa sequencer/driver/monitor em
um agent, scoreboard independente, covergroup e um módulo de assertions SVA.
A sequência relaciona estímulos a VP01–VP09, incluindo oito casos de aborto e
comando oferecido durante ocupação. O DUT permanece a121_spi_master.

**Status de execução:** classes UVM e propriedades concorrentes ainda não foram
compiladas/simuladas. Nenhum VP é marcado aprovado por essa implementação.
O smoke local em Icarus passou apenas nas assertions imediatas de pinos, nas
configurações (1,1), (3,5) e (4,5), com um controle negativo de temporização
detectado. A regressão procedural anterior também passou; ela não substitui a
matriz de aprovação deste plano.

Após executar UVM, registrar por configuração e semente: VP exercitados, falhas
de scoreboard/assertions, cobertura funcional e de propriedades e localização
dos logs/ondas. O percentual do covergroup de dados não é o percentual de
conclusão deste plano.
