# Areas

What to read before changing each area of the repo. `implement` loads the targets whose paths the ticket or the diff touches, before writing code, and the PR body declares them on an `Areas read:` line. The `areas.sh` script of the `implement` skill reads the named code block below; keep its name.

One rule per line: a regular expression matched against each file path from the repo root, then ` -> `, then the target. A target is a skill (`skill:<name>`) or a file path from the repo root. Several rules can point to the same target, and one file can match several rules.

```areas
^<migrations>/ -> <docs/migrations.md>
^<ui components>/ -> <skill:design-system>
```

<!-- Only areas with a rule an agent would miss without reading first: a convention, a gotcha, a skill. Everything else is found by exploring. -->
