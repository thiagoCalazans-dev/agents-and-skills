import fcntl
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys
import tempfile

PORTS = (5440, 8090, 5173, 18080, 18081, 15173, 15432, 25440, 28090, 28091, 25173)
OFFSETS = range(800, 2000, 100)


def allocate(reserved, listening):
    for offset in OFFSETS:
        if offset not in reserved and not any(p + offset in listening for p in PORTS):
            return offset
    raise ValueError("Sem portas livres. Aguarde a liberação de uma worktree.")


def read_reservation(path):
    if path.is_symlink():
        raise ValueError(f"Arquivo de portas simbólico em {path.parent}")
    if not path.exists():
        return None
    values = [s.split("=", 1)[1] for s in path.read_text().splitlines()
              if s.startswith("XET_PORT_OFFSET=")]
    if len(values) != 1 or not values[0].isdigit():
        raise ValueError(f"Offset inválido em {path.parent}")
    slots = [s.split("=", 1)[1] for s in path.read_text().splitlines()
             if s.startswith("XET_SLOT=")]
    if len(slots) != 1 or not re.fullmatch(r"[a-z0-9][a-z0-9_-]*", slots[0]):
        raise ValueError(f"Slot inválido em {path.parent}")
    offset = int(values[0])
    if offset not in range(100, 2000, 100):
        raise ValueError(f"Offset fora da faixa em {path.parent}")
    return offset, slots[0]


def reservations(paths):
    offsets, slots = set(), set()
    for path in paths:
        entry = read_reservation(path)
        if entry is None:
            continue
        offset, slot = entry
        if offset in offsets or slot in slots:
            raise ValueError(f"Offset ou slot repetido em {path.parent}")
        offsets.add(offset)
        slots.add(slot)
    return offsets, slots


def setup():
    def git(*args):
        return subprocess.check_output(["git", *args], text=True).strip()

    root = Path(git("rev-parse", "--show-toplevel")).resolve()
    common = Path(git("rev-parse", "--git-common-dir")).resolve()
    if root != Path.cwd() or common == Path(git("rev-parse", "--absolute-git-dir")).resolve():
        raise ValueError("Execute somente na raiz de uma worktree vinculada.")
    if git("remote", "get-url", "origin").removesuffix(".git").split("/")[-2:] not in (
        ["gcaspp-labs", "xet"], ["git@github.com:gcaspp-labs", "xet"]
    ):
        raise ValueError("Repositório diferente do Xet.")
    with (common / "xet-t3-ports.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        roots = [Path(s[9:]).resolve() for s in git("worktree", "list", "--porcelain", "-z").split("\0")
                 if s.startswith("worktree ")]
        if root not in roots:
            raise ValueError("Pasta fora da lista de worktrees.")
        path = root / ".env.ports"
        reserved, slots = reservations(r / path.name for r in roots)
        entry = read_reservation(path)
        if entry is not None:
            offset, slot = entry
            print(f"Configuração preservada em {root}, offset {offset}")
            return
        addresses = subprocess.check_output(["ss", "-H", "-ltn"], text=True)
        listening = {int(row.split()[3].rsplit(":", 1)[1]) for row in addresses.splitlines()}
        offset = allocate(reserved, listening)
        slot = "t3-" + secrets.token_hex(6)
        while slot in slots:
            slot = "t3-" + secrets.token_hex(6)
        with tempfile.NamedTemporaryFile(dir=root, mode="w", delete=False) as tmp:
            tmp.write(f"XET_SLOT={slot}\nXET_PORT_OFFSET={offset}\nE2E_WORKERS=2\n")
        try:
            os.link(tmp.name, path)
        finally:
            os.unlink(tmp.name)
        print(f"{root} {slot} offset {offset}")


if __name__ == "__main__":
    try:
        setup()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
