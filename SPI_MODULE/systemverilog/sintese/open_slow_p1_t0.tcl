# Executar com: genus -files SPI_MODULE/systemverilog/sintese/open_slow_p1_t0.tcl
# Carrega o resultado mapeado existente, sem refazer a sintese.
set script_dir [file dirname [file normalize [info script]]]
set case_dir [file join $script_dir resultados slow_p1_t0_clk20p0_h4_s100000]
set manifest_file [file join $case_dir manifest.txt]
set netlist_file [file join $case_dir a121_spi_master_mapped.v]
set mapped_sdc [file join $case_dir a121_spi_master_mapped.sdc]

foreach path [list $manifest_file $netlist_file $mapped_sdc] {
    if {![file isfile $path] || [file size $path] == 0} {
        error "Resultado ausente ou vazio: $path"
    }
}

# Ler como dados, sem executar o conteudo do manifest.
set channel [open $manifest_file r]
set manifest_text [read $channel]
close $channel
if {![regexp -line {^A121_LIB_FILE=(.+)$} $manifest_text -> lib_file]} {
    error "A121_LIB_FILE nao encontrado em $manifest_file"
}
# Permite localizar a mesma Liberty em outra instalacao do PDK.
if {[info exists ::env(A121_LIB_FILE)] && $::env(A121_LIB_FILE) ne ""} {
    set lib_file $::env(A121_LIB_FILE)
}
if {![file isfile $lib_file]} {
    error "Liberty nao encontrada: $lib_file. Defina A121_LIB_FILE com o caminho da biblioteca slow usada na sintese."
}

set_db library [list $lib_file]
read_netlist $netlist_file
read_sdc $mapped_sdc
check_design -unresolved
puts "A121: netlist carregada de $case_dir"
puts "A121: selecione o modulo na hierarquia da GUI e abra a visualizacao de esquematico."
gui_show
