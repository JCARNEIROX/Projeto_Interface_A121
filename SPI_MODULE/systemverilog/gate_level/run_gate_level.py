"""Prepara/executa um caso de sintese no Xcelium com modelos de celulas reais."""
import argparse
import json
from pathlib import Path
import re
import shlex
import shutil
import subprocess

HERE = Path(__file__).resolve().parent
TB = HERE / "a121_gate_level_tb.sv"


def require_file(path):
    if not path.is_file() or path.stat().st_size == 0:
        raise ValueError(f"Arquivo ausente ou vazio: {path}")
    return path


def read_case(case):
    manifest = require_file(case / "manifest.txt")
    meta = dict(line.split("=", 1) for line in manifest.read_text().splitlines() if "=" in line)
    half = int(meta["A121_HALF_PERIOD_CYCLES"])
    startup = int(meta["A121_STARTUP_CYCLES"])
    clock = float(meta["A121_CLOCK_PERIOD_NS"])
    if half < 1 or startup < 1 or clock <= 0:
        raise ValueError("Clock/parametros invalidos no manifest")
    netlist = require_file(case / "a121_spi_master_mapped.v")
    source = netlist.read_text()
    modules = re.findall(r"^\s*module\s+([A-Za-z_][A-Za-z0-9_$]*)\s*\(", source, re.M)
    if len(modules) != 1:
        raise ValueError("Esperado um unico modulo na netlist deste fluxo")
    return meta, half, startup, clock, netlist, modules[0], source


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--case", type=Path, required=True, help="Pasta de uma combinacao sintetizada")
    parser.add_argument("--cell-model", type=Path, action="append", help="Modelo(s) Verilog do PDK; pode repetir")
    parser.add_argument("--mode", choices=("functional", "sdf"), default="sdf")
    parser.add_argument("--output", type=Path, help="Pasta nova para esta execucao")
    parser.add_argument("--drive-ns", type=float, default=2.0, help="Atraso do estimulo apos negedge e do MISO apos SCK")
    parser.add_argument("--xrun", default="xrun")
    parser.add_argument("--waves", action="store_true")
    parser.add_argument("--bits", action="store_true")
    parser.add_argument("--prepare-only", action="store_true", help="Gera configuracao/comando sem iniciar Xcelium")
    args = parser.parse_args()
    case = args.case.resolve()
    meta, half, startup, clock, netlist, module, source = read_case(case)
    if not 0 < args.drive_ns < clock / 2:
        raise ValueError("--drive-ns deve ser maior que zero e menor que meio clk")
    if args.drive_ns >= clock * half:
        raise ValueError("A resposta sintetica MISO deve chegar antes da proxima borda SCK")

    if args.cell_model:
        models = [require_file(p.resolve()) for p in args.cell_model]
    else:
        # Somente o modelo do mesmo nome da Liberty, nunca selecionar slow para fast.
        candidate = case.parent / (Path(meta["A121_LIB_FILE"]).stem + ".v")
        models = [require_file(candidate)]
    definitions = set()
    for model in models:
        definitions.update(re.findall(r"^\s*module\s+(\w+)", model.read_text(), re.M))
    cells = set(re.findall(r"^\s+(\w+)\s+(?:\\\S+|\w+)\s*\(\s*\.", source, re.M))
    if cells - definitions:
        raise ValueError("Celulas sem modelo Verilog: " + ", ".join(sorted(cells - definitions)))

    sdf = case / "a121_spi_master_mapped.sdf"
    if args.mode == "sdf":
        sdf_source = require_file(sdf).read_text()
        design = re.search(r'\(DESIGN\s+"([^"]+)"\)', sdf_source)
        if not design or design[1] != module:
            raise ValueError("DESIGN do SDF diverge do nome do modulo na netlist")
        # Os SDFs atuais tem valores apenas em ::MAX. Nao usar MINIMUM para fast.
        if not re.search(r"\(\s*[^():]*:[^():]*:[^():]*[0-9][^():]*\)", sdf_source):
            raise ValueError("SDF sem coluna MAXIMUM preenchida; rever a exportacao")
    if not args.prepare_only and shutil.which(args.xrun) is None:
        raise ValueError("Xcelium nao encontrado. Carregue o ambiente Cadence ou use --prepare-only")

    output = (args.output or HERE / "resultados" / case.name / args.mode).resolve()
    if output.exists() and any(output.iterdir()):
        raise ValueError(f"Pasta ja contem arquivos: {output}; use outra --output")
    output.mkdir(parents=True, exist_ok=True)
    config = [f"`define GLS_DUT_MODULE {module}", f"`define GLS_HALF {half}",
              f"`define GLS_STARTUP {startup}", f"`define GLS_CLK_NS {clock}",
              f"`define GLS_DRIVE_NS {args.drive_ns}"]
    if args.mode == "sdf":
        config += ["`define GLS_USE_SDF", "`define GLS_SDF_FILE " + json.dumps(sdf.as_posix())]
    (output / "gate_level_config.svh").write_text("\n".join(config) + "\n")
    command = [args.xrun, "-64bit", "-sv", "-access", "+rwc", "-top", "a121_gate_level_tb",
               "+incdir+" + output.as_posix(), *map(str, models), str(netlist), str(TB), "-l", "xrun.log"]
    if args.waves:
        command.append("+waves")
    if args.bits:
        command.append("+bits")
    run = {"case": str(case), "mode": args.mode, "module": module, "clock_ns": clock,
           "half": half, "startup": startup, "drive_ns": args.drive_ns,
           "models": list(map(str, models)), "sdf": str(sdf) if args.mode == "sdf" else None,
           "sdf_column": "MAXIMUM" if args.mode == "sdf" else None,
           "cwd": str(output), "command": command}
    (output / "run.json").write_text(json.dumps(run, indent=2) + "\n")
    (output / "command.txt").write_text(shlex.join(command) + "\n")
    print(f"Caso: {case.name}; modulo: {module}")
    print(f"Clock={clock} ns; half={half}; startup={startup}; modo={args.mode}")
    print(f"Pasta da execucao: {output}")
    print(shlex.join(command))
    if args.prepare_only:
        print("PREPARADO: Xcelium nao executado; nao ha resultado de simulacao.")
        return
    with (output / "console.log").open("w") as log:
        result = subprocess.run(command, cwd=output, stdout=log, stderr=subprocess.STDOUT)
    logs = (output / "console.log").read_text(errors="replace")
    if (output / "xrun.log").is_file():
        logs += (output / "xrun.log").read_text(errors="replace")
    if result.returncode != 0 or "GLS_PASS:" not in logs:
        raise ValueError(f"Simulacao nao aprovada; consultar {output / 'console.log'}")
    if args.mode == "sdf":
        annotation = require_file(output / "sdf_annotation.log")
        logs += annotation.read_text(errors="replace")
        if re.search(r"\*[WEF],SDF[A-Z0-9]+", logs):
            raise ValueError("Diagnosticos de anotacao SDF encontrados; revisar xrun.log/sdf_annotation.log")
        print("TB_PASS: transporte verificado. Conferir tambem estatisticas de anotacao e timing checks nos logs.")
    else:
        print("TB_PASS: transporte da netlist sem anotacao SDF verificado.")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, OSError) as exc:
        raise SystemExit(str(exc)) from exc
