---
name: "/bootstrap"
id: "bootstrap"
category: "Workflow"
description: "Interview, then generate PRD.md (stack split into epics) and the supporting project docs"
---

Use the `project-bootstrap` skill.

**Input**: Optional free text describing the product and stack. If given, use it as the interview
answers and ask only about what is still missing. If empty, start the interview.

Run from the target repo root. Never overwrite existing files, never commit, and show the epic
breakdown for approval before writing the remaining docs.
