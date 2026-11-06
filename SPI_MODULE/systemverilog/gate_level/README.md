# Gate level de slow_p1_t0 no Xcelium

O caso selecionado é slow_p1_t0_clk20p0_h4_s100000. Seus parâmetros são clock
de 20 ns (50 MHz), HALF_PERIOD_CYCLES=4 e STARTUP_CYCLES=100000 (2 ms).
O nome elaborado foi lido da netlist e registrado em
[gate_level_config.svh](config/slow_p1_t0/gate_level_config.svh).

## Executar diretamente, sem Python

No servidor com o ambiente Cadence carregado, entre nesta pasta:

~~~bash
cd SPI_MODULE/systemverilog/gate_level
~~~

Para a primeira execução da netlist, sem anotação de SDF:

~~~bash
xrun -64bit -sv -f slow_p1_t0.f -top a121_gate_level_tb -access +rwc +define+GLS_FUNCTIONAL +waves +bits -l slow_p1_t0_functional.log
~~~

Depois execute a mesma netlist com os atrasos SDF:

~~~bash
xrun -64bit -sv -f slow_p1_t0.f -top a121_gate_level_tb -access +rwc +waves +bits -l slow_p1_t0_xrun.log
~~~

O arquivo [slow_p1_t0.f](slow_p1_t0.f) lista o modelo basicCells, a netlist e
o TB. A configuração inclui o SDF da mesma pasta do caso. A anotação ocorre
em a121_gate_level_tb.dut. O SDF atual tem valores somente em ::MAX, portanto
usa MAXIMUM. Os comandos compilam somente a netlist como implementação do DUT.

As saídas principais são:

- slow_p1_t0_xrun.log: compilação, execução, mensagens de timing e resultado;
- sdf_annotation.log: anotação de atrasos e checks do SDF;
- gate_level.vcd: formas de onda para SimVision ou outro visualizador.

Para abrir as ondas existentes no SimVision, a partir da raiz do repositorio:

~~~bash
bash SPI_MODULE/systemverilog/gate_level/open_waves.sh &
~~~

O script funciona a partir de qualquer diretorio e aceita um caminho VCD
opcional. Ele requer o ambiente Cadence/Xcelium no PATH e uma sessao grafica.
Nao executa novamente o teste. No fluxo direto, as execucoes funcional e com
SDF escrevem o mesmo gate_level.vcd; o arquivo corresponde a ultima execucao
com +waves. Para analisar atrasos, execute primeiro o comando com SDF acima.

GLS_PASS indica que as 26 palavras do TB terminaram corretamente. Para aprovar
a execução com atrasos, confira também as estatísticas de caminhos/checks
anotados e a ausência de violações temporais. SDF_REQUEST indica somente que a
anotação foi solicitada. Erros SDFNET/SDFNEP ou checks não encontrados devem
ser investigados; um TB que passou não comprova anotação completa.

## O que o TB verifica

O [a121_gate_level_tb.sv](a121_gate_level_tb.sv) testa reset, partida, IRQ,
três palavras do ID sintético com SS contínuo, padrões conhecidos, palavras
pseudoaleatórias, resposta retida e consumidor pronto antecipadamente.
Entradas do controlador são aplicadas após negedge clk, e as respostas são
observadas nesse ponto afastado da atualização dos flip-flops. O monitor SPI
acompanha os pinos e prepara MISO após a descida física de SCK.
O modelo de sensor permanece sintético; esses testes não fecham toda a matriz
UVM VP01–VP09 nem substituem análise estática de timing.

As medições exatas em ciclos e a amostragem 1 ps após clk do ambiente UVM RTL
precisam de adaptação antes de conectar aquele ambiente à netlist com atrasos.

## Para que serve run_gate_level.py

O Python é um organizador opcional. Ele lê o manifest da síntese, identifica
o nome do módulo, confere arquivos e células disponíveis, gera a configuração
do TB e chama xrun em uma pasta própria. A simulação é realizada pelo Xcelium.
Para este caso fixo, os comandos anteriores dispensam Python.

Se preferir que ele organize a execução, a partir da raiz do repositório:

~~~bash
python3 SPI_MODULE/systemverilog/gate_level/run_gate_level.py --case SPI_MODULE/systemverilog/sintese/resultados/slow_p1_t0_clk20p0_h4_s100000 --mode sdf --waves --bits
~~~

O modelo slow_vdd1v0_basicCells.v é localizado na pasta pai do caso pelo nome
da Liberty no manifest. --cell-model permite indicar outro modelo do PDK.
--prepare-only gera configuração e comando sem iniciar Xcelium. As saídas
desse modo ficam em gate_level/resultados/.

## Validação local

Xcelium não está instalado nesta máquina. Foi possível compilar a netlist,
os modelos basicCells e o TB com Icarus para verificar ligação de módulos.
Esse compilador emitiu avisos de limitações nos timing checks da biblioteca;
essa compilação não valida SDF nem a simulação temporal.
O TB completou as 26 palavras com um substituto RTL contendo atrasos diferentes
nas saídas. A simulação real da netlist e a anotação devem ser verificadas
no Xcelium pelos comandos acima.

Referência sobre revisão da anotação:
[Cadence — SDF Errors](https://community.cadence.com/cadence_technology_forums/f/digital-implementation/19792/sdf-errors).
