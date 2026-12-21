# Git

## Branching

Ana dal main. Kurulum chore/bootstrap dalında yapılır ve normal PR sürecinden geçer. Özellik ve CHANGE için feature/<spec-no>-<short-name>, davranış değiştirmeyen mini-spec için refactor/<spec-no>-<short-name> kullan. Spec olmadan bu dalları açma. Hata dalı fix/<report-id>-<short-name>, olay dalı incident/<date>-<short-name>.

## Commits

İngilizce Conventional Commits kullan. Örnekler: feat(garage): add vehicle profile [plan 0001/3] ve fix(garage): validate ownership [plan 0001/fix-2]. Geçerli plan onayı adım ve düzeltme commit'lerini, SHIP onayı gönderim commit'ini kapsar. Ajanlar da aynı kurala tabidir. Mesajlar PR'da görünür kalır.

Commit ve push kararında doğrudan ./scripts/check çıkış kodunu kullan, boru hattındaki son komutun sonucunu kullanma. Yalnız belirtilen dosyaları ekle ve git commit -- <paths> ile kaydet. git add -A, git add . ve commit -a yasaktır.

## Spec and ADR numbers

./scripts/number spec veya ./scripts/number adr ile ortak uzak depoda spec/NNNN veya adr/NNNN etiketini ayır. En büyük sayıya bir ekleme. Etiketi silme, taşıma veya --tags ile gönderme. CI bu etiketleri dışlar. Çevrimdışı --offline yerel numara verir, rezervasyon yapmaz. Güncel hedef dalına karşı doctor ile çakışmayı denetle. Gerektiğinde ANEW_TARGET_REF veya ./scripts/ci --base main kullan.

## CI

GitHub Actions yapılandırması .github/workflows/check.yml içindedir. ./scripts/ci tam geçmiş ve hedef dal ile doctor --strict, selftest ve tam check çalıştırır. CI yoksa birleştirmeden önce dalda ./scripts/ci --base main başarılı olmalıdır. Doğrulama kanıtı docs/testing.md kural 6'ya uyar.

## Forbidden

main üzerine doğrudan commit, force push ve paylaşılan geçmişi yeniden yazmak yasaktır. Geri alma için git revert kullan (R-11).

## Trivial changes

Policy: (1) PR + one reviewer, no spec. Yalnız workflows/change-request.md kapsamındaki TRIVIAL değişikliklerde trivial/<short-name> dalı, tek dar commit, başarılı scripts/check ve bir inceleyici gerekir. Kabul kriteri veya ortak kod değişmez. İkinci dosya veya yeni test gerekirse yeniden sınıflandır.

## Pull requests

.github/pull_request_template.md veya docs/ship-checklist.md listesini tamamla. Tam CI başarısı ve insanın SHIP onayı sonrasında squash merge uygula.
