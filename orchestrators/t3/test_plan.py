import unittest
from plan import choose, PROJECT, TEAM, capacity
from prepare import allocate, OFFSETS, PORTS


class Routing(unittest.TestCase):
    def test_roles(self):
        for role, order in TEAM["roles"].items():
            self.assertIn(role, PROJECT["isolation"])
            self.assertEqual(len(set(order)), 3)
            for alias in order:
                self.assertIn(alias, TEAM["models"])

    def test_implementation(self):
        self.assertEqual(choose("implementer")["model"], "opencode-go/deepseek-v4.1-flash")
        self.assertEqual(choose("implementer", unavailable=["flash"])["model"], "opencode-go/deepseek-v4-pro")
        self.assertEqual(choose("implementer", exhausted=["opencode"])["model"], "gpt-6.2-sol")

    def test_review(self):
        for role in ("reviewer",):
            with self.assertRaises(ValueError):
                choose(role)
            for author in ("opencode", "codex", "claudeAgent"):
                self.assertNotEqual(choose(role, author)["providerInstanceId"], author)
        with self.assertRaises(ValueError):
            choose("reviewer", "opencode", exhausted=["codex", "claudeAgent"])

    def test_no_extra_provider(self):
        with self.assertRaises(ValueError):
            choose("implementer", exhausted=["opencode", "codex"])

    def test_worktrees(self):
        self.assertEqual(PROJECT["isolation"]["implementer"], "worktree")
        self.assertEqual(PROJECT["isolation"]["designer"], "worktree")
        self.assertEqual(PROJECT["isolation"]["reviewer"], "shared")

    def test_reservations(self):
        self.assertEqual(allocate({700}, {5173 + 800}), 900)
        self.assertEqual(allocate(set(), set()), 700)
        with self.assertRaises(ValueError):
            allocate(set(OFFSETS), set())

    def test_port_ranges(self):
        ports = [port + n for n in [*range(0, 700, 100), *OFFSETS] for port in PORTS]
        self.assertEqual(len(ports), len(set(ports)))

    def test_qa(self):
        self.assertEqual(PROJECT["isolation"]["qa"], "worktree")
        self.assertEqual(choose("qa")["model"], "gpt-6.2-sol")
        self.assertEqual(choose("qa", unavailable=["sol"])["model"], "claude-sonnet-5-6")
        self.assertEqual(choose("qa", unavailable=["sol", "sonnet"])["model"], "gpt-6.3-astra")
        with self.assertRaises(ValueError):
            choose("qa", exhausted=["codex", "claudeAgent"])

    def test_capacity(self):
        self.assertEqual(capacity(6144, 5, 10, 40, False), 3)
        self.assertEqual(capacity(6143, 5, 10, 40, False), 2)
        self.assertEqual(capacity(8192, 6, 10, 40, False), 2)
        self.assertEqual(capacity(8192, 1, 10, 39, False), 2)
        self.assertEqual(capacity(4095, 1, 10, 90, False), 0)
        self.assertEqual(capacity(8192, 1, 10, 19, False), 0)
        self.assertEqual(capacity(8192, 1, 10, 90, True), 0)
