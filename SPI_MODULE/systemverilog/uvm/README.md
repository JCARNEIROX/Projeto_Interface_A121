# Verificação UVM do SPI A121

Ambiente para o [a121_spi_master](../rtl/a121_spi_master.sv), conforme a matriz
[VP01–VP09](../VERIFICATION_PLAN.md). Um agent ativo aplica comandos ao controlador
e uma resposta MISO sintética; o monitor observa os pinos e handshakes.

## Arquivos

| Arquivo | Responsabilidade |
|---|---|
| [a121_spi_if.sv](a121_spi_if.sv) | Sinais do DUT e interface virtual |
| [a121_items.svh](a121_items.svh) | Itens de estímulo e observações |
| [a121_driver.svh](a121_driver.svh) | TX, reset, ENABLE, IRQ, `rx_ready` e MISO |
| [a121_monitor.svh](a121_monitor.svh) | Aceitação, bits SPI, resposta, consumo e cancelamento |
| [a121_scoreboard.svh](a121_scoreboard.svh) | Comparação dos dados, contadores e covergroup |
| [a121_env.svh](a121_env.svh) | Agent, sequencer e conexões do ambiente |
| [a121_test.svh](a121_test.svh) | Sequência dirigida, palavras randomizadas e teste UVM |
| [a121_uvm_pkg.sv](a121_uvm_pkg.sv) | Pacote que inclui as classes `.svh` |
| [a121_spi_assertions.sv](a121_spi_assertions.sv) | Propriedades SVA e checks imediatos dos pinos |
| [a121_uvm_top.sv](a121_uvm_top.sv) | Clock, interface, DUT, checker e início do teste |
| [files.f](files.f) | Ordem de compilação dos arquivos `.sv` |
| [prepare_playground.py](prepare_playground.py) | Agrupamento dos fontes para EDA Playground |
| [run_checker_smoke.py](run_checker_smoke.py), [a121_checker_smoke_tb.sv](a121_checker_smoke_tb.sv) | Teste reduzido do checker com Icarus |

```text
a121_uvm_top
  bus: a121_spi_if
  dut: a121_spi_master
  checks: a121_spi_assertions
  uvm_test_top
    env
      agent
        sequencer -> driver -> bus
        monitor <- bus
      scoreboard <- monitor.ap
```

O scoreboard compara MOSI reconstruído com o TX aceito e `rx_data` com MISO
observado. Verifica também 16 subidas/16 descidas, SS e o balanço final
`aceitas = consumidas + canceladas`, sem palavra pendente.

## Executar no Xcelium

Requisitos: ambiente Cadence e licença Xcelium com suporte a UVM, covergroups e SVA.
A partir da raiz do repositório:

```bash
cd SPI_MODULE/systemverilog/uvm
xrun -64bit -sv -uvm -f files.f -top a121_uvm_top -coverage A \
  +UVM_VERBOSITY=UVM_LOW -l uvm_results.log
```

A configuração atual do top usa `CLK_PERIOD=10ns` (100 MHz),
`HALF_PERIOD_CYCLES=1` e `STARTUP_CYCLES=200000`: SCK de 50 MHz e partida de 2 ms.
Alterações desses valores devem manter DUT e checker com os mesmos parâmetros.
Os `.svh` são incluídos pelo pacote e não entram separadamente em `files.f`.

O top atual grava `a121_uvm.vcd`. Para observar palavras, usar
`+UVM_VERBOSITY=UVM_MEDIUM`; para os bits, `+UVM_VERBOSITY=UVM_HIGH`.
Não definir `A121_NO_SVA` ou `A121_CHECKER_STANDALONE` na execução UVM.

## Resultados e cobertura

| Saída | Conteúdo |
|---|---|
| `uvm_results.log` | Resumo UVM, mensagens do checker e contadores `[SCOREBOARD]` |
| `a121_uvm.vcd` | Formas de onda |
| `cov_work/` | Base de cobertura gerada pelo Xcelium |

A execução deve terminar com `A121_UVM_PASS`, `UVM_ERROR=0` e `UVM_FATAL=0`.
Falhas de compilação, timeout ou `A121_UVM_FAIL` invalidam o resultado.
O resumo `[SCOREBOARD]` informa aceitas, respostas, consumidas, canceladas e
`cobertura_dados`.

No IMC, abrir a base de `cov_work` e selecionar:

| Métrica | Escopo |
|---|---|
| Blocos, expressões, toggle e FSM | `Instances → a121_uvm_top → dut`, painel Metrics |
| Assertions | `Instances → a121_uvm_top → checks` |
| Covergroup | `Types → a121_uvm_pkg → a121_scoreboard`, grupo `word_cg` |

`word_cg` é amostrado no consumo da resposta. Contém padrões TX/RX,
`tx_last`, ciclos de retenção e o cruzamento `last_x_stall`. Os padrões explícitos
são `0000`, `FFFF`, `AAAA`, `5555`, `8001` e `1234`.
As propriedades SVA verificam reset, partida, bloqueio, resposta estável,
conclusão, IRQ e sinais conhecidos. `cp_transfer` e `cp_backpressure` são
propriedades de cobertura; os checks de pinos verificam setup/hold de SS,
período de SCK e atualização de MOSI.

A cobertura funcional de dados e a cobertura de código são métricas distintas.
O fechamento de VP01–VP09 exige também registrar cenários, parâmetros, sementes
e resultados por execução. `N/A (0/0)` no IMC significa ausência de itens no
escopo selecionado.

## Utilitários

Na raiz do repositório:

```bash
python SPI_MODULE/systemverilog/uvm/run_checker_smoke.py
python SPI_MODULE/systemverilog/uvm/prepare_playground.py
```

O smoke requer Icarus Verilog e executa checks imediatos para `(half,startup)`
`(1,1)`, `(3,5)` e `(4,5)`, além de um controle negativo de temporização.
Seus logs ficam em `../resultados/uvm_checker/`. Ele não executa classes UVM,
covergroups ou propriedades concorrentes.

O agrupador gera `../resultados/eda_uvm/design.sv` e `testbench.sv` para os
painéis Design e Testbench do EDA Playground. A execução requer SystemVerilog,
UVM e um simulador com suporte a SVA e covergroups. Na versão atual, as
substituições de `--half`/`--startup` ainda procuram os padrões antigos do top;
a configuração efetiva deve ser conferida no `testbench.sv` gerado.
