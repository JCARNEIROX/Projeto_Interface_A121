"""Run A121 tests by default; --generic/--legacy opt into historical cores."""
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "resultados"


def run(args):
    result = subprocess.run(args, cwd=OUT, text=True, capture_output=True, timeout=60)
    if result.stdout:
        print(result.stdout, end="")
    if result.stderr:
        print(result.stderr, end="", file=sys.stderr)
    result.check_returncode()
    return result.stdout


def main():
    for tool in ("iverilog", "vvp"):
        if shutil.which(tool) is None:
            raise SystemExit(f"Missing {tool}: install Icarus Verilog and add it to PATH.")
    OUT.mkdir(exist_ok=True)
    if "--legacy" in sys.argv:
        target = OUT / "legacy_review.vvp"
        sources = sorted((ROOT.parent / "modules").glob("*/rtl/*.v"))
        if not sources:
            raise SystemExit("--legacy requires the original Verilog files in SPI_MODULE/modules; run without --legacy for A121.")
        run(["iverilog", "-g2012", "-Wall", "-s", "spi_legacy_review_tb",
             "-o", str(target), *map(str, sources),
             str(ROOT / "tb/spi_legacy_review_tb.sv")])
        output = run(["vvp", str(target)])
        (OUT / "legacy_review.log").write_text(output, encoding="utf-8")
        if "PASS: three legacy defects reproduced" not in output:
            raise SystemExit("Legacy reproduction did not complete.")
    generic_cases = ((4, 16), (1, 16), (3, 8), (1, 1)) if "--generic" in sys.argv else ()
    for slaves, bits in generic_cases:
        target = OUT / f"spi_{slaves}_{bits}.vvp"
        run(["iverilog", "-g2012", "-Wall", "-s", "spi_master_system_tb",
             f"-Pspi_master_system_tb.N_SLAVES={slaves}",
             f"-Pspi_master_system_tb.MAX_BITS={bits}", "-o", str(target),
             str(ROOT / "rtl/spi_master_system_old.sv"),
             str(ROOT / "tb/spi_master_system_tb.sv")])
        output = run(["vvp", str(target)] + (["+waves"] if "--waves" in sys.argv else []))
        (OUT / f"spi_{slaves}_{bits}.log").write_text(output, encoding="utf-8")
        if "PASS:" not in output:
            raise SystemExit("Simulation ended without completion marker.")
        if "--waves" in sys.argv:
            (OUT / "spi_master_system_sv.vcd").replace(OUT / f"spi_{slaves}_{bits}.vcd")
    for half_period, startup in ((1, 3), (2, 5), (4, 7)):
        target = OUT / f"a121_{half_period}_{startup}.vvp"
        run(["iverilog", "-g2012", "-Wall", "-s", "a121_spi_master_tb",
             f"-Pa121_spi_master_tb.HALF_PERIOD_CYCLES={half_period}",
             f"-Pa121_spi_master_tb.STARTUP_CYCLES={startup}", "-o", str(target),
             str(ROOT / "rtl/a121_spi_master.sv"),
             str(ROOT / "tb/a121_spi_master_tb.sv")])
        output = run(["vvp", str(target)] + (["+waves"] if "--waves" in sys.argv else []))
        (OUT / f"a121_{half_period}_{startup}.log").write_text(output, encoding="utf-8")
        if "PASS:" not in output:
            raise SystemExit("A121 simulation ended without completion marker.")
        if "--waves" in sys.argv:
            (OUT / "a121_spi_master.vcd").replace(OUT / f"a121_{half_period}_{startup}.vcd")


if __name__ == "__main__":
    main()
