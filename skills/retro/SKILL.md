---
name: retro
description: "Conduct a retrospective on a coding session."
disable-model-invocation: true
---

The user has asked for a **retrospective**. You are suggesting improvements to the coding agent's **environment** to improve future runs.

## Steps

1. Call the Skill tool with `writing-for-agents` for the writing style guide.

2. Read the primary sources for the session the user specifies. This may mean searching through session logs on this machine. If the user doesn't specify a session, default to the current one.

3. Look for candidates for improvement in these categories.

- **Navigation**: how easy was it for the agent to find the right files? Are there hidden dependencies between files? Would a **navigation pointer** make it easier? _Use when_ the session took a long time to find a piece of information.
- **Automated checks**: are there automated checks that could catch errors the agent made? Linting, typing, tests, filesystem linters? Read the repo's own check command first (its `package.json`/build-tool `lint`/`check` scripts, its CI workflow), so a check that already exists but sits unwired or silently broken is the finding, not a reinvention. A repo with no **guardrail** (no pre-commit hook and no CI job running its lint/typecheck/test command) is itself a finding: an un-linted repo is a standing missed opportunity, not a neutral default. _Use when_ the agent made a mistake an automated check could have caught, or the repo has no guardrail at all.
- **Coding standards**: should the **reviewer agent** be given a new rule to enforce? Should an existing rule be removed or clarified? Classify the violation first: a **mechanical** one (a fixed syntactic pattern, a banned API, an import shape, a file-location rule) gets a deterministic check, full stop: a custom rule in the repo's own linter, a new pre-commit hook, or a new CI job, whichever the repo's language and existing guardrail make cheapest. Default to building the check over writing the rule. Reserve `CODING_STANDARDS.md` for genuine **judgement calls** (cross-file consistency, "matches the surrounding style," anything no guardrail could ever substitute for). _Use when_ the reviewer agent failed to catch a mistake.
- **Global AGENTS.md**: are there any steering instructions that should be moved to coding standards (or automated checks) instead? _Use when_ the AGENTS.md file is particularly large - in the repo OR the user's global scope.
- **Tool economy**: did the agent make expensive tool calls that could be streamlined? Is there any custom tooling (CLI's, MCP's) that is particularly token-inefficient? _Use when_ the agent made an expensive tool call.
- **No-ops**: look for instructions in steering files that don't modify the agent's behavior. _Use when_ the steering files are large and unwieldy.
- **Information access**: look for opportunities to increase the agent's access to information. Teeing dev server logs, readonly access to third-party services. _Use when_ a crucial piece of information was not available to the agent.

4. Count the **repeat errors**: list every error the agents made in the session, one line each, then read the earlier **retro issues**, every issue with the `retro` role, open and closed (its label is in `docs/agents/labels.md`; without that file, the label `retro`; older issues titled "Retro: …" without the label count too), and their "Errors seen" sections (an issue without the section counts as no errors). Count each occurrence once by source PR, commit or ticket, even when the same session is summarized again. An error that now shows up **2 or more times** across them, this session included, is a repeat error. Its candidate is always a ticket for an automated check (a lint rule, a script, a CI job, a hook) that fails on it: a written rule in `AGENTS.md`, `CODING_STANDARDS.md` or a skill already let it through, so the fix is the check. Say in the ticket which earlier issues it was counted from. Examples of the shape:

   - a ticket reached implementation without its risk label and stalled the merge gate → a check that fails any ready ticket missing a risk label;
   - a PR body listed tests or files the diff doesn't have → a check that compares the body's lists with the diff;
   - an end-to-end test failed and passed on a rerun → a CI job that reruns the failures and reports each test that passed only on retry.

   Done when every error in the list is marked repeat or first-time.

5. Present these candidates to the user, in order of severity, repeat errors first. Any issue this retro opens carries the `retro` role, is titled "Retro: <improvement>" and ends with an "Errors seen" section, the error list from step 4, so the next retro can find and count it.

6. **Record the errors.** When this retro opens no issue (no candidate, or the user took none), open a record issue and close it right away, through the tracker in `docs/agents/issue-tracker.md` (on GitHub, `gh issue create`, then `gh issue close <n> --reason completed`). Create the label first if the tracker lacks it. A session with no error records too, with "none" in the list: the count needs every retro.

   ```markdown
   Title: Retro: errors of <session or period>
   Label: <the retro role's label>

   No improvement opened. Record for the repeat-error count of later retros.

   ## Errors seen

   - <error, one line> (<PR, commit or ticket>)
   ```

   Done when the session's errors sit in a `retro` issue, open or closed.

## Reference

### Implementation vs Review

Remember that all work goes through two stages: implementation and review. The implementation agent has the most **context pressure**. They are responsible for exploration, writing code, and debugging failures.

The review agent has the least context pressure - it receives a diff, so no exploration needed. It often does not need to write code or debug.

This means that the review agent should be responsible for imposing coding standards, not the implementation agent.

### Files

You have access to several files in the repo:

- `CLAUDE.md`/`AGENTS.md`: these files are pushed to the context window of any agent working in this repo. They should be used incredibly sparingly, usually only for **navigation pointers** to other files.
- `CODING_STANDARDS.md`: this file is read during review, not implementation. Add **navigation pointers** to docs folders if the standards file gets more than 1,000 lines long.
- Docs: use docs as references files, pointed to by other files. Look for existing docs before writing new ones.
- Skills: use skills for docs (since their description goes into the agent's context window), or for user-invoked commands. Follow the advice in the `writing-for-agents` skill.
