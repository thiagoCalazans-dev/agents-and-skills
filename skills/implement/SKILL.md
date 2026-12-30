---
name: implement
description: Implement an issue-tracker ticket through to an open PR, or fix a PR the review sent back. Use when asked to implement a ticket by number, or to address a PR whose verdict requests changes or whose findings the merge gate sent back.
---

# Implement

You start with a fresh context. Everything you need is in the repo and the tracker.

First, read the configuration in `docs/agents/`: `issue-tracker.md`, `labels.md`, `commands.md` and `merge-gate.md`. "Main branch" in this skill means the one in the `main-branch` block of `commands.md`. If `docs/agents/` doesn't exist, tell the user to run `setup-skills` and stop.

Two modes:

- **New**: you got a ticket number. Follow steps 1 to 6.
- **Fix**: you got the number of a PR whose verdict is `request-changes`, whose preliminary draft review has blocking findings, or of an approved PR whose pending findings the merge gate sent back (a `Findings sent back:` comment). Go to "Fix mode".

## 1. Prepare

Work in the folder you were started in, every ticket and every fix: switch branches here. Never create another worktree, clone or folder for a ticket; a new folder would miss the folder's local setup (its ports, its environment) and pile up.

1. Check the working tree is clean (`git status --short`). With uncommitted changes, end in `blocked`.
2. Update from the remote: `git fetch origin`. Work from `origin/<main branch>`, never by switching to the main branch itself: in a `git worktree` it may be checked out in another folder.
3. Read the ticket and check:
   - it is open and has the `ready-for-agent` role;
   - it doesn't have the `in-progress` role;
   - every blocker is closed;
   - the parent spec, if any, exists.

   If any check fails, end in `blocked` with the reason.
4. Create branch `ticket/<NN>-<short-name>` with `git switch -c <branch> origin/<main branch>` (lowercase, no accents, from the title). If it already exists, end in `blocked`.
5. Apply the `in-progress` role to the ticket. Don't edit the ticket's title or body.

Done when the branch exists and the ticket is `in-progress`.

## 2. Load context

Read only what the ticket needs, but reading less never waives a rule: when in doubt, read more.

1. **Always:** `AGENTS.md`, the whole ticket (its `Read` section and acceptance criteria), the parent spec, and `CODING_STANDARDS.md` if it exists.
2. **Pointers:** the files and sections in the ticket's `Read` section. They are the starting point, not the limit.
3. **Domain:** follow `docs/agents/domain.md`: the `docs/features/` rules of the features touched, glossary terms, ADRs and the area's data model.
4. **UI:** `docs/agents/design.md` and the approved screenshots in the ticket's `Design` section. They are the expected result.
5. **Code:** use a similar feature as a model and follow its patterns. Read signatures before bodies. Before changing a function or a query, find its callers.

Done when you can say, for every acceptance criterion, where in the code it will be met.

## 3. Implement

- Ticket with the `bug` role: use the `diagnosing-bugs` skill. Any other: use the `tdd` skill, at the test seams the spec set.
- **Strict scope:** only what the ticket asks for. Improvements you notice go in the PR's "Out of scope" section, not in the code.
- **Docs of a ticket without a spec:** when the ticket has no parent spec and it creates, changes or removes a feature rule (its brief's "Docs to update", or what you find while implementing), update the rule files in the same PR, in the format the `to-docs` skill describes: a new rule takes the next free number, a changed or removed rule keeps its old text in "History", and the "History" line cites the ticket. A ticket with a parent spec leaves the docs to the spec's `to-docs` step: don't touch them.
- **Uncovered case:** if the spec and docs don't cover a situation you need, or contradict each other, end in `blocked` with the question. Search the docs for the term first (`grep`), since you haven't read them all.
- **New library or schema change:** only as the repo's docs prescribe. If they say nothing, end in `blocked`.
- **Commits:** small, coherent, in the repo's convention.
- **Existing tests:** a failing existing test means the code is wrong. Never change an existing test's assertions or expected values, delete it, skip it or narrow it to make it pass. The only exception is a behaviour the ticket or its spec explicitly changes: then update the test and list it in the PR's "Changed tests" section with the spec line that changes it. If you think an existing test is wrong and the spec doesn't say so, end in `blocked` with the question; don't decide it.

## 4. Validate

1. Run the lint, tests and other checks `commands.md` lists for before the PR (all of them, if it doesn't say which). Everything must pass, without disabling rules or skipping tests. When filtering output, start the command with `set -o pipefail`. The full suite `commands.md` leaves to CI runs there; a red CI comes back to you in CI fix mode.
2. Walk every acceptance criterion and record its evidence: the test, the command and its output.

Done when the checks pass and every criterion has its test evidence, or is listed as "not verifiable" with the reason. The app evidence comes in step 5.

## 5. Draft and evidence

**Evidence is needed** when the ticket has UI or the risk is `risk:medium` or `risk:high`, and the evidence level in `commands.md` isn't `none`. Otherwise skip this step: step 6 opens the PR ready for review.

1. **Draft:** push the branch (`git push -u origin <branch>`) and open the PR as a draft (`--draft`) against the main branch, with the ticket's title and a body starting with `Closes #<ticket>` and saying the app evidence is on its way. Print the line `draft PR opened #<PR>` and carry on in the same run: the review can read the code while the app is verified. That line is a signal, not this skill's result.
2. **Evidence:** use the `verify-app` skill. On `failed`, fix, run step 4 again, push and verify again; a flow you can't get to pass goes into the PR as "not verified". On `nothing to verify`, the PR body says so, with the reason. On `environment did not start` or `blocked`, comment the reason on the draft and end in `blocked #<PR>: <reason>`, leaving the draft open: without evidence for the head, every final review would send it back.

Done when every criterion has evidence, or is listed as "not verifiable" with the reason, and the draft holds every commit verified.

## 6. Open the PR

1. Push the branch: `git push -u origin <branch>`.
2. Open the PR against the main branch with the ticket's title, or, with a draft from step 5, edit its body. Write the body with the `pr` skill. The **first line** is `Closes #<ticket>`, and it closes no other issue. Also include:
   - each acceptance criterion with its evidence;
   - what was read and what was left out;
   - decisions made and docs changed (for a ticket without a spec, each rule created, changed or removed, or "no rule changed");
   - a "Changed tests" section: each existing test changed, with the spec line that changes its behaviour, or "none";
   - what couldn't be verified;
   - an "Out of scope" section with suggestions.
3. If `verify-app` ran, publish the evidence to the PR through its phase 6. Its comment names the verified commit: it must be the PR's head.
4. With a draft, mark it ready: `gh pr ready <PR>`. The final verdict only counts on a ready PR whose evidence covers its head.
5. If `commands.md` has a "Manual testing" section and the ticket's risk is **not** in `auto-merge-risk` (`merge-gate.md`), leave the environment ready as it describes. When the merge depends on a human, they test; when it doesn't, skip this step.

End in `PR opened #<PR>`.

## Fix mode

1. Read the PR's latest verdict, the comment carrying the marker from `merge-gate.md`, and check one of these holds; otherwise, end in `blocked`:
   - the verdict is `request-changes` and covers the latest commit;
   - before any verdict, the latest `Preliminary review` on the draft lists blocking findings. Fix only those, even if the head has moved. Suggestions wait for the final verdict;
   - the verdict is `approve` and a `Findings sent back:` comment is newer than the PR's latest commit. The approve may sit on an earlier commit the merge gate carried (only merges of the base branch after it). The findings to fix are the ones that comment lists.
2. Check out the PR branch and update it. If the main branch has moved on, bring it in with `git merge origin/<main branch>`.
3. Fix those findings, and only those. If you disagree with a finding, reply on the PR with the reason instead of changing the code. The rule on existing tests (step 3) still holds.
4. Validate as in step 4 and push the commits. When step 5 applies, verify the app again and publish the evidence for the new head, as in step 6.
5. Comment on the PR what changed, finding by finding.

End in `PR updated #<PR>`.

## CI fix mode

When asked to fix the CI of a PR (a required check red on its latest commit):

1. Read which jobs failed and why: `gh pr checks <PR>` and `gh run view <run> --log-failed`. Keep only the failures, not the whole log.
2. Check out the PR branch and update it, as in fix mode step 2.
3. Decide where the failure comes from:
   - **this PR's change:** fix the code. The rule on existing tests (step 3) still holds: a test that broke is fixed in the code, never in the test, unless the spec changes that behaviour;
   - **not this PR** (the same job is red on the main branch, an external service, a flaky test that passes on a rerun): don't change code. End in `blocked` with the evidence (the job, the failing lines, the main branch run).
4. Validate as in step 4, including the failed tests, and push the commits. When step 5 applies, repeat verification and publish evidence for the new head as in step 6. If the environment is blocked, report the blocker and withhold final review.
5. Comment on the PR, starting with `CI fix:`, the failing job, the cause and what changed.

End in `PR updated #<PR>`.

## Output

The last line of the reply is **exactly one** of these results:

| Result | What the tracker holds |
|---|---|
| `PR opened #<PR>` | PR ready for review with `Closes #<ticket>` and, when step 5 applies, evidence for its head; ticket `in-progress` |
| `PR updated #<PR>` | new commits and one comment per finding |
| `blocked #<ticket or PR>: <reason>` | the question commented on the ticket or PR; the ticket leaves `in-progress` and `ready-for-agent` and moves to `needs-info`, so it isn't picked up again before the answer |

This skill doesn't review its own work, doesn't merge and doesn't call anyone: the next step belongs to whoever invoked it.
