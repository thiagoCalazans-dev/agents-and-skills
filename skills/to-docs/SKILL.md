---
name: to-docs
description: Maintain docs/features/<feature>.md with each feature's current rules in plain language. Updates them from a finished spec, or migrates rules written in another format. Opens a docs PR. Use when a spec is done (to-docs role) or to migrate an existing rules document.
---

# To docs

Maintain `docs/features/<feature>.md`: **the rules each feature follows today, in plain language**, so anyone can understand the system and plan changes without reading code. You write **what the system does**, not how the code does it.

Read the configuration in `docs/agents/`: `issue-tracker.md`, `labels.md`, `domain.md` and the `main-branch` block of `commands.md`. Without it, tell the user to run `setup-skills` and stop.

Two modes:

- **Spec done:** you got a spec with the `to-docs` role. Follow steps 1 to 4.
- **Fix:** your docs PR came back with a Reviewer verdict asking for changes. Go to "Fix mode".
- **Migrate:** you got a rules document in another format (e.g. a `spec.md`). Go to "Migrate mode".

## Format of a feature file

```markdown
# <Feature>

<2–3 sentence summary: what it's for and who uses it.>

## Rules

1. <Rule in plain language.>
2. ...

## Out of scope / known limits

- ...

## Related

- Glossary: <terms>. ADRs: <numbers>. Data model: <tables>.

## History

- 2026-11-08: rules 7 and 8 added; rule 3 said "<old text>"; changed by spec #12, PR #34.
```

- **One rule, one or two sentences**, in the glossary's terms. No file paths or function names, except under "Related".
- **Stable numbers:** a new rule gets the next free number, and numbers are never reused. A removed rule leaves "Rules" and goes to "History" as "removed".
- **The source lives in "History", one line per change:** the date, the rules added, changed or removed (a changed rule keeps its old text there), and the spec and PRs behind them. "Rules" stays clean to read; nothing is deleted without a record.
- **One file per feature,** with short names (`auth.md`, `support.md`). A rule spanning several features lives in the one that owns it, and the others point there.

## 1. Gather what landed

1. Read the spec: the body (especially "Implementation Decisions" and "Docs to Update") and the comments.
2. List the spec's tickets and the PRs that closed them. Read the diffs **only to confirm** what actually landed.
3. Read the `docs/features/*.md` files cited and `GLOSSARY.md`.

## 2. Write

1. Run `git fetch origin` and create branch `docs/spec-<number>` from `origin/<main branch>`.
2. For each feature in "Docs to Update", create or update the file: new rules, changed rules (with the old text in "History") and removed rules.
3. If the spec brought new terms or a technical decision worth an ADR, use the `domain-modeling` skill for the glossary and ADRs.
4. **Divergence:** if a merged diff does something other than what the spec says, document what **landed** and record the difference in the PR. Don't pick on your own which one is right.

## 3. Check

- Every spec decision that changes behaviour shows up in some rule.
- Every rule added, changed or removed appears in a "History" line citing `spec #<n>` and at least one PR.
- Reread each file as someone who doesn't know the code: can you tell what the system does?

## 4. Open the PR

1. Push the branch and open the PR against the main branch: title "docs: rules from spec #<n>", body starting with `Closes #<spec>` on its own line, then the rules created, changed and removed per file, plus a "Divergences" section if any. The merge of this PR closes the spec: it is the spec's last step.
2. **With divergences, open the PR as a draft.** A divergence is the human's decision, and a draft never lands on its own. Say in the PR what they need to decide; mark it ready only after they decide and the docs follow the decision.
3. Comment the PR link on the spec.

**Don't merge and don't close the spec by hand:** the merge belongs to whoever merges (the human, or the repo's merge gate when it accepts docs PRs), and it closes the spec.

## Fix mode

1. Read the latest verdict on the PR and its findings. Fix those, and only those, on the same branch; if you disagree with a finding, reply on the PR with the reason instead.
2. Check again as in step 3, push, and comment on the PR what changed, one line per finding.

End in `docs updated PR #<PR>`.

## Migrate mode

1. Read the whole old document and `docs/agents/domain.md`.
2. Group the rules by feature, following the old document's headings and the code's modules.
3. Check each rule against the code: does it still hold? A rule the code doesn't follow goes to the PR's "Divergences" section, not into the rules.
4. Write the files in the format above. "History" starts with one line: today's date and "rules migrated from `<document>` (<sections>)".
5. In `docs/agents/domain.md`, replace the note pointing to the old document as the current source with `docs/features/`.
6. Open the PR on branch `docs/migrate-<document>`, with the table "old document section → feature file" and the divergences, closing nothing. Don't delete the old document: say in the PR that deleting it is the human's call.

## Output

The last line of the reply is **exactly one** of these results:

| Result | What the tracker holds |
|---|---|
| `docs ready PR #<PR>` | a docs PR closing the spec; its link commented on the spec |
| `docs ready PR #<PR>; divergences` | the same, as a draft, with a "Divergences" section asking for the human's decision |
| `docs updated PR #<PR>` | the verdict's findings fixed on the PR, with a comment |
| `migration ready PR #<PR>` | a PR with the initial `docs/features/*.md` |
| `nothing to document #<spec>: <reason>` | a comment on the spec; e.g. the spec changed no rule |

This skill doesn't merge, doesn't close the spec by hand and doesn't call anyone: the next step belongs to whoever invoked it.
