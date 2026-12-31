import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

BASES = ("main", "develop")


def run(*args, cwd=None):
    return subprocess.check_output(args, cwd=cwd, text=True, stderr=subprocess.PIPE).strip()


def succeeds(*args, cwd=None):
    return subprocess.run(args, cwd=cwd, capture_output=True).returncode == 0


def worktrees(main):
    entry = {}
    for field in run("git", "worktree", "list", "--porcelain", "-z", cwd=main).split("\0"):
        if not field:
            if entry:
                yield entry
            entry = {}
            continue
        key, _, value = field.partition(" ")
        entry[key] = value
    if entry:
        yield entry


def disposable(path, main):
    managed = Path.home() / ".t3" / "worktrees"
    sibling = re.fullmatch(re.escape(main.name) + r"-\d+(-.+)?", path.name)
    return path.is_relative_to(managed.resolve()) or bool(sibling and path.parent == main.parent)


def slot_of(path):
    ports = path / ".env.ports"
    if not ports.is_file():
        return None
    found = re.search(r"^XET_SLOT=([a-z0-9][a-z0-9_-]*)$", ports.read_text(), re.M)
    return found and found.group(1)


def remove_containers(slot, warnings):
    if not slot or not slot.startswith("t3-"):
        return
    names = [f"xet-dev-db-{slot}", f"xet-e2e-db-{slot}"]
    try:
        containers = run("docker", "ps", "-a", "--format", "{{.Names}}").split()
        for name in names:
            if name in containers:
                run("docker", "rm", "-f", name)
        if names[0] in run("docker", "volume", "ls", "--format", "{{.Name}}").split():
            run("docker", "volume", "rm", names[0])
    except (OSError, subprocess.CalledProcessError):
        warnings.append(f"Docker não respondeu; confira à mão os contêineres e o volume: {', '.join(names)}")


def keep_evidence(path, main, number):
    source = path / ".verify-app" / "runs"
    if not source.is_dir():
        return
    target = Path.home() / ".t3" / "evidence" / main.name / str(number) / path.name
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.move(str(source), str(target))
    print(f"Evidência preservada em {target}")


def cleanup(number):
    main = Path(run("git", "rev-parse", "--show-toplevel")).resolve()
    if Path(run("git", "rev-parse", "--absolute-git-dir")).resolve() != main / ".git":
        raise ValueError("Execute na pasta principal do repositório.")
    pr = json.loads(run("gh", "pr", "view", str(number), "--json",
                        "state,headRefName,headRefOid,baseRefName,isCrossRepository,"
                        "commits,closingIssuesReferences"))
    branch, head, base = pr["headRefName"], pr["headRefOid"], pr["baseRefName"]
    if pr["state"] != "MERGED":
        raise ValueError(f"PR #{number} não foi mergeado. Nada foi apagado.")
    if pr["isCrossRepository"] or branch in (*BASES, base):
        raise ValueError(f"A branch {branch} não é apagável por esta rotina.")

    local = f"refs/heads/{branch}"
    has_local = succeeds("git", "show-ref", "--verify", "--quiet", local)
    if has_local and run("git", "rev-parse", local) != head:
        raise ValueError(f"A branch local {branch} difere do que foi mergeado. Nada foi apagado.")
    remote = run("git", "ls-remote", "origin", local).split()
    if remote and remote[0] != head:
        raise ValueError(f"A branch remota {branch} recebeu commits depois do merge. Nada foi apagado.")

    run("git", "fetch", "--quiet", "origin", base)
    closing = [issue["number"] for issue in pr["closingIssuesReferences"]]
    issues = {str(n) for n in closing} | set(re.findall(r"(?<!\d)(\d+)-", branch))
    commits = {commit["oid"] for commit in pr["commits"]} | {head}

    def provisional(name):
        return (name.startswith("t3/")
                and any(re.search(rf"(?<!\d){n}(?!\d)", name) for n in issues)
                and succeeds("git", "merge-base", "--is-ancestor", name, f"origin/{base}"))

    warnings = []
    for entry in list(worktrees(main)):
        path = Path(entry["worktree"]).resolve()
        name = entry.get("branch", "").removeprefix("refs/heads/")
        ours = name == branch or (provisional(name) if name else entry.get("HEAD") in commits)
        if path == main or not ours or not disposable(path, main):
            continue
        if not path.is_dir():
            run("git", "worktree", "prune", cwd=main)
            continue
        if "locked" in entry or run("git", "status", "--porcelain", cwd=path):
            warnings.append(f"Worktree mantida, com trabalho pendente ou travada: {path}")
            continue
        slot = slot_of(path)
        keep_evidence(path, main, number)
        remove_containers(slot, warnings)
        run("git", "worktree", "remove", str(path), cwd=main)
        print(f"Worktree removida: {path}")

    checked_out = {e.get("branch", "").removeprefix("refs/heads/") for e in worktrees(main)}
    local_branches = run("git", "for-each-ref", "--format=%(refname:short)", "refs/heads").split()
    for name in local_branches:
        if name != branch and not provisional(name):
            continue
        if name in checked_out:
            warnings.append(f"Branch mantida, em uso numa worktree: {name}")
            continue
        run("git", "branch", "-D", name)
        print(f"Branch local apagada: {name}")
    if remote:
        run("git", "push", "--quiet", f"--force-with-lease={local}:{head}", "origin", f":{local}")
        print(f"Branch remota apagada: {branch}")

    for issue in closing:
        labels = json.loads(run("gh", "issue", "view", str(issue), "--json", "labels"))["labels"]
        if any(label["name"] == "in-progress" for label in labels):
            run("gh", "issue", "edit", str(issue), "--remove-label", "in-progress")
            print(f"Rótulo in-progress retirado da #{issue}")
    return warnings


def main():
    if len(sys.argv) != 2 or not sys.argv[1].isdigit():
        sys.exit("Uso: cleanup.py <número do PR>, na pasta principal do repositório.")
    try:
        warnings = cleanup(int(sys.argv[1]))
    except ValueError as error:
        sys.exit(str(error))
    except subprocess.CalledProcessError as error:
        sys.exit(f"Falhou: {' '.join(error.cmd)}\n{error.stderr or ''}")
    for warning in warnings:
        print(warning, file=sys.stderr)
    sys.exit(1 if warnings else 0)


if __name__ == "__main__":
    main()
