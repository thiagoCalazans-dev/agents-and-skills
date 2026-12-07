---
name: grill-with-docs
description: A relentless interview to sharpen a plan or design, which also creates docs (ADR's and glossary) as we go.
disable-model-invocation: true
---

Call the Skill tool twice, for "grilling" and "domain-modeling".

## Record each round

When the interview comes from an issue (a `needs-triage` issue, a spec being revised), comment on that issue after each round the decisions it settled, one line each, so the interview survives a session reset or a new conversation. Start the comment with `Interview decisions (round <n>):`.

When resuming an interview, read those comments first and don't ask a settled decision again. If what's recorded doesn't settle a point, ask it: never assume what was decided, and never fill the gap with your recommendation.
