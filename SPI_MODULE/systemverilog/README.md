# SPI A121 em SystemVerilog

Controlador SPI mestre para um único sensor A121: modo 0 (CPOL=0, CPHA=0),
palavras de 16 bits, MSB primeiro, comunicação full-duplex e um SS ativo baixo.
Inclui controle de ENABLE, espera de partida e sincronização de INTERRUPT.

## Arquivos e fluxos

| Caminho | Função |
|---|---|
| [rtl/a121_spi_master.sv](rtl/a121_spi_master.sv) | Implementação dedicada ao A121 |
| [rtl/a121_spi_master.sdc](rtl/a121_spi_master.sdc) | Restrições de síntese lógica |
| [rtl/spi_master_system_old.sv](rtl/spi_master_system_old.sv) | Núcleo SPI genérico de referência |
| [tb/a121_spi_master_tb.sv](tb/a121_spi_master_tb.sv) | Estímulos e verificações procedurais pelos pinos |
| [run_tests.py](run_tests.py) | Regressão RTL com Icarus Verilog |
| [uvm/](uvm/README.md) | Ambiente UVM, assertions e cobertura |
| [sintese/](sintese/README.md) | Síntese parametrizada no Genus |
| [gate_level/](gate_level/README.md) | Simulação da netlist no Xcelium |
| [VERIFICATION_PLAN.md](VERIFICATION_PLAN.md) | Matriz VP01–VP09 |
| [REVISAO.md](REVISAO.md) | Histórico técnico da implementação original |

## Interface e parâmetros

| Sinais | Função |
|---|---|
| `clk`, `rst_n` | Clock e reset síncrono ativo baixo |
| `enable_req`, `a121_enable` | Pedido de habilitação e saída física ENABLE |
| `sensor_ready` | Indica o término da espera de partida |
| `a121_interrupt`, `irq_level` | Entrada IRQ e nível sincronizado em dois estágios |
| `tx_valid`, `tx_ready`, `tx_data[15:0]`, `tx_last` | Canal de comando TX |
| `rx_valid`, `rx_ready`, `rx_data[15:0]` | Canal de resposta RX |
| `a121_ss_n`, `a121_sck`, `a121_mosi`, `a121_miso` | Pinos SPI |

Uma palavra é aceita em `posedge clk` com `tx_valid && tx_ready`. A resposta
permanece estável até `rx_valid && rx_ready`. Há uma palavra pendente por vez.
`tx_last=0` mantém SS baixo entre palavras; `tx_last=1` libera SS ao final.
MISO é amostrado nas subidas de SCK e MOSI é atualizado nas descidas.
Reset ou `enable_req=0` cancelam a operação e liberam SS na próxima subida de `clk`.
IRQ não inicia transferências automaticamente.

| Parâmetro | Padrão | Relação |
|---|---:|---|
| `HALF_PERIOD_CYCLES` | 4 | `f_SCK = f_clk / (2 * HALF_PERIOD_CYCLES)` |
| `STARTUP_CYCLES` | 100000 | `t_partida = STARTUP_CYCLES / f_clk` |

Com `clk=50 MHz`, os padrões correspondem a SCK de 6,25 MHz e partida de 2 ms.
`sensor_ready` indica a espera concluída, sem confirmar a calibração do radar.

## Simulação RTL procedural

Requisitos: Python 3 e Icarus Verilog (`iverilog` e `vvp` no PATH).
Na raiz do repositório:

```bash
python SPI_MODULE/systemverilog/run_tests.py --waves
```

O script executa o mesmo TB com `(HALF_PERIOD_CYCLES, STARTUP_CYCLES)` iguais a
`(1,3)`, `(2,5)` e `(4,7)`, usando clock de 100 MHz. As saídas ficam em
`SPI_MODULE/systemverilog/resultados/`:

| Arquivo | Conteúdo |
|---|---|
| `a121_<half>_<startup>.log` | Log de estímulos e verificações; conclusão com `PASS:` |
| `a121_<half>_<startup>.vcd` | Formas de onda individuais geradas com `--waves` |
| `a121_<half>_<startup>.vvp` | Executável da simulação Icarus |

O TB verifica partida, IRQ, dados MOSI/MISO, ordem dos bits, contagem de bordas,
SS contínuo entre palavras, retenção de resposta, cancelamentos e recuperação.
As respostas MISO são sintéticas. O caso `3000/0000/0000`, com RX final `1210`,
exercita uma transação de três palavras, sem validar um sensor físico.

Os logs usam `[TX]`, `[BIT]`, `[RX]` e `[END]`. Nas ondas, `word_id`, `bit_index`,
`observed_mosi` e `observed_miso` identificam a palavra e os bits reconstruídos.
A opção `+quiet_bits` do `vvp` suprime as mensagens por bit.
O TB atual grava VCD diretamente; `--waves` organiza um arquivo por configuração.

Para abrir um resultado no SimVision, a partir da raiz:

```bash
simvision SPI_MODULE/systemverilog/resultados/a121_2_5.vcd &
```

As opções históricas `--generic` e `--legacy` do script dependem de testbenches
ou fontes originais ausentes nesta cópia do repositório.
