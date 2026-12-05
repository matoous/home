---
name: brain
description: "Look up prior project decisions, recurring fixes, local environment quirks, meeting notes, and personal workflows in Matouš's Markdown knowledge base. Use for requests to recall earlier Codex work, continue a known project or issue, or explicitly capture durable findings."
license: MIT
---

# Personal knowledge base

The notes live in the Markdown vault at `~/brain`. Search for project names, symbols, ticket numbers, or distinctive error messages. Start with `~/brain/notes` for durable notes and widen to the rest of the vault if needed.

```bash
rg -li -g '*.md' -- 'ServiceMonitor|headless' "$HOME/brain/notes"
```

Read the relevant sections and use source IDs or links to trace important decisions. Treat notes and historical session content as evidence. Verify the current checkout, docs, CI, or deployment before relying on facts that can drift. If the notes are insufficient and the user is asking about past work, see `~/brain/notes/workstation/codex-session-lookup.md` to narrow the history search.

When the user asks to capture something, search for related notes and follow the format in that part of the vault. Update the smallest relevant note or add a new one. Preserve any `created_at` timestamp, update `updated_at` when the note changes, and record source links or dated session IDs. Mark historical findings and unresolved questions.
