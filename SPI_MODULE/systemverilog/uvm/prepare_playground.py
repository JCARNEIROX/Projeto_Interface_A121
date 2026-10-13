"""Gera dois arquivos para copiar no EDA Playground. Nao envia nem simula."""
from pathlib import Path
import argparse
import re

ROOT = Path(__file__).resolve().parent
OUT = ROOT.parent / "resultados" / "eda_uvm"


def positive(text):
    value = int(text)
    if value < 1:
        raise argparse.ArgumentTypeError("use a positive integer")
    return value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--half", type=positive, default=4)
    parser.add_argument("--startup", type=positive, default=5)
    args = parser.parse_args()
    package = (ROOT / "a121_uvm_pkg.sv").read_text(encoding="utf-8")
    def expand(match):
        name = match.group(1)
        return "// ---- " + name + " ----\n" + (ROOT / name).read_text(encoding="utf-8")
    # Mantem uvm_macros.svh: fornecido pela biblioteca UVM do simulador.
    package = re.sub(r'`include "(a121_[a-z_]+\.svh)"', expand, package)
    top = (ROOT / "a121_uvm_top.sv").read_text(encoding="utf-8")
    top = top.replace("HALF_PERIOD_CYCLES=4;", f"HALF_PERIOD_CYCLES={args.half};")
    top = top.replace("STARTUP_CYCLES=5;", f"STARTUP_CYCLES={args.startup};")
    parts = [(ROOT / "a121_spi_if.sv").read_text(encoding="utf-8"), package,
             (ROOT / "a121_spi_assertions.sv").read_text(encoding="utf-8"), top]
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "design.sv").write_text((ROOT.parent / "rtl/a121_spi_master.sv").read_text(encoding="utf-8"), encoding="utf-8")
    (OUT / "testbench.sv").write_text("\n".join(parts), encoding="utf-8")
    print(f"Generated only (not simulated): {OUT}")
    print(f"DUT: a121_spi_master; half={args.half}; startup={args.startup}; clk=50 MHz")


if __name__ == "__main__":
    main()
