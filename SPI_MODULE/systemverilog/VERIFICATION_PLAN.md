# Plano de verificação — A121 SPI Master

## Escopo e contrato

Verificação digital do [a121_spi_master](rtl/a121_spi_master.sv): SPI modo 0,
full-duplex, um escravo, palavras de 16 bits, MSB primeiro, SS ativo baixo,
ENABLE e INTERRUPT. Configuração, calibração e processamento do radar pertencem
à camada superior.

- Reset `rst_n` síncrono ativo baixo.
- TX aceito em `posedge clk` com `tx_valid && tx_ready`; os campos ficam estáveis até o aceite.
- RX consumido com `rx_valid && rx_ready`; dados e validade ficam estáveis durante retenção.
- `tx_last=0` mantém SS; `tx_last=1` encerra a transação após o hold.
- Setup e hold de SS de pelo menos um meio período de SCK nas transações completas.
- `sensor_ready` indica o término de `STARTUP_CYCLES` após ENABLE.
- Reset ou desabilitação cancelam a operação na próxima subida de `clk`.
- IRQ sincronizado em dois estágios, mascarado sem `sensor_ready`, sem iniciar SPI automaticamente.

## Ambiente e observação

O [ambiente UVM](uvm/README.md) contém sequência, sequencer, driver, monitor e
scoreboard. O driver controla TX/RX, reset, ENABLE, IRQ e um escravo MISO
sintético. O monitor observa os pinos sem acessar o estado interno do DUT.
O scoreboard compara MOSI com TX aceito, `rx_data` com MISO observado e contabiliza
aceitação, resposta, consumo e cancelamento. Um checker separado implementa
assertions concorrentes e verificações temporais dos pinos.

## Matriz de testes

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

VP07 utiliza `3000/0000/0000` e MISO sintético `1210` na terceira palavra.
Esse cenário verifica o transporte, sem comprovar comunicação com hardware real.

## Configurações e cobertura

Padrões dirigidos: `0000`, `FFFF`, `AAAA`, `5555`, `8001` e `1234`, com palavras
TX e MISO independentes. A sequência UVM acrescenta 24 palavras randomizadas.
VP09 exercita oito combinações: reset/desabilitação em partida, transferência,
resposta pendente e pausa com SS baixo, com recuperação após cada caso.

A matriz de parâmetros prevê `HALF_PERIOD_CYCLES` em `{1,3,4}` e
`STARTUP_CYCLES` em `{1,5}` para testes rápidos, registrando o clock utilizado.
A configuração atual do top UVM é 100 MHz, divisor 1 e partida de 200000 ciclos;
a regressão procedural usa os pares `(1,3)`, `(2,5)` e `(4,7)` a 100 MHz.
Os comandos e parâmetros de cada fluxo constam nos respectivos READMEs.

```text
f_SCK = f_clk / (2 * HALF_PERIOD_CYCLES) <= 50 MHz
t_partida = STARTUP_CYCLES / f_clk
```

| Evidência | Conteúdo |
|---|---|
| Log UVM | PASS/FAIL, erros e contadores do scoreboard |
| Covergroup `word_cg` | Padrões TX/RX, `tx_last`, retenção e cruzamento entre last/retenção |
| Assertions e cover properties | Regras de protocolo, conclusão e ocorrência de transferências/retenção |
| Cobertura de código no IMC | Blocos, expressões, toggle e FSM do DUT |
| Registro de execuções | VP exercitados, parâmetros, sementes e localização dos resultados |

O percentual de `word_cg` representa os bins de dados e controle definidos
no scoreboard; a conclusão da matriz VP01–VP09 depende das demais evidências.

## Critérios de aprovação

- Conclusão normal com `A121_UVM_PASS`, sem `UVM_ERROR` ou `UVM_FATAL`.
- Cada palavra aceita e não cancelada produz uma única resposta.
- Nenhuma palavra pendente no final; `aceitas = consumidas + canceladas`.
- Dados, ordem, número de bordas e SS atendem à matriz.
- Cancelamentos não deixam respostas antigas após recuperação.
- Esperas limitadas por timeout e falhas identificadas no log.
- Cobertura e lacunas revisadas por configuração e semente.

Resultados de execução devem ser associados aos respectivos logs e bases de
cobertura; este documento define os critérios, sem atribuir aprovação automática
pela existência dos cenários no código.
