# Agents

One card per agent: the text that goes into the agent's instructions on [Tucano](https://tucano.sh). **Skills do the work and end in a named result. The card says what to do with each result.** Skills never mention agents, so the same skills work with any team layout.

## The team

You talk only to the **Chief**, in your DM with it. It files your notes (start the message with "anota:"), triages, interviews you, writes the spec and runs the pipeline; it hands work to the other agents with `pedir`, and each piece of work comes back to it.

- **Planning:** each message of yours opens a thread in the DM (set "Onde os agentes respondem" to "em threads"). An interview and its spec stay in that thread.
- **Pipeline:** a routine calls the Chief every 15 to 20 minutes (about one CI run), outside threads. It picks the next tickets, one per free implementer, and merges through the gate. Each implementer sends its PR to its own two reviewers at once, one for Standards and one for Spec, and a PR lands only with both approving.

The tracker is the source of truth. Requests carry only pointers (`#83`, `PR #91`, a commit), which keeps them short and lets an agent resume after a session reset.

```mermaid
flowchart LR
  you(["you"]) <--> chief["Chief"]
  chief -->|"spec"| writer["Writer"]
  writer -->|"needs design"| designer["Designer"]
  designer -->|"approved"| writer
  writer -->|"ready-for-agent"| chief
  chief -->|"implement"| implementer["Implementer (one or more)"]
  implementer -->|"PR"| standards["its Standards Reviewer"]
  implementer -->|"PR"| spec["its Spec Reviewer"]
  standards -->|"verdict"| implementer
  spec -->|"verdict"| implementer
  implementer -->|"both approved"| chief
  chief -->|"merge-gate"| merged(["merged"])
  chief -->|"last ticket of a spec"| writer
  writer -->|"docs PR"| docsreviewer["its docs Reviewer"]
  docsreviewer -->|"verdict"| writer
  writer -->|"docs PR approved"| chief
```

## Cards

| Agent | Skills | Card |
|---|---|---|
| Writer | `to-tickets`, `to-docs`, `domain-modeling` | [writer.md](writer.md) |
| Designer | `prototype` | [designer.md](designer.md) |
| Teacher (outside the pipeline) | `teach`, `research` | [teacher.md](teacher.md) |
| Chief | `chief-of-staff`, `merge-gate`, `autopilot`, `retro`, `journal`, `triage`, `grill-with-docs`, `research`, `to-spec` | [chief.md](chief.md) |
| Implementer | `implement`, `tdd`, `diagnosing-bugs`, `pr`, `verify-app` | [implementer.md](implementer.md) |
| Reviewer: Standards and Spec (two per implementer), and one for the Writer's docs | `code-review` | [reviewer.md](reviewer.md) |

## Models

Each agent has a main model and a fallback from the other provider, which Tucano switches to when the main one fails or hits its limit. The two code reviewers run on the opposite provider from the Implementer, so the review brings a different view; the Spec Reviewer gets the strongest model, the Standards Reviewer a mid-tier one. The Writer has its own docs reviewer, a single one covering both axes, on another provider than the Writer's; it can run on a cheaper model than the code reviewers.

| Agent | Main | Fallback |
|---|---|---|
| Writer | Claude · Sonnet 5.5 · high | Codex · gpt-5.6-terra · high |
| Designer | Claude · Opus 5.5 · medium | Codex · gpt-5.6-sol · medium |
| Teacher | Claude · Sonnet 5.5 · high | Codex · gpt-5.6-terra · high |
| Chief | Claude · Opus 5.5 · medium | Codex · gpt-5.6-sol · medium |
| Implementer | Claude · Opus 5.5 · medium | Codex · gpt-5.6-sol · medium |
| Standards Reviewer | Codex · gpt-5.6-terra · medium | Claude · Sonnet 5.5 · medium |
| Spec Reviewer | Codex · gpt-5.6-sol · high | Claude · Opus 5.5 · high |

Start every effort at the level above and raise it only with evidence from `retro`. Set each agent's monthly limit and per-reply cap after the first week of use.

## Folders

Every agent that runs on "This computer" works **in its own folder** of the repo, one `git worktree` per agent, so no agent ever switches another's branch:

```bash
git worktree add --detach ../<repo>-implementer origin/<main branch>
```

On "This computer", Tucano starts every agent in its own data folder, not in the repo, and the agent's "Folders" setting only applies to the isolated Linux computer. So tell each agent its folder at the top of its instructions in Tucano. This line stays in Tucano, not in the cards, because the path belongs to the project:

```
Your project folder is /home/<you>/code/<repo>-<handle>. Start every command there (cd into it first). Never work in another agent's folder.
```

Set the actions on each agent's Tools tab, under "Adjust action by action". Tucano matches only the command line the agent runs, never what a script runs inside it. That is why `merge-gate` keeps the merge out of its script: the Chief runs `merge-gate.sh <PR> && gh pr merge ...` in one line, so the Chief's "Merge" rule applies.

Watch for ports: the implementers and the Designer all start the app. If the project uses fixed ports, they can't run the app at the same time: keep "Parallel tasks" in `docs/agents/commands.md` at one, or give each folder its own ports before raising it.

## Card format

```markdown
# <Agent>

<Role in one sentence.>

## Tucano setup

- **Harness · model · effort:** ...
- **Fallback:** ...
- **Computer:** none | isolated Linux | This computer
- **Connectors:** GitHub (none | read | read_write), ...
- **Actions:** which run automatically, which are off
- **Channels:** #...
- **Skills enabled:** ...
- **Monthly limit · per-reply cap:** ...

## Instructions

You are the <Agent>. Use the skills <list>.

| Skill result | Next action |
|---|---|
| `<result>` | mention `@<agent>` in <where> with <pointer> |
| `<result>` | stop and call the human with <what> |

Messages carry only pointers (issue number, PR, commit). Outside the table, mention no one.
```
