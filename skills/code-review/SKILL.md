---
name: code-review
description: "Review a PR, or the changes since a fixed point (commit, branch, tag), along one axis the caller picks: Standards (does it follow the repo's documented standards?) or Spec (does it do what the ticket and spec asked?), or both in sequence. On a PR, it posts that axis's verdict there, with its own marker and rounds. Use to review a PR, a branch, work in progress, or \"since X\"."
---

Two-axis review:

- **Standards**: does the code follow this repo's documented standards?
- **Spec**: does the code faithfully do what the ticket and spec asked for?

The axes stay separate because one can pass while the other fails: spotless code that does the wrong thing, or code that does what was asked but breaks the conventions. Reviewing both together lets one hide the other.

**One axis per run.** Whoever invokes the skill names the axis: `standards`, `spec` or `both`. On a code PR, the two axes run in parallel, one run of this skill each, in separate contexts; both axes always run, at any risk, `risk:low` included. `both` runs the two axes one after the other, Spec first, each in a separate pass with its own brief: for a single reviewer covering both (a docs PR) and for the no-PR mode. If the axis isn't named, ask; without a PR, assume `both`. This skill dispatches no sub-agents.

**Your marker.** The `marker` block of `merge-gate.md` holds one marker per line. The review markers are the ones ending in `:<axis> -->` (`<!-- REVIEWER-VERDICT:standards -->`, `<!-- REVIEWER-VERDICT:spec -->`); yours is the one for your axis. The block may also hold markers that are not review axes, like QA's `<!-- QA-VERDICT -->`: `code-review` never posts on them, including with `both`. With `both`, you post one verdict per review marker, Standards and Spec, and never on a QA marker. A block with a single marker (an older setup, one reviewer): run `both` and post one verdict, with both reports, under that marker.

Read the configuration in `docs/agents/` if it exists: `issue-tracker.md`, `labels.md`, `domain.md` and `merge-gate.md`.

## 1. Pin the target

- **PR:** the PR is the target. Note its head commit (`headRefOid`); the fixed point is the PR's base. Check whether a verdict of your axis is already there, the comment carrying your marker. The other axis's verdicts, and any marker that is not a review axis (like QA's), don't count here: each review axis has its own history and rounds.
  - **First review:** the diff is `git diff <base>...<head>`.
  - **Re-review:** the diff is only the new part, `git diff <commit of your axis's last verdict>..<head>`. The round is the number of earlier `request-changes` verdicts of your axis plus one. An axis that approved and is called again (the other axis sent the PR back) re-reviews only the new part.
- **No PR:** the fixed point is whatever the user said (SHA, branch, tag, `main`, `HEAD~5`…). If they didn't say, ask. The diff is `git diff <fixed point>...HEAD`.

Confirm the fixed point resolves (`git rev-parse`) and the diff is non-empty. A bad target should fail here, before any review.

## 2. Gather the sources

**Spec:** look in this order and use every one that exists:

1. the ticket the PR closes (`Closes #N`) or the commits reference;
2. the ticket's parent spec;
3. the `docs/features/` rules of the features touched, following `docs/agents/domain.md`;
4. the `verify-app` evidence on the PR: read the summary (the flow table, what wasn't proved and the log errors). Open the screenshots only when the ticket has a `Design` section, to compare them with the approved ones.

With none, the Spec axis has nothing to check: its verdict is `approve` and says "no spec available".

**Standards:** every file documenting how code should be written (the Standards axis reads these; the Spec axis may skip them): `CODING_STANDARDS.md`, `CONTRIBUTING.md` and the rules in `AGENTS.md`. Plus the **smell baseline** below, which applies even when the repo documents nothing:

- **The repo overrides.** A documented repo standard always wins; where it endorses something the baseline would flag, suppress the smell.
- **Always a judgement call.** Each smell is a labelled heuristic ("possible Feature Envy"), never a hard violation. Skip anything tooling already enforces.

Baseline (Fowler, _Refactoring_, ch. 3). Each reads what it is → how to fix:

- **Mysterious Name**: a name that doesn't reveal what the thing does or holds. → rename it; if no honest name comes, the design's murky.
- **Duplicated Code**: the same logic shape appears in more than one hunk of the change. → extract the shared shape.
- **Feature Envy**: a method reaching into another object's data more than its own. → move the method onto the data.
- **Data Clumps**: the same fields or params keep travelling together. → bundle them into one type.
- **Primitive Obsession**: a primitive or string standing in for a domain concept. → give the concept its own type.
- **Repeated Switches**: the same `switch`/`if`-cascade on the same type recurs. → polymorphism, or one shared map.
- **Shotgun Surgery**: one logical change scatters edits across many files. → gather what changes together into one module.
- **Divergent Change**: one file is edited for several unrelated reasons. → split, one reason per module.
- **Speculative Generality**: abstraction, params or hooks for needs the spec doesn't have. → delete until a real need shows.
- **Message Chains**: long `a.b().c().d()` navigation. → hide the walk behind one method on the first object.
- **Middle Man**: a class or function that mostly delegates. → call the real target directly.
- **Refused Bequest**: a subclass ignoring most of what it inherits. → replace inheritance with composition.

**Docs of a ticket without a spec (Spec axis):** when the PR's ticket has no parent spec and the change creates, changes or removes a behaviour the feature rules describe, the PR must update those rules in the same diff, matching what the code now does. A rule change missing from the docs, or a doc rule the code doesn't follow, is a Spec finding. A ticket with a parent spec leaves the docs to the spec's `to-docs` step: don't ask for them.

**Changed tests (a finding, never a smell):** every existing test whose assertions, expected values or skip/only status changed in the diff, or that was deleted, must be justified by a behaviour the ticket or spec explicitly changes, and listed in the PR's "Changed tests" section. A changed test without both is a Spec finding that sends the PR back.

## 3. Review your axis

Run the brief of your axis on the diff, reading the whole files the hunks touch when the hunk alone doesn't settle it. The ticket's risk changes nothing here: every axis runs in full at every risk.

**Standards brief** (with the standards files found and the baseline above): "Report, per file/hunk, (a) every violation of a documented standard, citing the file and the rule; (b) every baseline smell, naming it and quoting the hunk. Separate hard violations from judgement calls: documented standards can be hard, smells are always judgement calls, and a repo standard overrides the baseline. Skip anything tooling enforces. Under 400 words."

**Spec brief** (with the commit list and the spec sources): "Report (a) requirements asked for that are missing or partial; (b) behaviour in the diff that wasn't asked for (scope creep); (c) requirements that look implemented but wrongly; (d) acceptance criteria whose evidence on the PR doesn't show what they ask. Quote the spec line for each finding. Under 400 words."

The "Docs of a ticket without a spec" and "Changed tests" rules above belong to the Spec axis.

On a re-review, read your axis's findings already posted: don't repeat them, and say whether each was resolved.

With `both`, run Spec first, then Standards, as two separate passes: finish one report before starting the other, and don't let a finding of one shape the other.

## 4. Decide the verdict

Present your axis's report under its heading (`## Standards` or `## Spec`). With `both`, each axis gets its own verdict: **don't merge or rerank findings across axes**. End each report with one line: the total findings and the worst one.

- **`request-changes`**, Standards axis: any hard violation of a documented standard.
- **`request-changes`**, Spec axis: any finding of type (a), (c) or (d), or scope creep (b) that changes behaviour.
- **`approve`** otherwise. Smells and suggestions go in the verdict but never send the PR back on their own.
- A mechanical finding that recurs across PRs is noted as a "lint-rule candidate", for `retro`.

## 5. Post the verdict

**On a PR**, comment on it, one comment per axis reviewed:

```
<your axis's marker from merge-gate.md>
Verdict: approve | request-changes
Commit: <reviewed head sha>
Round: <n>/2

## Standards | ## Spec
...
```

Never post or edit the other axis's verdict, or any marker that is not a review axis (like the QA verdict), except with `both`, where you post both review axes.

**Without a PR**, just reply with the two reports (`## Standards` and `## Spec`) and a verdict for each.

## Output

The last line of the reply is **exactly one** of these results:

| Result | What the PR holds |
|---|---|
| `approved PR #<PR>` | your axis's verdict `approve` on the latest commit (with `both`: both axes approve) |
| `changes requested PR #<PR> (<n>/2)` | your axis's verdict `request-changes` (with `both`: at least one axis; `<n>` is the higher round) |
| `rounds exhausted PR #<PR>` | a third round of your axis would still send it back: `request-changes` with "Round: 3/2", asking for a human |
| `reviewed` | no PR: the reports in the reply |

On a PR, start the reply with the axis reviewed (`Standards`, `Spec` or `both`), so whoever gets it back knows which reviewer answered.

This skill doesn't fix the code, doesn't merge and doesn't call anyone: the next step belongs to whoever invoked it.
