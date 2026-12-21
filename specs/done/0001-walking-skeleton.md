# Spec 0001 — Walking Skeleton: temel bağlantı denetimi

- Status: Shipped
- Mode: lite
- Plan: `specs/plans/0001-plan.md`
- Self-critique: done

## Intent

Geliştirme ekibi, araç ve hesap özelliklerine başlamadan önce mobil uygulamanın veri kaynağına kadar çalıştığını görmek istiyor. Deneyen kişi, boş bir kurulumda bile bağlantının hazır olup olmadığını anlayabilmeli. Sorun giderilince uygulamayı kapatmadan yeniden deneyebilmeli. Bu deneme gerçek kullanıcı veya araç bilgisi gerektirmemeli.

## Requirements

- Geliştirme sürümü açıldığında bağlantı denetimi kendiliğinden başlar. Başarı için o denemede veri kaynağından yeni ve geçerli bir okuma yapılmış olmalıdır.
- Yanıt alınamazsa, okuma başarısız olursa veya sonuç doğrulanamazsa kullanıcıya anlaşılır bir hata ve yeniden deneme olanağı sunulur.
- Denetim kayıt oluşturmaz ve mevcut iş verilerini kullanmaz.

## User experience

- Flow: Geliştirme sürümünü aç → denetim sonucunu gör → hata varsa “Tekrar dene” ile yeni bir denetim başlat.
- States: “Bağlantı kontrol ediliyor…”, “Bağlantı hazır”, “Bağlantı doğrulanamadı” ve hata durumunda “Tekrar dene”. Boş veritabanı geçerli bir başarı durumudur. Form, oturum ve cihaz izni gerekmez.
- Design reference: Yukarıdaki akış tasarım referansıdır. Ayrı bir görsel yoktur.
- Accessibility: Durum metinle ve ekran okuyucuyla anlaşılır. Düğme adı okunur, klavye odağı görünür ve renk tek başına anlam taşımaz. Normal metin kontrastı en az 4,5:1 olmalıdır.

## Constraints & out of scope

- Flutter → HTTPS → ASP.NET Core → PostgreSQL 18 zinciri gerçek bağlantıyla doğrulanır. Sabit başarı yanıtı yeterli değildir. Sürümler ve sınırlar docs/conventions.md ve docs/architecture.md ile uyumludur.
- Denetim yalnız geliştirme ve test ortamındadır. Üretime açık tanılama, gerçek hesaplar, yetki değişikliği, kişisel veri, garaj, finansal hesaplama, eşitleme, OCR, ses ve bildirimler kapsam dışıdır. Hassas alan yoktur.
- Her denemenin azami bekleme süresi 10 saniyedir.
- İlk iskelet mevcut derleme, analiz ve test adımlarını scripts/check ve GitHub Actions içinde etkinleştirir. PLAN aşamasında iki profilin ortam gereksinimleri ve Docker erişimi değerlendirilir. BUILD aşamasında iki profilin kalıntı denetimi yapılır. Henüz mevcut olmayan ürün akışları için test başarısı iddia edilmez.

## Acceptance criteria

- [x] AC-1 — Geliştirme sürümü açıldığında kullanıcı girişine gerek kalmadan denetim başlar ve yanıt beklenirken “Bağlantı kontrol ediliyor…” görünür.
- [x] AC-2 — İş kaydı bulunmayan erişilebilir bir PostgreSQL 18 örneğinden API aracılığıyla başarılı okuma yapıldığında Flutter ekranında “Bağlantı hazır” görünür.
- [x] AC-3 — API çalışırken veritabanı erişimi kesilirse yeni deneme önceki başarıyı kullanmaz ve “Bağlantı doğrulanamadı” gösterir.
- [x] AC-4 — API erişilemezse veya boş ya da geçersiz yanıt dönerse teknik ayrıntı göstermeden hata durumu ve “Tekrar dene” görünür.
- [x] AC-5 — Yanıtsız deneme 10 saniye dolduğunda hata durumuna geçer. Süresi geçen denemenin geç yanıtı güncel durumu değiştiremez.
- [x] AC-6 — Bağlantı geri geldiğinde “Tekrar dene” tek yeni denetim başlatır. Beklerken yinelenen dokunuşlar ek denetim başlatmaz. Başarıda hata ve düğme kalkar.
- [x] AC-7 — Denetim hesap veya araç kaydı gerektirmez, iş verisi okuma veya yazma yapmaz ve sonuçta sır, sunucu adresi, sorgu veya hata izi göstermez.
- [x] AC-8 — Telefon ve tablet boyutlarında üç durum taşmadan okunur, durum değişiklikleri ekran okuyucuya iletilir ve görünür odakla “Tekrar dene” klavyeden çalıştırılabilir. Normal metin kontrastı en az 4,5:1 olur.
- [x] AC-9 — Temiz kurulumda belgelenen önkoşullarla hızlı profil derleme, statik analiz ve hızlı testleri, tam profil ayrıca gerçek PostgreSQL entegrasyonunu çalıştırır. GitHub Actions tam doğrulamayı çağırır ve başarısız adım doğrulamayı durdurur.

## Definition of Done

- [x] Her kabul kriteri bir test veya tekrarlanabilir gözlemle kanıtlandı.
- [x] `scripts/check` tam profilde başarılı.
- [x] Bağımsız inceleme tamamlandı. Gerçek bulgular giderildi, reddedilenler gerekçelendirildi ve ertelenenler `specs/backlog.md` içinde.
- [x] Davranış veya mimari değiştiyse belgeler ve ilgili ADR kayıtları güncellendi.
- [x] Spec `specs/done/` altına taşındı ve değişmez hale geldi.

## Scorecard (fill at ship — honest numbers make the process improvable)
| Metric | Value |
|---|---|
| Spec revisions | 0 |
| Fix rounds | 1 |
| Review findings: real / noise / deferred | 1 / 0 / 0 |
| Regressions introduced | 0 gözlendi |
| Bugs escaped to production | Henüz üretime çıkmadı |
