# Síntese lógica do SPI A121 no Cadence Genus

Este fluxo sintetiza apenas [a121_spi_master.sv](../rtl/a121_spi_master.sv).
Ele repete a síntese em processos Genus independentes para comparar bibliotecas
Liberty e esforços de otimização. Síntese lógica não executa o TB/UVM.
É necessário usar o servidor com Genus, licença e os arquivos .lib do PDK.
O programa `run_matrix.tcl` também precisa do interpretador Tcl (`tclsh`),
que é separado do Genus. Confira com `command -v tclsh`. Se o comando não
existir no servidor Rocky Linux, peça ao administrador para instalar o pacote
`tcl` (por exemplo, `sudo dnf install tcl`) ou carregar um módulo Tcl já
disponível. Depois, confirme com `tclsh <<< 'puts [info patchlevel]'`.
Não use `genus -files run_matrix.tcl`: a matriz usa `exec` para iniciar
processos Genus separados.

Antes de executar, confira os caminhos slow e fast em
[config_a121.tcl](config_a121.tcl). Foram preservados do rascunho inicial;
eles podem ser diferentes na instalação do laboratório. Também é possível
definir A121_PDK_TIMING_DIR ou passar uma biblioteca pelo argumento --lib-file.
Confira os valores iniciais do [SDC](../rtl/a121_spi_master.sdc): período 20 ns,
atraso de entrada/saída máximo 2 ns, transition e uncertainty de 0,1 ns.
São hipóteses iniciais para a síntese, não medições da placa.

Na raiz do repositório, confira a matriz antes da execução:

~~~bash
tclsh SPI_MODULE/systemverilog/sintese/run_matrix.tcl --dry-run
tclsh SPI_MODULE/systemverilog/sintese/run_matrix.tcl
~~~

Uma execução individual permite depurar primeiro a biblioteca lenta:

~~~bash
tclsh SPI_MODULE/systemverilog/sintese/run_matrix.tcl --libs slow --power 0 --timing 0 --output /caminho/resultados_baseline
~~~

Para uma biblioteca adicional:

~~~bash
tclsh SPI_MODULE/systemverilog/sintese/run_matrix.tcl --lib-file typ=/pdk/timing/typical.lib --libs typ --power both --timing both
~~~

Cada caso escreve em uma pasta própria sob sintese/resultados/, ignorada pelo
Git. O resumo fica em matrix.tsv. Para repetir a matriz, escolha outra pasta
com --output; o script não sobrescreve resultados existentes.

| Parâmetro | Padrão | Significado |
|---|---:|---|
| --libs | slow,fast | Uma Liberty por execução Genus |
| --power | both | 0: esforço padrão; 1: design_power_effort high |
| --timing | both | 0: generic/map médios; 1: esforços altos e syn_opt |
| --clock-ns | 20.0 | Período do clock de entrada |
| --half | 4 | HALF_PERIOD_CYCLES do RTL |
| --startup | 100000 | STARTUP_CYCLES do RTL |
| --input-max-ns, --output-max-ns | 2.0 | Atrasos externos máximos provisórios |

O padrão produz oito sínteses: duas bibliotecas vezes duas opções de potência
vezes duas de timing. A opção --power 0 não desliga as otimizações normais do
Genus; --timing 0 ainda usa o clock do SDC. A frequência de SCK vale
f_clk/(2*HALF_PERIOD_CYCLES); o runner recusa configurações acima de 50 MHz,
segundo o plano de verificação.

Os cantos slow_vdd1v0 e fast_vdd1v2 têm tensões distintas. Para medir o efeito
das opções de esforço, compare os casos dentro da mesma biblioteca. A potência
reportada sem uma atividade SAIF/VCD representativa é uma estimativa inicial.

Cada pasta contém manifest.txt, genus.log, console.log, qor.rpt, area.rpt,
timing.rpt, power.rpt, cells.rpt, a121_spi_master_mapped.v, a SDC exportada
e a121_spi_master_mapped.sdf. A matriz considera o caso falho se um arquivo
esperado estiver ausente ou vazio.
Comece por matrix.tsv; confira o slack e as mensagens de Genus antes de
comparar área e potência.

## Exportação de SDF e biblioteca basicCells

### Abrir a netlist sintetizada no Genus

Para visualizar o resultado existente de slow_p1_t0, execute na raiz do
repositorio, em uma sessao grafica com o ambiente Cadence carregado:

~~~bash
genus -files SPI_MODULE/systemverilog/sintese/open_slow_p1_t0.tcl
~~~

O script carrega a Liberty registrada no manifest, a netlist mapeada e a SDC
exportada, e abre a GUI com gui_show. Selecione o modulo na hierarquia e abra
a visualizacao de esquematico. Nao refaz a sintese. Se o PDK mudou de pasta,
defina A121_LIB_FILE com o caminho da mesma biblioteca slow antes de executar.
Essa leitura permite inspecionar as celulas e conexoes exportadas; nao restaura
o banco completo da sessao original de sintese.

O script exporta o SDF depois de syn_map e, quando habilitado, syn_opt,
na mesma pasta da netlist de cada combinação:

~~~tcl
set sdf_file [file join $run_dir ${top}_mapped.sdf]
write_sdf -nonegchecks -edges check_edge -timescale ns \
    -recrem split -setuphold split > $sdf_file
~~~

Assim, cada um dos oito casos recebe o próprio SDF. O manifest.txt registra
seu caminho e as opções de exportação. Os atrasos são de pós-síntese lógica,
antes do layout; não incluem parasitas extraídos do roteamento.

Resultados anteriores à inclusão desse comando precisam ser gerados novamente
no Genus. Para preservar os oito casos atuais, execute na raiz do repositório:

~~~bash
tclsh SPI_MODULE/systemverilog/sintese/run_matrix.tcl --output SPI_MODULE/systemverilog/sintese/resultados_com_sdf
~~~

O conjunto de arquivos para a simulação gate level com atrasos é:

| Arquivo | Papel |
|---|---|
| a121_spi_master_mapped.v | Netlist do caso selecionado |
| a121_spi_master_mapped.sdf | Atrasos correspondentes à mesma netlist e biblioteca |
| basicCells em Verilog (.v) | Modelos das células instanciadas, incluindo seus checks de timing |
| TB ou ambiente UVM adaptado | Estímulos, observação e anotação do SDF na instância DUT |

As bibliotecas slow_vdd1v0_basicCells.lib e fast_vdd1v2_basicCells.lib,
configuradas em config_a121.tcl, caracterizam as células para o Genus. Já o
arquivo [slow_vdd1v0_basicCells.v](resultados/slow_vdd1v0_basicCells.v),
presente nos resultados locais, contém os módulos Verilog e blocos specify
para o simulador. Para os casos fast, obtenha do PDK o modelo de simulação
compatível com esse canto, ou a indicação do fornecedor de um modelo comum
suportado com anotação SDF. Confira avisos de células não encontradas e de
timing checks não anotados na execução Xcelium.

Nas netlists atuais, o nome do módulo elaborado é
a121_spi_master_HALF_PERIOD_CYCLES4_STARTUP_CYCLES100000. O top do TB precisa
instanciar esse nome, sem passar novamente os parâmetros, e usar o SDF daquele
caso. A exportação de SDF por si só não faz a anotação na simulação.

Para executar especificamente slow_p1_t0 no Xcelium, com uma lista de arquivos
e comandos diretos, veja [gate_level/README.md](../gate_level/README.md).

Para consolidar os oito casos em uma planilha, execute na raiz do repositório:

~~~bash
python3 SPI_MODULE/systemverilog/sintese/compare_reports.py --output SPI_MODULE/systemverilog/sintese/comparacao.tsv
~~~

O arquivo [comparacao.tsv](comparacao.tsv) contém uma linha por caso, com
biblioteca, opções de síntese, área, slack, TNS, potência estimada e número de
células. Abra o TSV em uma planilha. Primeiro descarte casos com TNS negativo
ou slack negativo no canto slow; depois compare área e potência dentro da
mesma biblioteca. Os cantos slow e fast têm tensões diferentes, portanto a
potência entre eles não mede apenas o efeito das opções de síntese.

O a121_interrupt é assíncrono e recebe set_false_path no SDC. O atraso de
retorno físico SCK → sensor → MISO depende do A121 e da placa; os 2 ns de entrada
aqui não substituem os dados elétricos reais. Este fluxo não usa LEF, floorplan
ou parasitas de roteamento. Os relatórios não são fechamento de timing físico.

O Genus não estava disponível na máquina local onde estes arquivos foram
preparados. Foi validado o Tcl da matriz e a correspondência das portas do
SDC com o RTL; os resultados da síntese dependem da execução no servidor.
