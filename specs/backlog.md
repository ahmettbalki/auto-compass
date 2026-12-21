# Backlog — deferred findings

Findings triaged as **defer**: real, but fixed later by decision (`workflows/feature-development.md`,
step 7) — a human's, or `auto` by the Approvals rule (a Low/Info finding still reported after
fix-2 lands here with `Deferred by: auto`). Nothing lands here without that decision; noise is rejected in the triage record, not parked here.

- A criterion moved out at the ship gate (R-08, `→ moved to B-<n>`) lands here too, by the
  human's ship decision; the entry names the spec and criterion.
- One entry per finding, newest last. Delete the entry in the commit of the work that closes it.
- An entry that grows into new behavior becomes a spec (`specs/active/`), not a fix.

<!-- Format (labels stay English):
- **B-<n>** — <finding, one line> — Source: spec <NNNN>, review round <n> (<file:line>) — Severity: <…>
  — Recommendation: <the reviewer's action> — Deferred by: <name, or auto>, <YYYY-MM-DD>, <why>
  A decision deferred at bootstrap (its REPORT) uses Source: bootstrap <YYYY-MM-DD>.
-->

- **B-1** — Fiş OCR sağlayıcısı prototipte seçilecek. — Source: bootstrap 2026-12-21
  — Recommendation: Örnek Türkçe fişlerde cihaz ve izinli bulut seçeneklerini doğruluk, gizlilik ve maliyetle karşılaştır. — Deferred by: ürün sahibi, 2026-12-21, prototip sonuçları beklenecek.
- **B-2** — Türkçe konuşma ve bildirim sağlayıcıları prototipte seçilecek. — Source: bootstrap 2026-12-21
  — Recommendation: Ses silme güvencesini, Türkçe doğruluğunu, cihaz tercihlerini ve maliyeti ölç. — Deferred by: ürün sahibi, 2026-12-21, alan belgesi v1.4 bölüm 6.
