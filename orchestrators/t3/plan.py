import argparse
import json
from pathlib import Path
import subprocess

HERE = Path(__file__).resolve().parent
TEAM = json.loads((HERE / "team.json").read_text())
PROJECT = json.loads((HERE / "xet.json").read_text())


def choose(role, author=None, unavailable=(), exhausted=()):
    providers = {pair[0] for pair in TEAM["models"].values()}
    if role == "reviewer" and author not in providers:
        raise ValueError("Informe o provedor que produziu a mudança.")
    for alias in TEAM["roles"][role]:
        provider, model = TEAM["models"][alias]
        if provider != author and provider not in exhausted and alias not in unavailable:
            return {"providerInstanceId": provider, "model": model}
    raise ValueError("Sem reserva elegível. Chame a pessoa.")


def capacity(available_mib, load, cpus, idle, swapping):
    if available_mib < 4096 or swapping or idle < 20:
        return 0
    if available_mib >= 6144 and load < cpus * 0.6 and idle >= 40:
        return 3
    return 2


def local_capacity():
    import os
    rows = subprocess.check_output(["vmstat", "1", "4"], text=True).splitlines()
    columns = rows[1].split()
    samples = [dict(zip(columns, map(int, row.split()))) for row in rows[3:]]
    if len(samples) != 3:
        raise ValueError("Amostras insuficientes.")
    memory = Path("/proc/meminfo").read_text().splitlines()
    available = next(int(row.split()[1]) for row in memory if row.startswith("MemAvailable:"))
    cpus = int(subprocess.check_output(["nproc"]))
    return capacity(available // 1024, os.getloadavg()[0], cpus,
                    min(row["id"] for row in samples),
                    any(row["si"] or row["so"] for row in samples))


def main():
    parser = argparse.ArgumentParser(description="Simula uma atribuição do Xet sem executá-la.")
    parser.add_argument("role", choices=TEAM["roles"])
    parser.add_argument("--active", type=int, choices=range(4), default=None)
    parser.add_argument("--author", choices=["codex", "claudeAgent", "opencode"])
    parser.add_argument("--unavailable", action="append", choices=TEAM["models"], default=[])
    parser.add_argument("--exhausted", action="append", choices=["codex", "claudeAgent", "opencode"], default=[])
    args = parser.parse_args()
    role = args.role
    try:
        if role == "implementer":
            limit = local_capacity()
            if args.active is None:
                raise ValueError("Informe --active com o total de tickets em andamento.")
            if args.active >= limit:
                raise ValueError("Adie a nova implementação por pressão de recursos.")
        target = choose(role, args.author, args.unavailable, args.exhausted)

    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.error(str(error))
    print(json.dumps({"isolation": PROJECT["isolation"][role], "target": target}, indent=2))


if __name__ == "__main__":
    main()
