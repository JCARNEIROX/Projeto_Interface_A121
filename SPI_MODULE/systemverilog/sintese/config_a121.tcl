# Ajuste este diretorio ao PDK disponivel no servidor com Genus.
# Os nomes slow/fast do rascunho original foram preservados.
if {[info exists ::env(A121_PDK_TIMING_DIR)]} {
    set timing_dir $::env(A121_PDK_TIMING_DIR)
} else {
    set timing_dir /pdk/gpdk045/gsclib045_svt_v4.7/gsclib045/timing
}
set a121_libraries [dict create \
    slow [file join $timing_dir slow_vdd1v0_basicCells.lib] \
    fast [file join $timing_dir fast_vdd1v2_basicCells.lib]]
