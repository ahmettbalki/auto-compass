---
name: change
description: "ANEW Change request: triage (bug / trivial / change), then the lane the behavior demands. Segments still stop. Run explicitly: $change."
---
Read AGENTS.md, workflows/change-request.md, and workflows/segments.md. Handle the change request
described after the skill name (include the work item key).

Run the triage rubric in order and present the verdict with your rationale; wait for
confirmation. BUG → point to workflows/bug-fix.md and stop. TRIVIAL → follow the policy in
docs/git.md ("Trivial changes"): one narrow commit, check green. CHANGE → check for an open spec
with the same "Source:" key (never a twin), then by Mode: strict → ANALYZE segment only with
specs/TEMPLATE-mini.md, spec approval, handoff, STOP; lite → chain $analyze (mini) → $plan →
$build → $review → triage → $verify → ship. Apply the entry checks and the Approvals rule
in workflows/segments.md at each gate, one decision per human gate. Never skip plan approval.
For every required REVIEW, re-review and VERIFY in this Lite chain, automatically delegate
to independent read-only subagents. Read and follow [Independent review](../new-feature/references/independent-review.md)
before dispatch, including on resume. Preserve UI before/after screenshots for changed and
preserved behavior.
