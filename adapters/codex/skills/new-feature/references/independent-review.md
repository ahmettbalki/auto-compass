# Independent review for Codex Lite chains

Apply this only inside an explicitly requested Lite `$new-feature` or CHANGE chain.
Resolve links relative to the referring skill. Read AGENTS.md, workflows/segments.md
and workflows/feature-development.md from the project root. They own the gates.
On resume, use the spec number, plan records, current diff and scripts/status to
identify the next required stage. Never repeat a recorded round for unchanged work.

## Dispatch

1. At every required REVIEW, including a re-review after fixes, automatically spawn
   a fresh read-only Reviewer subagent. At VERIFY, automatically spawn a separate,
   fresh read-only QA subagent unless a valid combined report already covers it.
   The user need not launch another chat or relay a report on this path.
2. Start without conversation history (`fork_turns: "none"` where supported).
   Pass only the role, repository location, spec number, base and head, review scope
   and instruction paths. Never pass the builder's messages, reasoning or conclusions.
   Instruct the agent to read the spec, plan, diff, tests, docs and evidence from files,
   enforce the segment's entry checks and keep the repository read-only. QA may use
   temporary copies and screenshot storage outside the repository per prompts/verify.md.
   Agents must never modify the working tree, fix code, record gates or ship.
3. For REVIEW use docs/roles/reviewer.md and prompts/review.md. For a re-review scope
   the diff to the fixes since the preceding triage. For VERIFY use docs/roles/qa.md
   and prompts/verify.md. Require coverage of both changed and preserved behavior
   for CHANGE, including before/after UI evidence where applicable.
4. Wait for the result. Check the target revision, stage and report completeness.
   Present all findings verbatim, including severity, evidence, recommendations
   and verdicts. A clean review must explicitly say so. Return the full QA table,
   uncovered criteria, findings and any gallery links. A documented evidence gap
   is a finding. A missing report or omitted required section is a dispatch failure.

## Decisions and fixes

The parent alone records decisions. Follow the Approvals rule, including full-run
evidence before triage. Record each round, even a clean one, with
`./scripts/gate triage NNNN --review` or `--verify`. Use `--auto` only when
allowed, preserving the independent recommendations. Keep independent plan checks.
Spec approval and SHIP always require a human. Keep all human gates for sensitive
areas, human approvals, Critical findings and round limits as defined by the workflow.

Resolve findings through triage and the prescribed fix rounds. Dispatch a new Reviewer
whenever step 8 requires re-review. Otherwise QA checks the fix diff. Start separate QA
only after the required review, triage and fixes. Never infer approval from silence.

## Optional one-pass assignment

Default to separate agents. Only when explicitly requesting the Lite combined assignment
under “The chainer” may the parent ask one fresh agent for both reports. This is not
a direct segment invocation. The agent checks eligibility from files before review.
Sensitive work or any required deliberate break (concurrency, money, authorization,
boundary values) requires plain REVIEW and separate QA. Any review finding ends the pass.
Only after an eligible clean review may the agent announce the switch to QA, wait for
full evidence and produce the table. Present both reports and retain the one-pass human
confirmation and separate round records in workflow order. Never invoke QA twice.

## Fallback

If delegation is unavailable, isolation or read-only work cannot be assured, the agent
fails, or the report is incomplete or for the wrong revision, stop at the affected stage.
Explain the specific reason, recommend a fresh independent session to preserve separation,
and give the exact command with the actual number: `$review NNNN` for review or re-review,
`$verify NNNN` for QA after its entry checks. If only QA is missing from a combined pass,
retain the valid review and satisfy triage first. Resume only with a complete independent
report for the right revision. Never self-review, mark a missing report clean or skip a gate.
