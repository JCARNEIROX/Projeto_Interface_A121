// Configuracao da netlist slow_p1_t0_clk20p0_h4_s100000.
// Conferida com manifest.txt e DESIGN do SDF. Caminhos relativos a gate_level/.
`define GLS_DUT_MODULE a121_spi_master_HALF_PERIOD_CYCLES4_STARTUP_CYCLES100000
`define GLS_HALF 4
`define GLS_STARTUP 100000
`define GLS_CLK_NS 20.0
`define GLS_DRIVE_NS 2.0
`ifndef GLS_FUNCTIONAL
    `define GLS_USE_SDF
    `define GLS_SDF_FILE "../sintese/resultados/slow_p1_t0_clk20p0_h4_s100000/a121_spi_master_mapped.sdf"
`endif
