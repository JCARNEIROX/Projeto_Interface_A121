# Síntese lógica no Cadence Genus

Fluxo de síntese isolada do [a121_spi_master](../rtl/a121_spi_master.sv),
com uma execução Genus por combinação de biblioteca e esforço de otimização.

## Arquivos e requisitos

| Arquivo | Função |
|---|---|
| [config_a121.tcl](config_a121.tcl) | Caminhos das bibliotecas Liberty |
| [run_matrix.tcl](run_matrix.tcl) | Seleção dos casos, execução e resumo da matriz |
| [open_slow_p1_t0.tcl](open_slow_p1_t0.tcl) | Carrega a netlist existente na interface gráfica do Genus |
| [setup_a121_spi_master.tcl](setup_a121_spi_master.tcl) | Leitura, elaboração, síntese, relatórios e exportação |
| [../rtl/a121_spi_master.sdc](../rtl/a121_spi_master.sdc) | Clock e restrições de entrada/saída |
| `resultados/` | Artefatos de cada configuração e modelos de células disponíveis |

Requisitos: `tclsh`, Genus com licença e bibliotecas do PDK no servidor.
O diretório padrão das Liberty é
`/pdk/gpdk045/gsclib045_svt_v4.7/gsclib045/timing`:

- `slow_vdd1v0_basicCells.lib`;
- `fast_vdd1v2_basicCells.lib`.

O caminho pode ser alterado em `config_a121.tcl`, pela variável
`A121_PDK_TIMING_DIR` ou por `--lib-file nome=/caminho/arquivo.lib`.

## Reproduzir a matriz

Na raiz do repositório:

```bash
tclsh SPI_MODULE/systemverilog/sintese/run_matrix.tcl --dry-run
tclsh SPI_MODULE/systemverilog/sintese/run_matrix.tcl \
  --output SPI_MODULE/systemverilog/sintese/resultados_nova_execucao
```

A pasta de saída deve estar livre dos casos solicitados; o script não
sobrescreve resultados existentes. `--dry-run` apenas exibe a configuração.
O runner é executado por `tclsh` e inicia os processos Genus separadamente.

Para reproduzir somente `slow_p1_t0`:

```bash
tclsh SPI_MODULE/systemverilog/sintese/run_matrix.tcl \
  --libs slow --power 1 --timing 0 \
  --output SPI_MODULE/systemverilog/sintese/resultados_slow_nova_execucao
```

| Opção | Padrão | Significado |
|---|---|---|
| `--libs` | `slow,fast` | Bibliotecas selecionadas |
| `--power` | `both` | `0`: esforço padrão; `1`: `design_power_effort high` |
| `--timing` | `both` | `0`: generic/map médios; `1`: esforços altos e `syn_opt` |
| `--clock-ns` | `20.0` | Período de `clk`, em ns |
| `--half` | `4` | `HALF_PERIOD_CYCLES` |
| `--startup` | `100000` | `STARTUP_CYCLES` |
| `--input-max-ns`, `--output-max-ns` | `2.0` | Atrasos externos máximos, em ns |
| `--output` | `sintese/resultados/` | Diretório dos resultados |
| `--genus` | `genus` | Executável Genus |

O padrão corresponde a oito casos: duas bibliotecas × duas opções de potência
× duas opções de timing. `p0` mantém as otimizações padrão; `t0` continua sujeito
ao SDC. Os padrões de clock e parâmetros correspondem a 50 MHz, SCK de 6,25 MHz
e espera de partida de 2 ms.

O SDC usa transition/uncertainty de 0,1 ns e trata INTERRUPT como entrada
assíncrona com `set_false_path`. Os atrasos de I/O são hipóteses de síntese;
o retorno SCK–sensor–MISO depende dos dados elétricos do sistema.

## Artefatos por caso

| Arquivo | Conteúdo |
|---|---|
| `manifest.txt` | Biblioteca, opções, parâmetros e caminhos |
| `qor.rpt`, `area.rpt`, `timing.rpt`, `power.rpt`, `cells.rpt` | Qualidade, área, timing, potência e células |
| `a121_spi_master_mapped.v` | Netlist mapeada |
| `a121_spi_master_mapped.sdc` | Restrições exportadas |
| `a121_spi_master_mapped.sdf` | Atrasos pós-síntese |
| `genus.log`, `console.log` | Logs da execução |

`matrix.tsv`, no diretório de saída, resume o estado de cada caso. O runner
verifica a presença dos artefatos; a análise de slack e diagnósticos permanece
necessária para avaliar o resultado da síntese.

O SDF é exportado após a última etapa de síntese:

```tcl
write_sdf -nonegchecks -edges check_edge -timescale ns \
    -recrem split -setuphold split > $sdf_file
```

Os atrasos são anteriores ao layout, sem parasitas extraídos de roteamento.
Sem atividade representativa, a potência reportada é uma estimativa.
Os cantos slow e fast usam tensões distintas; comparações dos esforços devem
considerar a mesma biblioteca.

## Visualizar a netlist slow_p1_t0

A partir da raiz do repositório, em uma sessão gráfica com o ambiente Cadence:

```bash
genus -files SPI_MODULE/systemverilog/sintese/open_slow_p1_t0.tcl
```

O script lê a Liberty registrada no manifest, a netlist e a SDC e abre a GUI.
Para localizar a mesma biblioteca em outra instalação, definir `A121_LIB_FILE`.
A leitura permite inspecionar células e conexões exportadas, sem restaurar o
banco completo da sessão original nem refazer a síntese.

### Carregamento manual

A partir da raiz, no servidor com ambiente Cadence e interface gráfica:

```bash
cd SPI_MODULE/systemverilog/sintese/resultados/slow_p1_t0_clk20p0_h4_s100000
genus
```

No console Genus:

```tcl
set_db library /pdk/gpdk045/gsclib045_svt_v4.7/gsclib045/timing/slow_vdd1v0_basicCells.lib
read_netlist a121_spi_master_mapped.v
read_sdc a121_spi_master_mapped.sdc
gui_show
```

Na hierarquia, selecionar
`a121_spi_master_HALF_PERIOD_CYCLES4_STARTUP_CYCLES100000` e abrir a visualização
Schematic. O esquema apresenta células mapeadas e suas conexões.

Para simulação, a Liberty `.lib` é substituída pelos modelos Verilog das células,
com a netlist, o SDF correspondente e o TB. Os comandos estão em
[gate_level/README.md](../gate_level/README.md).
