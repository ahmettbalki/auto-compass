# Spec 0002 — Codex ile bağımsız inceleme ve QA (mini)

- Status: In progress
- Mode: lite
- Plan: `specs/plans/0002-plan.md`
- Self-critique: done
- Sensitive area: none
- Lane: change
- Source: CR-CODEX-REVIEW-20261221 (0001 sırasında kullanıcının onayladığı kalıcı otomasyon talebi)
- Design: none
- Supersedes: —

## Intent

Geliştirici, Codex'te yeni özellik veya değişiklik yürütürken bağımsız inceleme ve QA için sohbetler arasında rapor taşımak zorunda kalmasın. Uygun bir alt ajan varsa Codex bağımsız çalışmayı başlatsın ve bulguları aynı görüşmeye getirsin. Üretici kendi çalışmasını doğrulayamasın.

## Changed behavior

- [ ] CB-1 — Lite modunda `$new-feature` ve `$change`, REVIEW aşamasına ilk kez veya düzeltme sonrası geldiklerinde uygun bir bağımsız alt ajanı otomatik başlatır. Kullanıcıdan yeni oturum veya rapor kopyalama istenmez.
- [ ] CB-2 — Ana oturum bulguları değiştirmeden sunar. Gerekli değerlendirme ve düzeltmeler tamamlanınca VERIFY için ayrı bir bağımsız QA ajanını otomatik başlatır ve kriter–kanıt tablosunu kullanıcıya getirir. Yalnız mevcut tek geçiş koşulları sağlanırsa temiz incelemeyi yapan ajan QA'yı da yapabilir.
- [ ] CB-3 — Alt ajanlar üreticinin konuşmasını devralmadan dosyalardaki spec, plan, fark ve kanıtlardan çalışır. Depoda değişiklik yapamaz. QA geçici kopyalarda test ve ekran görüntüsü üretebilir. Kapı kayıtlarını ana oturum yürütür.
- [ ] CB-4 — Bağımsız çalışma sağlanamıyorsa veya rapor eksikse süreç ilgili aşamada durur. Kullanıcıya neden ve ayrı oturumda çalıştıracağı komut gösterilir. Eksik rapor başarılı kabul edilmez.
- [ ] CB-5 — Depodaki Codex şablonu ile bu çalışma alanında kurulu beceriler aynı yönlendirmeyi verir. Dört komutun yeni kurulumdan sonraki davranışı mevcut kurulumla tutarlıdır.

## Preserved behavior

- [ ] PB-1 — Spec ve SHIP daima insana aittir. Plan, bulgu değerlendirmesi, kritik bulgular, hassas alanlar ve düzeltme sınırları için mevcut insan ve otomatik karar kuralları korunur.
- [ ] PB-2 — Strict modundaki rol ayrımı ve doğrudan çağrılan segmentlerin tek aşama sonunda durma kuralı korunur. Bağımsız oturumda doğrudan `$review` ve `$verify` çalıştırılabilir.
- [ ] PB-3 — Tek geçişte bulgu varsa QA'ya geçilmez. Hassas alanlarda ve kasıtlı bozma gerektiren kriterlerde ayrı QA zorunludur. Mevcut yeniden inceleme, test, kanıt ve görsel onay kuralları korunur.

## Out of scope

Araç Karnesi uygulaması, 0001'in SHIP kararı, diğer araçların adaptörleri, ANEW çekirdek kapıları, otomatik yayımlama ve birleştirme değişmez.

## Definition of Done

- [ ] `scripts/check` başarılı.
- [ ] Bağımsız inceleme tamamlandı. Gerçek bulgular düzeltildi, reddedilenler gerekçelendirildi ve ertelenenler `specs/backlog.md` içinde.
- [ ] CB ve PB kriterlerinin her biri kanıtla eşleştirildi.
- [ ] Mini-spec SHIP onayıyla `specs/done/` altına taşındı.
