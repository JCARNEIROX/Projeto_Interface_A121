# Simulação gate level no Xcelium

Simulação da netlist do caso `slow_p1_t0_clk20p0_h4_s100000`, com clock de 20 ns
(50 MHz), `HALF_PERIOD_CYCLES=4` e `STARTUP_CYCLES=100000` (2 ms).

## Arquivos e dependências

| Arquivo | Função |
|---|---|
| [a121_gate_level_tb.sv](a121_gate_level_tb.sv) | Estímulos e monitor SPI adaptados à simulação com atrasos |
| [slow_p1_t0.f](slow_p1_t0.f) | Modelos de células, netlist e TB para compilação |
| [config/slow_p1_t0/gate_level_config.svh](config/slow_p1_t0/gate_level_config.svh) | Nome do módulo, clock, parâmetros e caminho do SDF |
| [open_waves.sh](open_waves.sh) | Abre um VCD existente no SimVision |
| [run_gate_level.py](run_gate_level.py) | Preparação e execução automatizada de um caso sintetizado |

Requisitos: Xcelium com licença e os seguintes arquivos da síntese:

- `../sintese/resultados/slow_vdd1v0_basicCells.v`: modelos Verilog das células;
- `../sintese/resultados/slow_p1_t0_clk20p0_h4_s100000/a121_spi_master_mapped.v`;
- `../sintese/resultados/slow_p1_t0_clk20p0_h4_s100000/a121_spi_master_mapped.sdf`.

A netlist usa o módulo
`a121_spi_master_HALF_PERIOD_CYCLES4_STARTUP_CYCLES100000`, instanciado sem
repassar parâmetros. O DUT compilado é a netlist indicada em `slow_p1_t0.f`.

## Execução direta

A partir da raiz do repositório:

```bash
cd SPI_MODULE/systemverilog/gate_level
```

Sem anotação SDF:

```bash
xrun -64bit -sv -f slow_p1_t0.f -top a121_gate_level_tb -access +rwc \
  +define+GLS_FUNCTIONAL +waves +bits -l slow_p1_t0_functional.log
```

Com anotação SDF:

```bash
xrun -64bit -sv -f slow_p1_t0.f -top a121_gate_level_tb -access +rwc \
  +waves +bits -l slow_p1_t0_xrun.log
```

O TB anota o SDF em `a121_gate_level_tb.dut` usando `MAXIMUM`, pois o SDF deste
caso contém os valores na coluna MAX. `+waves` habilita VCD; `+bits` exibe os bits.

## Saídas e aprovação

| Saída | Conteúdo |
|---|---|
| `slow_p1_t0_functional.log` | Simulação sem anotação SDF |
| `slow_p1_t0_xrun.log` | Simulação com SDF, estatísticas de anotação e timing |
| `sdf_annotation.log` | Registro da anotação SDF |
| `gate_level.vcd` | Formas de onda da execução com `+waves` |

A conclusão esperada é `GLS_PASS: ... words=26`, sem falhas do TB.
Na execução temporal, verificar também conclusão da anotação, caminhos e
checks anotados, ausência de violações e diagnósticos SDF. `SDF_REQUEST` indica
somente a solicitação de anotação. Os comandos diretos reutilizam a mesma saída
de ondas e de anotação; arquivar esses arquivos por execução quando necessário.

```bash
simvision gate_level.vcd &
```

Também é possível abrir as ondas a partir da raiz do repositório:

```bash
bash SPI_MODULE/systemverilog/gate_level/open_waves.sh &
```

O script localiza o VCD desta pasta e aceita um caminho de arquivo opcional.
Requer SimVision no PATH e uma sessão gráfica; não executa novamente o teste.


O TB cobre reset, partida, IRQ, transação sintética de ID com SS contínuo,
padrões conhecidos, palavras pseudoaleatórias e retenção/consumo da resposta.
As entradas são aplicadas após a descida de `clk`; o modelo MISO acompanha as
bordas físicas de SCK. Os cenários não abrangem toda a matriz UVM VP01–VP09.

## Execução automatizada

Na raiz do repositório:

```bash
python3 SPI_MODULE/systemverilog/gate_level/run_gate_level.py \
  --case SPI_MODULE/systemverilog/sintese/resultados/slow_p1_t0_clk20p0_h4_s100000 \
  --mode sdf --waves --bits
```

O script lê o manifest, confere a netlist e os modelos, gera a configuração
e executa `xrun`. As saídas ficam em `gate_level/resultados/<caso>/<modo>/`.

| Opção | Função |
|---|---|
| `--mode functional` ou `--mode sdf` | Seleciona execução sem/com SDF |
| `--cell-model /caminho/modelo.v` | Informa modelos Verilog do PDK; pode repetir |
| `--prepare-only` | Gera configuração, `run.json` e `command.txt`, sem simular |
| `--output /caminho/pasta` | Seleciona uma pasta de execução vazia |

O modelo automático é procurado na pasta pai do caso com o mesmo nome-base da
Liberty. Casos de outra biblioteca exigem modelos de simulação compatíveis.
