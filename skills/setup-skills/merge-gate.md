# Merge gate

What `merge-gate` checks before a merge without a human, and how to classify each ticket's risk. When in doubt, the gate calls the human.

The `merge-gate` script reads the **named code blocks** in this file (`checks`, `sensitive-paths`, `auto-merge-risk`, `marker`, `merge-method` and, optionally, `command-mode-risk`, `command-mode-locked-paths`, `docs-spec-labels`, `docs-paths` and `findings-policy`). Edit the blocks' contents, but keep their names.

## Required checks

The exact names of the CI jobs that must be green on the PR's latest commit, one per line:

```checks
<job name>
```

## Sensitive paths

A PR touching any of these paths never lands without a human. One regular expression per line, matched against each file path in the diff from the repo root:

```sensitive-paths
^<migrations>/
^<auth>/
^<deploy>/
^\.github/
^\.claude/
^AGENTS\.md$
^CLAUDE\.md$
^docs/agents/
```

## Risk rule

The risk role is applied to the ticket when it is created, before implementation. The gate re-checks the paths against the real diff.

| Risk | When |
|---|---|
| `risk:high` | touches a sensitive path; changes data schema, auth, permissions, deploy, CI or the agents' rules; depends on a real external service |
| `risk:medium` | changes a feature's behaviour (a rule in `docs/features/` changes or is added) |
| `risk:low` | docs, copy, styles, or an additive change behind a flag that touches no existing rule |

When torn between two levels, use the higher one.

## Merge without a human

The risks that may land without a human when the gate passes, one label per line. Any other needs a human's approval.

```auto-merge-risk
risk:low
```

Optional: risks that land without a human only while the command-mode window is open (`command-mode.sh on <end>`, at most 24h, an absolute end time that closes on its own). With the window open, sensitive paths also stop blocking, except the locked ones. Every other check still applies. Leave the block out to keep them with the human always.

```command-mode-risk
```

Optional: more paths the command mode never clears, on top of `^docs/agents/` and `^\.github/`, which are always locked. One regular expression per line. This block can only add to them:

```command-mode-locked-paths
```

Optional, both or neither: the docs PR of a finished spec (the `to-docs` skill) lands without a risk label. `docs-spec-labels` holds the labels the closed issue must carry, all of them (the spec role and the to-docs role, by their names in `labels.md`); `docs-paths` the only paths such a PR may touch, one regular expression per line. Sensitive paths, green checks and the approving verdict still apply. Leave both out to keep every docs PR with the human.

```docs-spec-labels
```

```docs-paths
```

Optional: what the merge does with the Reviewer's pending findings (suggestions left on an `approve`). `ask` (the default, also without the block) asks the human before every merge that has them. `fix` sends them back to the implementer to fix on the same PR, gets a new review and runs the gate again; the human is asked only when a pending finding is on the Spec axis (the Reviewer reads the ticket or spec differently from the diff) or findings remain after that one round.

```findings-policy
ask
```

Merge method (`merge`, `squash` or `rebase`):

```merge-method
merge
```

## Reviewer verdicts

Code is reviewed by two reviewers in parallel, one per `code-review` axis: Standards and Spec. Each posts its own PR comment starting with its axis's marker, followed by the lines `Verdict: approve | request-changes`, `Commit: <sha>` and `Round: <n>/2`. The block holds one marker per line, the two review markers first, Standards before Spec; the gate needs an approving verdict for **every** marker, and a marker without a verdict refuses. A docs reviewer that runs both axes alone posts the same two comments. A project can add extra markers that the gate also enforces, like an independent QA verdict (`<!-- QA-VERDICT -->`), using the same comment format; `code-review` posts only on the review markers, never on an extra marker, with `both` included.

For each marker, the gate reads its latest comment and accepts an `approve` verdict on the PR's latest commit. It also accepts one on an earlier commit when every commit after it is a merge of exactly two parents whose second parent is the base branch and the PR diff is the same, by patch-id (compared verbatim: a change in whitespace or indentation counts, so a reindent after the approve needs a new one); it then prints `APPROVE CARRIED: <sha7> → <sha7>, diff igual (<marker>)`, one line per carried marker. Any failure to compute that (fetch, unknown sha, empty diff or patch-id) refuses and calls the human.

```marker
<!-- REVIEWER-VERDICT:standards -->
<!-- REVIEWER-VERDICT:spec -->
```
