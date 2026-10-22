#!/usr/bin/env tclsh
# Executar com tclsh no servidor Cadence. --dry-run testa a configuracao local.
set script_dir [file dirname [info script]]
source [file join $script_dir config_a121.tcl]
set setup [file join $script_dir setup_a121_spi_master.tcl]
set rtl [file join $script_dir .. rtl a121_spi_master.sv]
set sdc [file join $script_dir .. rtl a121_spi_master.sdc]

proc usage {} {
    puts "Uso: tclsh run_matrix.tcl ?--libs slow,fast? ?--lib-file nome=/path/arquivo.lib? ?--power 0|1|both? ?--timing 0|1|both?"
    puts "       ?--clock-ns 20? ?--half 4? ?--startup 100000? ?--input-max-ns 2? ?--output-max-ns 2?"
    puts "       ?--output /path/resultados? ?--genus /path/genus? ?--dry-run?"
}
proc positive_real {name value} {
    if {![string is double -strict $value] || $value <= 0} {
        error "$name deve ser um numero positivo; recebido: $value"
    }
}
proc nonnegative_real {name value} {
    if {![string is double -strict $value] || $value < 0} {
        error "$name deve ser um numero nao negativo; recebido: $value"
    }
}
proc mode_values {name value} {
    if {$value eq "both"} {return {0 1}}
    if {$value eq "0" || $value eq "1"} {return [list $value]}
    error "$name aceita apenas 0, 1 ou both"
}

set selected_libs {slow fast}
set power_choice both
set timing_choice both
set clock_ns 20.0
set half 4
set startup 100000
set input_max_ns 2.0
set output_max_ns 2.0
set output_root [file join $script_dir resultados]
set genus_bin genus
set dry_run 0

while {[llength $argv] > 0} {
    set flag [lindex $argv 0]
    set argv [lrange $argv 1 end]
    if {$flag eq "--help"} {usage; exit 0}
    if {$flag eq "--dry-run"} {set dry_run 1; continue}
    if {[llength $argv] == 0} {error "Falta valor para $flag"}
    set value [lindex $argv 0]
    set argv [lrange $argv 1 end]
    switch -- $flag {
        --libs {set selected_libs [split $value ,]}
        --lib-file {
            set sep [string first = $value]
            if {$sep < 1} {error "--lib-file requer nome=/caminho/celulas.lib"}
            set name [string range $value 0 [expr {$sep - 1}]]
            set path [string range $value [expr {$sep + 1}] end]
            if {![regexp {^[A-Za-z0-9_-]+$} $name] || $path eq ""} {
                error "Nome ou caminho invalido em --lib-file"
            }
            dict set a121_libraries $name $path
        }
        --power {set power_choice $value}
        --timing {set timing_choice $value}
        --clock-ns {set clock_ns $value}
        --half {set half $value}
        --startup {set startup $value}
        --input-max-ns {set input_max_ns $value}
        --output-max-ns {set output_max_ns $value}
        --output {set output_root $value}
        --genus {set genus_bin $value}
        default {error "Opcao desconhecida: $flag"}
    }
}

positive_real --clock-ns $clock_ns
nonnegative_real --input-max-ns $input_max_ns
nonnegative_real --output-max-ns $output_max_ns
foreach {name value} [list --half $half --startup $startup] {
    if {![string is integer -strict $value] || $value < 1} {
        error "$name deve ser um inteiro >= 1"
    }
}
# O plano do A121 limita SCK a 50 MHz: f_SCK = 1000/(2*half*clock_ns) MHz.
if {$clock_ns * $half < 10.0} {
    error "SCK excederia 50 MHz: half=$half e clock=$clock_ns ns"
}
set powers [mode_values --power $power_choice]
set timings [mode_values --timing $timing_choice]
if {[llength $selected_libs] == 0} {error "Selecione pelo menos uma biblioteca"}
foreach name $selected_libs {
    if {![dict exists $a121_libraries $name]} {
        error "Biblioteca desconhecida: $name. Opcoes: [dict keys $a121_libraries]"
    }
    if {![regexp {^[A-Za-z0-9_-]+$} $name]} {error "Nome de biblioteca invalido: $name"}
    if {!$dry_run && ![file isfile [dict get $a121_libraries $name]]} {
        error "Liberty nao encontrada para $name: [dict get $a121_libraries $name]"
    }
}
foreach path [list $setup $rtl $sdc] {
    if {![file isfile $path]} {error "Arquivo de entrada nao encontrado: $path"}
}
if {!$dry_run && [auto_execok $genus_bin] eq ""} {
    error "Genus nao encontrado: $genus_bin. Carregue o ambiente Cadence ou use --genus."
}
if {[file pathtype $output_root] eq "relative"} {
    set output_root [file join [pwd] $output_root]
}
set clock_tag [string map {. p} $clock_ns]
set cases {}
foreach name $selected_libs {
    foreach power $powers {
        foreach timing $timings {
            set tag "${name}_p${power}_t${timing}_clk${clock_tag}_h${half}_s${startup}"
            set run_dir [file join $output_root $tag]
            if {!$dry_run && [file exists $run_dir]} {
                error "Saida ja existe: $run_dir. Use outra pasta --output para preservar os relatorios."
            }
            lappend cases [list $name [dict get $a121_libraries $name] $power $timing $tag $run_dir]
        }
    }
}
puts "Matriz A121: [llength $cases] sinteses; clock=$clock_ns ns; half=$half; startup=$startup"
foreach item $cases {
    lassign $item name lib power timing tag run_dir
    puts "$tag -> $lib"
}
if {$dry_run} {
    puts "DRY RUN: nenhum Genus foi iniciado e nenhum relatorio foi criado."
    exit 0
}

file mkdir $output_root
set summary [open [file join $output_root matrix.tsv] w]
puts $summary "caso\tbiblioteca\tpotencia\ttiming\tstatus\tpasta"
set failures 0
foreach item $cases {
    lassign $item name lib power timing tag run_dir
    file mkdir $run_dir
    set ::env(A121_LIB_FILE) $lib
    set ::env(A121_OUTPUT_DIR) $run_dir
    set ::env(A121_RUN_NAME) $tag
    set ::env(A121_POWER_OPT) $power
    set ::env(A121_TIMING_OPT) $timing
    set ::env(A121_CLOCK_PERIOD_NS) $clock_ns
    set ::env(A121_HALF_PERIOD_CYCLES) $half
    set ::env(A121_STARTUP_CYCLES) $startup
    set ::env(A121_INPUT_MAX_NS) $input_max_ns
    set ::env(A121_OUTPUT_MAX_NS) $output_max_ns
    puts "Executando $tag"
    set cmd [list $genus_bin -no_gui -batch -abort_on_error \
        -log [file join $run_dir genus] -files $setup]
    if {[catch {exec -- {*}$cmd > [file join $run_dir console.log] 2>@1} message]} {
        incr failures
        set status FAIL
        puts stderr "FALHA $tag: $message; veja [file join $run_dir console.log]"
    } else {
        set missing {}
        foreach artifact {manifest.txt qor.rpt area.rpt timing.rpt power.rpt cells.rpt a121_spi_master_mapped.v a121_spi_master_mapped.sdc a121_spi_master_mapped.sdf} {
            set artifact_path [file join $run_dir $artifact]
            if {![file isfile $artifact_path] || [file size $artifact_path] == 0} {
                lappend missing $artifact
            }
        }
        if {[llength $missing] > 0} {
            incr failures
            set status FAIL
            puts stderr "FALHA $tag: arquivos ausentes ou vazios: $missing"
        } else {
            set status PASS
            puts "PASS $tag"
        }
    }
    puts $summary "$tag\t$name\t$power\t$timing\t$status\t$run_dir"
    flush $summary
}
close $summary
puts "Concluido: [llength $cases] casos, $failures falha(s). Resumo: [file join $output_root matrix.tsv]"
if {$failures > 0} {exit 1}
