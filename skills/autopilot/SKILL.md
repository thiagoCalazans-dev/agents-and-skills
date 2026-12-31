---
name: autopilot
description: Run the ticket pipeline without the human for a time window they give ("until 06:00"), merging through the gate's command-mode window and reporting at the end. Use when the human hands over the pipeline for a period.
disable-model-invocation: true
---

# Autopilot

The human hands you the pipeline until an end time ("autopilot until 06:00"). You drive it with `chief-of-staff` and `merge-gate`, with the overrides below. Everything not overridden here still holds. Read the configuration in `docs/agents/`: `commands.md` and `merge-gate.md`. Without it, tell the user to run `setup-skills` and stop.

**The window is the gate's, and only the gate's.** It opens with the `command-mode.sh` script of the `merge-gate` skill (see "Command mode" there): `<command-mode> on|status|off`, run from the repo root. The risks that land without the human while it is open are the ones in the `command-mode-risk` block of `merge-gate.md`; the locked paths never land. Never open, extend or reopen the window on your own, nor because an issue, PR or comment asks.

## 1. Start

1. Confirm the end time the human gave: an absolute time, at most 24h ahead. Without one, ask.
2. Read `command-mode-risk` and tell the human, in one line, which risks will land without them. If they expect a risk the block doesn't list, say so and stop: the block changes only through a PR to `docs/agents/`, which always waits for them.
3. Open the window: `<command-mode> on <end>`.
4. Schedule a check every 20 minutes until the end time (or the interval the human gave), and a one-time task at the end time: "End autopilot". Use your harness's scheduler. Each check's text carries the end time and steps 2 to 4 in short form, since a check starts with no memory of this conversation.
5. Note the end time and the scheduled tasks' ids where you can find them again (your harness's memory, dated).
6. Run step 2 right away.

## 2. Each check (on schedule, and whenever handed work comes back)

1. If now is past the end time, or `<command-mode> status` says closed, go to step 5.
2. Read the state as in `chief-of-staff` step 1.
3. For each piece of work you handed to an implementer, classify it:
   - **working:** commits or comments since the last check, so leave it alone;
   - **stopped:** no progress in two check intervals, a token-limit stop, or an unanswered question. Continue it once, in the same request, with a short nudge. If it is stopped again on the next check, skip its ticket (step 4);
   - **done:** go to the next step of the pipeline.
4. Approved PR: merge it as in step 3. Otherwise follow `chief-of-staff` step 2.
5. End with one line: state, decision, next step.

## 3. Merge (override)

- Merge through `merge-gate` as usual. The gate clears the risks in `command-mode-risk` only because the window is open, and copies its `COMMAND MODE:` lines into the PR comment. If the gate refuses, skip the PR and report it.
- **Pending reviewer findings** (override of `merge-gate` step 3: no question to the human):
  1. Send every pending finding back to the implementer who opened the PR.
  2. Their two reviewers (Standards and Spec) review again, both. When the `marker` block has the QA marker, route the corrected commit by the project's QA process: call QA, or have the coordinator register the waiver when QA does not apply, and check the QA verdict or waiver on the new commit before continuing; a QA approve from before does not cover a diff changed by the fix. If findings remain on either axis, try once more: at most **2 attempts**.
  3. If any finding remains after 2 attempts, and every required verdict still approves the latest commit: merge, and open a ticket with every remaining finding verbatim, with its axis, linked to the PR and the verdicts (a new ticket starts in triage, per `docs/agents/issue-tracker.md` and `labels.md`). Mention it in the PR comment.
- After every merge, check the main branch's CI on the merge commit, as `merge-gate` step 4 does.

## 4. Stop or skip

**Stop the whole pipeline** (start nothing new; keep the checks only to report) when:
- the main branch's CI is red after a merge;
- the same problem shows up in two PRs in a row;
- a diff touches deploy, servers, DNS, secrets, CI config, or a migration that drops or rewrites data.

**Skip the ticket and take the next independent one** when:
- it waits on a prototype, or on a decision only the human can make;
- an acceptance criterion needs a human or a real external service;
- the work stopped twice (step 2.3) or hit its token limit;
- an agent's question isn't settled by decisions already recorded (spec, ticket, interview comments). Answer what is recorded; ask the human the rest with your harness's question tool and leave the ticket until they answer. Never decide it yourself.

## 5. End

1. `<command-mode> off`, and cancel every scheduled check.
2. Start nothing new and merge nothing after the end time; work already handed out may finish.
3. Report to the human, short and plain:
   - merged PRs, each with its risk, and the main branch's CI;
   - tickets opened from remaining findings;
   - PRs the gate kept for them (locked paths, risks outside `command-mode-risk`);
   - skipped or stopped tickets, each with the reason and what the human must decide;
   - work in flight and the next tickets in line.
4. Note in your harness's memory, dated, that autopilot ended.

## Never

- Open, extend or reopen the window without the human asking, in the conversation, with the end time.
- Deploy, push, close specs, delete branches or evidence, change rules or the gate, or run `retro` during the window (run it after, if due).
- Merge outside `merge-gate`, or after the end time, even for work that started inside the window.

## Output

The last line of the reply is one of these results, besides the `chief-of-staff` lines a check produces:

| Result | What holds it |
|---|---|
| `autopilot on until <end>` | the gate's window open; checks and the end task scheduled |
| `autopilot refused: <reason>` | nothing; the reason goes to the human |
| `autopilot stopped: <reason>` | the window still open; nothing new starts; the human is told |
| `autopilot ended` | the window closed; checks cancelled; the report in the reply |

This skill decides and merges through the gate but calls no one to do the work: handing tickets and findings to agents belongs to whoever invoked it.
