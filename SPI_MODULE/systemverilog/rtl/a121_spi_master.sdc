# Restricoes iniciais para sintese logica isolada, com unidades de tempo em ns.
# Ajustar atrasos de IO ao circuito/placa antes de usar como fechamento de timing.
set period_ns 20.0
set input_max_ns 2.0
set output_max_ns 2.0
if {[info exists ::env(A121_CLOCK_PERIOD_NS)]} {set period_ns $::env(A121_CLOCK_PERIOD_NS)}
if {[info exists ::env(A121_INPUT_MAX_NS)]} {set input_max_ns $::env(A121_INPUT_MAX_NS)}
if {[info exists ::env(A121_OUTPUT_MAX_NS)]} {set output_max_ns $::env(A121_OUTPUT_MAX_NS)}

create_clock -name clk -period $period_ns \
    -waveform [list 0 [expr {$period_ns / 2.0}]] [get_ports clk]
set_clock_transition 0.1 [get_clocks clk]
set_clock_uncertainty 0.1 [get_clocks clk]

# rst_n e enable_req sao entradas sincronas do bloco. a121_interrupt passa por
# dois estagios de sincronizacao; seu caminho de entrada e assincrono.
set synchronous_inputs [get_ports {rst_n enable_req a121_miso tx_valid tx_data* tx_last rx_ready}]
set_input_delay -clock [get_clocks clk] -min 0.0 $synchronous_inputs
set_input_delay -clock [get_clocks clk] -max $input_max_ns $synchronous_inputs
set_false_path -from [get_ports a121_interrupt]

# Limites de IO provisorios: tambem restringem clk->a121_sck. O tempo de retorno
# fisico SCK->sensor->MISO requer dados reais da placa e do A121.
set_output_delay -clock [get_clocks clk] -min 0.0 [all_outputs]
set_output_delay -clock [get_clocks clk] -max $output_max_ns [all_outputs]
