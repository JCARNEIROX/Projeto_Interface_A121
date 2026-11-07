#!/usr/bin/env bash
# Abre as ondas existentes; nao executa novamente a simulacao.
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    echo "Uso: bash open_waves.sh [arquivo.vcd]"
    echo "Padrao: gate_level.vcd nesta pasta (fluxo direto slow_p1_t0)."
    exit 0
fi
if (( $# > 1 )); then
    echo "Uso: bash open_waves.sh [arquivo.vcd]" >&2
    exit 2
fi

wave_file="${1:-$script_dir/gate_level.vcd}"
if [[ ! -s "$wave_file" ]]; then
    echo "Arquivo de ondas ausente ou vazio: $wave_file" >&2
    echo "Execute primeiro o teste gate level com +waves; consulte README.md." >&2
    exit 1
fi
if ! command -v simvision >/dev/null 2>&1; then
    echo "SimVision nao encontrado no PATH. Carregue o ambiente Cadence/Xcelium." >&2
    exit 1
fi
if [[ -z "${DISPLAY:-}" ]]; then
    echo "DISPLAY nao definido. Use uma sessao grafica ou SSH com encaminhamento X11." >&2
    exit 1
fi

echo "Abrindo no SimVision: $wave_file"
exec simvision "$wave_file"
