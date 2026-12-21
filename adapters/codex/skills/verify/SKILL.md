---
name: verify
description: "ANEW Segment VERIFY: acceptance criteria against concrete evidence (QA). Always stops with the table. Run explicitly: $verify."
---
Read AGENTS.md, docs/roles/qa.md, and workflows/segments.md. Run the **VERIFY** segment for spec <NNNN> (the text after $verify).

Follow the segment contract exactly: entry check from files, the referenced prompt as written,
stop at the gate, write the handoff line, then STOP. Never start the next segment.

Work in a fresh independent session or isolated QA subagent without the builder's chat.
Only a qualifying Lite one-pass assignment may reuse the clean reviewer's context.
If independence fails, stop and request `$verify NNNN` in a fresh session. Follow
prompts/verify.md from file evidence. Keep the repository read-only. Use disposable
external copies for deliberate breaks and external temporary storage for UI evidence.
Return the criterion ↔ evidence table, findings and gallery references. Never fix product
code, record a gate, ship, merge or move the spec.
