# Adapter: Codex

Install: `./scripts/init codex` — copies the commands, as Codex skills, to `.agents/skills/`
in the repo root.

What it adds on top of the core:

- **Pointer: none needed.** Codex reads `AGENTS.md` natively, so ANEW's context channel works
  with no wiring at all. This adapter only delivers the commands.
- **Commands as skills** (`skills/<name>/SKILL.md`): the same thirteen commands as every other
  adapter — segments `$analyze`, `$plan`, `$build`, `$review`, `$verify`; the chainer
  `$new-feature`; `$change`; and `$bootstrap`, `$upgrade`, `$fix-bug`, `$refactor`, `$adr`, `$recover`. Each is
  the same pointer as the Cursor command. *Segments always stop; /new-feature flows only as far
  as the mode allows.*
- **Explicit only** (`skills/<name>/agents/openai.yaml`): `allow_implicit_invocation: false`, so
  Codex never starts a gated stage on its own because a request sounds like one. Type the skill
  (`$plan 0003`) or pick it from `/skills`; the text after the name is the argument.
- **Project-level:** the skills live in the repository (`.agents/skills/`) and travel with it, so
  the whole team gets them on clone. Commit them like any other adapter file.

## Independent review in Codex

In Lite mode, `$new-feature` and the CHANGE lane of `$change` automatically request
independent REVIEW and QA when isolated subagents are available. The parent returns
the reports in the current conversation and keeps the existing approval gates.
[Independent review](skills/new-feature/references/independent-review.md) covers
re-review, one-pass eligibility and the fresh-session fallback. Direct `$review` and
`$verify` calls still stop after their own segment. Strict mode keeps separate role sessions.

A fresh `./scripts/init codex` installs the shared instructions with the skills.
Existing files are preserved on a normal reinstall. For an existing installation,
compare the four skill files and the shared reference with `.agents/skills/` and merge
local edits before replacing them. Using `--force` overwrites all installed Codex skills.

`scripts/doctor --strict` and the PR template protect the immutability of `specs/done/`.

**From VS Code:** with Codex picked on the ANEW extension's Start screen and `codex` on PATH,
**Start in Codex** and **Continue in Codex** open a fresh Codex session in a terminal with the
command (`$new-feature …`, `$review 0003`) — a new terminal session for each explicit launch.

Older Codex versions offered user-level custom prompts (`~/.codex/prompts/`); they are deprecated
in favor of skills and this adapter does not use them.

Codex's skill format changes between versions; if yours differs, adjust only the files in this
adapter — the core never changes.
