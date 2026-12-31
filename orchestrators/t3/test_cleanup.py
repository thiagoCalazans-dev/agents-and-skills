import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest

SCRIPT = Path(__file__).resolve().parent / "cleanup.py"

FAKE_GH = """#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
data = Path(os.environ["FAKE_DATA"])
if sys.argv[1:3] == ["pr", "view"]:
    print((data / "pr.json").read_text())
elif sys.argv[1:3] == ["issue", "view"]:
    print(json.dumps({"labels": [{"name": "in-progress"}]}))
else:
    (data / "edited").write_text(" ".join(sys.argv[1:]))
"""


class Cleanup(unittest.TestCase):
    def setUp(self):
        temporary = TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.tmp = Path(temporary.name).resolve()
        (self.tmp / "bin").mkdir()
        for name, body in (("gh", FAKE_GH), ("docker", "#!/bin/sh\nexit 1\n")):
            (self.tmp / "bin" / name).write_text(body)
            (self.tmp / "bin" / name).chmod(0o755)
        self.env = {**os.environ, "HOME": str(self.tmp), "FAKE_DATA": str(self.tmp),
                    "PATH": f"{self.tmp / 'bin'}:{os.environ['PATH']}",
                    "GIT_CONFIG_GLOBAL": os.devnull,
                    "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@example.com",
                    "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@example.com"}
        self.origin, self.repo = self.tmp / "origin.git", self.tmp / "repo"
        self.git("init", "-q", "--bare", "-b", "develop", str(self.origin), cwd=self.tmp)
        self.git("clone", "-q", str(self.origin), str(self.repo), cwd=self.tmp)
        (self.repo / ".gitignore").write_text(".env.ports\n.verify-app/\n")
        self.git("add", ".")
        self.git("commit", "-qm", "base")
        self.git("push", "-q", "origin", "HEAD:develop")
        self.git("switch", "-qc", "ticket/7-x")
        (self.repo / "a").write_text("a")
        self.git("add", ".")
        self.git("commit", "-qm", "work")
        self.git("push", "-q", "origin", "ticket/7-x")
        self.head = self.git("rev-parse", "HEAD")
        self.git("switch", "-q", "develop")
        self.implementer = self.tmp / ".t3/worktrees/repo/one"
        self.qa = self.tmp / "repo-7-qa"
        self.fixed = self.tmp / "repo-reviewer"
        self.git("worktree", "add", "-q", str(self.implementer), "ticket/7-x")
        self.git("worktree", "add", "-q", "--detach", str(self.qa), self.head)
        self.git("worktree", "add", "-q", "--detach", str(self.fixed), self.head)
        self.git("branch", "t3/qa-7-round", "develop")
        self.git("branch", "t3/qa-77-other", "develop")
        self.pr("MERGED")

    def git(self, *args, cwd=None):
        return subprocess.check_output(["git", *args], cwd=cwd or self.repo, env=self.env,
                                       text=True, stderr=subprocess.PIPE).strip()

    def pr(self, state):
        (self.tmp / "pr.json").write_text(json.dumps({
            "state": state, "headRefName": "ticket/7-x", "headRefOid": self.head,
            "baseRefName": "develop", "isCrossRepository": False,
            "commits": [{"oid": self.head}], "closingIssuesReferences": [{"number": 7}]}))

    def cleanup(self):
        return subprocess.run([sys.executable, "-B", str(SCRIPT), "1"], cwd=self.repo,
                              env=self.env, capture_output=True, text=True)

    def branches(self):
        return self.git("for-each-ref", "--format=%(refname:short)", "refs/heads").split()

    def test_merged(self):
        evidence = self.implementer / ".verify-app/runs/1"
        evidence.mkdir(parents=True)
        (evidence / "summary").write_text("ok")
        result = self.cleanup()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(self.implementer.exists())
        self.assertFalse(self.qa.exists())
        self.assertTrue(self.fixed.exists())
        self.assertEqual(self.branches(), ["develop", "t3/qa-77-other"])
        self.assertEqual(self.git("ls-remote", "origin", "refs/heads/ticket/7-x"), "")
        self.assertIn("--remove-label in-progress", (self.tmp / "edited").read_text())
        self.assertTrue((self.tmp / ".t3/evidence/repo/1/one/1/summary").is_file())
        self.assertEqual(self.cleanup().returncode, 0)

    def test_open(self):
        self.pr("OPEN")
        self.assertEqual(self.cleanup().returncode, 1)
        self.assertTrue(self.implementer.exists())
        self.assertIn("ticket/7-x", self.branches())

    def test_local_commit_not_merged(self):
        (self.implementer / "b").write_text("b")
        self.git("add", ".", cwd=self.implementer)
        self.git("commit", "-qm", "later", cwd=self.implementer)
        self.assertEqual(self.cleanup().returncode, 1)
        self.assertTrue(self.implementer.exists())
        self.assertTrue(self.qa.exists())

    def test_dirty_worktree_is_kept(self):
        (self.implementer / "pending").write_text("x")
        self.assertEqual(self.cleanup().returncode, 1)
        self.assertTrue(self.implementer.exists())
        self.assertIn("ticket/7-x", self.branches())
        self.assertFalse(self.qa.exists())

    def test_slot_without_docker_is_reported(self):
        (self.implementer / ".env.ports").write_text("XET_SLOT=t3-abc\nXET_PORT_OFFSET=800\n")
        result = self.cleanup()
        self.assertEqual(result.returncode, 1)
        self.assertIn("xet-dev-db-t3-abc", result.stderr)
        self.assertFalse(self.implementer.exists())


if __name__ == "__main__":
    unittest.main()
