# Sintese logica isolada de a121_spi_master no Genus (Stylus/Common UI).
# Parametros vem de run_matrix.tcl por variaveis de ambiente.
set script_dir [file dirname [info script]]
set rtl_file [file join $script_dir .. rtl a121_spi_master.sv]
set sdc_file [file join $script_dir .. rtl a121_spi_master.sdc]
set top a121_spi_master

foreach key {A121_LIB_FILE A121_OUTPUT_DIR A121_RUN_NAME A121_POWER_OPT A121_TIMING_OPT A121_CLOCK_PERIOD_NS A121_HALF_PERIOD_CYCLES A121_STARTUP_CYCLES A121_INPUT_MAX_NS A121_OUTPUT_MAX_NS} {
    if {![info exists ::env($key)] || $::env($key) eq ""} {
        error "Variavel obrigatoria ausente: $key. Use run_matrix.tcl."
    }
}
set lib_file $::env(A121_LIB_FILE)
set run_dir $::env(A121_OUTPUT_DIR)
if {![file isfile $lib_file]} {error "Biblioteca Liberty nao encontrada: $lib_file"}
if {![file isfile $rtl_file]} {error "RTL nao encontrado: $rtl_file"}
if {![file isfile $sdc_file]} {error "SDC nao encontrado: $sdc_file"}
file mkdir $run_dir

puts "A121_SINT: run=$::env(A121_RUN_NAME)"
puts "A121_SINT: lib=$lib_file power=$::env(A121_POWER_OPT) timing=$::env(A121_TIMING_OPT)"
puts "A121_SINT: clk=$::env(A121_CLOCK_PERIOD_NS)ns half=$::env(A121_HALF_PERIOD_CYCLES) startup=$::env(A121_STARTUP_CYCLES)"

# Uma invocacao Genus por caso: bibliotecas e esforcos nunca herdam estado de
# uma sintese anterior. Nao se faz leitura de LEF na sintese puramente logica.
set_db library [list $lib_file]
if {$::env(A121_POWER_OPT) eq "1"} {
    set_db design_power_effort high
}
if {$::env(A121_TIMING_OPT) eq "1"} {
    set_db syn_generic_effort high
    set_db syn_map_effort high
    set_db syn_opt_effort high
} else {
    set_db syn_generic_effort medium
    set_db syn_map_effort medium
}

read_hdl -sv $rtl_file
elaborate -parameters [list \
    [list HALF_PERIOD_CYCLES $::env(A121_HALF_PERIOD_CYCLES)] \
    [list STARTUP_CYCLES $::env(A121_STARTUP_CYCLES)]] $top
check_design -unresolved
read_sdc $sdc_file

syn_generic
syn_map
if {$::env(A121_TIMING_OPT) eq "1"} {syn_opt}

report_qor    > [file join $run_dir qor.rpt]
report_area   > [file join $run_dir area.rpt]
report_timing > [file join $run_dir timing.rpt]
report_power  > [file join $run_dir power.rpt]
report_gates  > [file join $run_dir cells.rpt]
write_hdl     > [file join $run_dir ${top}_mapped.v]
write_sdc     > [file join $run_dir ${top}_mapped.sdc]
# Exportar depois da ultima etapa de sintese para corresponder a netlist acima.
# Atrasos pre-layout: nao incluem parasitas extraidos do roteamento.
set sdf_file [file join $run_dir ${top}_mapped.sdf]
write_sdf -nonegchecks -edges check_edge -timescale ns \
    -recrem split -setuphold split > $sdf_file

set manifest [open [file join $run_dir manifest.txt] w]
foreach key {A121_RUN_NAME A121_LIB_FILE A121_POWER_OPT A121_TIMING_OPT A121_CLOCK_PERIOD_NS A121_HALF_PERIOD_CYCLES A121_STARTUP_CYCLES A121_INPUT_MAX_NS A121_OUTPUT_MAX_NS} {
    puts $manifest "$key=$::env($key)"
}
puts $manifest "RTL=$rtl_file"
puts $manifest "SDC=$sdc_file"
puts $manifest "SDF=$sdf_file"
puts $manifest "SDF_OPTIONS=-nonegchecks -edges check_edge -timescale ns -recrem split -setuphold split"
close $manifest
puts "A121_SINT: relatorios e netlist em $run_dir"
