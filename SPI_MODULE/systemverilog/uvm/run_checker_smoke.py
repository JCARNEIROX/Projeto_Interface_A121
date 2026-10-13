"""Smoke local: assertions imediatas, sem UVM e sem SVA concorrente."""
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parent
OUT = ROOT.parent / "resultados" / "uvm_checker"


def run_case(half, startup, wrong_checker=False):
    name = f"half{half}_startup{startup}" + ("_negative" if wrong_checker else "")
    target = OUT / f"{name}.vvp"
    args = ["iverilog", "-g2012", "-Wall", "-DA121_CHECKER_STANDALONE", "-DA121_NO_SVA",
            "-s", "a121_checker_smoke_tb",
            f"-Pa121_checker_smoke_tb.HALF_PERIOD_CYCLES={half}",
            f"-Pa121_checker_smoke_tb.STARTUP_CYCLES={startup}"]
    if wrong_checker:
        args += [f"-Pa121_checker_smoke_tb.CHECK_HALF={half+1}"]
    args += ["-o", str(target), str(ROOT.parent / "rtl/a121_spi_master.sv"),
             str(ROOT.parent / "tb/a121_spi_master_tb.sv"),
             str(ROOT / "a121_spi_assertions.sv"), str(ROOT / "a121_checker_smoke_tb.sv")]
    compile_result = subprocess.run(args, cwd=OUT, text=True, capture_output=True, timeout=60)
    (OUT / f"{name}_compile.log").write_text(compile_result.stdout + compile_result.stderr, encoding="utf-8")
    compile_result.check_returncode()
    result = subprocess.run(["vvp", str(target), "+quiet_bits"], cwd=OUT,
                            text=True, capture_output=True, timeout=60)
    output = result.stdout + result.stderr
    (OUT / f"{name}.log").write_text(output, encoding="utf-8")
    if wrong_checker:
        if result.returncode == 0 or not any(tag in output for tag in ("PIN_SETUP", "PIN_PERIOD")):
            raise SystemExit("Negative control failed: timing mismatch was not detected.")
        print(f"EXPECTED FAIL detected: {name} (checker timing intentionally wrong)")
    else:
        result.check_returncode()
        if "PASS:" not in output:
            raise SystemExit(f"Simulation did not complete: {name}")
        print(f"PASS immediate assertions: {name}")


def main():
    for tool in ("iverilog", "vvp"):
        if shutil.which(tool) is None:
            raise SystemExit(f"Missing tool: {tool}")
    OUT.mkdir(parents=True, exist_ok=True)
    for half, startup in ((1, 1), (3, 5), (4, 5)):
        run_case(half, startup)
    run_case(1, 1, wrong_checker=True)
    print("UVM classes and concurrent SVA were NOT compiled or simulated by this smoke.")


if __name__ == "__main__":
    main()
