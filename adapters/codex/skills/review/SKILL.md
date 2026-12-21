---
name: review
description: "ANEW Segment REVIEW: independent, read-only review against the spec. Always stops with the report. Run explicitly: $review."
---
Read AGENTS.md, docs/roles/reviewer.md, and workflows/segments.md. Run the **REVIEW** segment for spec <NNNN> (the text after $review) / the current branch diff.

Follow the segment contract exactly: entry check from files, the referenced prompt as written,
stop at the gate, write the handoff line, then STOP. Never start the next segment.

Work only in a fresh independent session or a fresh read-only subagent without the
builder's chat. If you saw the builder's conversation, stop and request `$review NNNN`
in a fresh session. Read the repository evidence and prompts/review.md. Never edit the
workspace or record a gate. Return the complete review verbatim to the caller.
A directly invoked $review always ends here. Only the Lite chainer can separately
request a combined assignment under workflows/segments.md, “The chainer”.
