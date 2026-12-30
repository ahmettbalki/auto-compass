# Spec 0007 — Seçili aracın birleşik işlem geçmişi

- Status: Shipped
- Mode: lite
- Plan: `specs/plans/0007-plan.md`
- Self-critique: done

## Intent

Araç sahibi, seçtiği aracın yakıt ve diğer giderlerini tek listede inceler. Dönemi ve kategoriyi değiştirerek hangi ödemelerin toplama girdiğini görür. Alıştan bugüne baktığında kullanım gideriyle aracı satın almak için ödediği tutarı ayırt eder. Bu ekrandan kayıt değiştiremez veya silemez.

## Requirements

- BR-1 ve BR-8 gereği yalnızca oturum açmış kullanıcı kendi seçili aracının geçmişini, tutarlarını ve ayrıntılarını görebilir. Başka cihazdaki araç seçimi bu ekranı değiştirmez.
- İlk açılışta Türkiye'de içinde bulunulan ay ve Tümü seçilidir. Ödemeler ödeme tarihine göre en yeniden eskiye sıralanır. Her satırda tarih, kategori ve ödenen TL tutarı okunur. Aynı tutardaki ayrı ödemeler ayrı satırlardır.
- Ödeme tarihi aynı olan işlemler, dolum veya gider ayrımı yapılmadan en son kaydedilen üstte olacak şekilde sıralanır.
- Dönem seçenekleri ay, özel tarih aralığı ve alıştan bugünedir. Kategori seçenekleri Tümü, Yakıt, Bakım, Onarım, Lastik, Sigorta, Vergi, Muayene, Otopark ve Geçiştir. Dönem ve kategori birlikte uygulanır. Birini değiştirmek diğer seçimi korur.
- Ay seçiminde alış ayından Türkiye'de içinde bulunulan aya kadar tüm aylar seçilebilir. Özel aralığın başlangıcı alış gününden önce, bitişi Türkiye'de bugünden sonra olamaz. Başlangıç ve bitiş günleri dahildir. İki tarih aynıysa yalnızca o günün işlemleri gösterilir.
- BR-6 gereği kullanım gideri, iki filtreyi de karşılayan tüm kayıtlı ödemelerin kuruşu kuruşuna toplamıdır. Dolumda ödenen tutar esas alınır. Taslaklar, başarısız kayıtlar ve alış bedeli kullanım giderine girmez. Başarılı bir kaydın tekrar denenmesi toplamı artırmaz.
- Yalnızca Alıştan bugüne görünümünde alış bedeli ayrı gösterilir ve genel toplama bir kez eklenir. Alış bedeli işlem satırı oluşturmaz.
- Alıştan bugüne görünümünde tek kategori seçildiğinde yalnızca o kategorinin kullanım giderine alış bedeli bir kez eklenir. Sonucun başlığında seçilen kategori ve alış bedeli açıkça belirtilir. Örneğin Bakım seçildiğinde başlık “Bakım ve alış bedeli” olur.
- Ayrıntıda ilgili dolumun veya giderin kayıtlı bilgileri gösterilir. Listeye dönüşte araç ve filtreler korunur. Yenileme, diğer cihazda kaydedilen eşleşen ödemeleri listeye ve toplama birlikte yansıtır.
- İlk yükleme hatası boş geçmiş gibi gösterilmez. Yenileme başarısızsa aynı araç ve filtrelerin son başarılı sonucu hata uyarısıyla korunur. Yeni seçim altında önceki seçimin satırları veya tutarları gösterilmez. Oturum sonu ve erişim kaybında bilgiler gizlenir.

## User experience

- Flow: Garaj → seçili araç → İşlem geçmişi → dönem ve kategori seç → toplamı ve satırları incele → ayrıntıyı aç → listeye dön.
- States: Yükleniyor, ilk yükleme hatası, kayıtsız araç, filtrede sonuç yok, liste ve toplam, geçersiz tarih, ayrıntı, yenileme hatası, erişim reddi ve oturum sonu.
- Design reference: Araç Karnesi Alan Tanım Dokümanı v1.4, sayfa 4, “05 İşlem geçmişi” ve sayfa 6, “08 Tablette garaj görünümü”. Bu sürümde geçmiş salt okunurdur.
- Accessibility: Telefon ve tablette klavyeyle filtrelere, işleme, ayrıntıya ve geri dönüşe ulaşılır. Ekran okuyucu araç, seçili filtreler, tutarlar ve hataları Türkçe ve görsel sırayla okur. Normal metin kontrastı en az 4,5:1 olur.

## Constraints & out of scope

- Sensitive area: Yetkilendirme, kişisel veriler, finansal hesaplamalar ve cihazlar arası eşitleme.
- Yeni işlem girişi, düzenleme, silme, garaj genel toplamı, tüketim ve tahmin raporları kapsam dışıdır. Mevcut dolum ve diğer gider ekranları kullanılmaya devam eder.

## Acceptance criteria

- [x] AC-1 — Türkiye'de 30.12.2026 tarihinde Clio geçmişi açıldığında yükleme görünür. Aralık 2026 ve Tümü seçilidir. 16 Aralık'taki 1.250,50 TL dolum, 10 Aralık'taki 2.400,00 TL bakımdan önce görünür. Kasım ödemesi, Egea gideri ve açık taslak görünmez. Kullanım gideri 3.650,50 TL'dir. Alış bedeli görünmez.
- [x] AC-2 — Bir dolum ve sekiz farklı gider kategorisinden birer ödeme bulunan ayda her kategori tek başına kendi satırını ve tutarını gösterir. Tümü seçilince dokuz satır geri gelir. Ay değişince seçili kategori korunur.
- [x] AC-3 — 15.11.2026'da alınan araç için Türkiye'de bugün 30.12.2026 ise yalnızca Kasım ve Aralık 2026 seçilebilir. 15.11.2026–30.12.2026 aralığı iki uçtaki ödemeleri de içerir. İki tarihe de 15.11.2026 girilince yalnızca alış gününün işlemleri görünür. 14.11.2026 başlangıcı, 31.12.2026 bitişi, eksik, geçersiz veya ters tarihler alan hatası verir. Düzeltmeden yeni sonuç gösterilmez. Düzeltince hata kalkar ve seçilen dönem uygulanır.
- [x] AC-4 — 850.000,00 TL'ye alınmış aracın yalnızca 1.250,50 TL yakıt ve 2.400,00 TL bakım ödemesi varsa Alıştan bugüne ve Tümü seçiminde kullanım gideri 3.650,50 TL, alış bedeli 850.000,00 TL ve genel toplam 853.650,50 TL'dir. Bakım seçilince yalnızca bakım satırı görünür. Kullanım gideri 2.400,00 TL, ayrı gösterilen alış bedeli 850.000,00 TL ve “Bakım ve alış bedeli” toplamı 852.400,00 TL olur. Yenileme tutarları değiştirmez. Aynı günleri özel aralıkla seçince yalnızca 2.400,00 TL kullanım gideri görünür.
- [x] AC-5 — Ödeme tarihleri aynı olan 0,01 TL otopark ve 0,01 TL geçiş ödemeleri bu sırayla kaydedildiğinde geçiş üstte, otopark altta görünür. Toplam 0,02 TL olur. İlk kaydın yeniden denenmesi üçüncü satır oluşturmaz. Yenilemede sıra ve toplam korunur.
- [x] AC-6 — Kaydı olmayan araçta geçmişin boş olduğu, ödemesi olup filtreye uymayan araçta eşleşme bulunmadığı açıklanır. Her iki durumda kullanım gideri 0,00 TL'dir. Filtre kaldırıldığında mevcut ödemeler ve toplam geri gelir.
- [x] AC-7 — Dolum ayrıntısında litre, yakıt türü ve varsa istasyon bilgileri, gider ayrıntısında kategori ve varsa işletme ile açıklama okunur. İkisinde de tarih, tutar ve girilmiş kilometre görünür. Geri dönünce araç, dönem, kategori ve toplam korunur.
- [x] AC-8 — İlk yükleme hatasında yeniden deneme sunulur ve sıfır toplam gösterilmez. Başarılı yükleme sonrasında aynı filtrelerle yenileme başarısız olursa eski satırlar ve toplam uyarıyla korunur. Başka cihazdan eklenen 75,00 TL eşleşen gider başarılı yenilemede bir kez görünür ve toplam 75,00 TL artar. Filtre değişince geç gelen eski sonuç yeni seçimi değiştirmez.
- [x] AC-9 — Oturumsuz veya yabancı hesapla liste, toplam ve ayrıntı alınamaz. Telefonda Clio açıkken tablette Egea seçilmesi telefonun geçmişini değiştirmez. Çıkışta, hesap değişiminde veya erişim reddinde önceki veriler ve geciken yanıtlar görünmez.
- [x] AC-10 — Telefon ve tablette yalnızca klavyeyle dönem ve kategori değiştirilir, ayrıntı açılır ve listeye dönülür. Türkçe araç, filtre, tutar ve hata bilgileri görsel sırayla okunur. Dar ekranda tutarlar kesilmez. Normal metin kontrastı en az 4,5:1 olur.

## Definition of Done

- [x] Her kabul kriteri bağımsız kanıta ve kasıtlı hatayı yakalayan teste bağlandı.
- [x] `scripts/check` tam profilde başarılı.
- [x] Bağımsız inceleme ve insan değerlendirmesi tamamlandı. Gerçek bulgular giderildi, reddedilenler gerekçelendirildi ve ertelenenler kaydedildi.
- [x] İlgili belgeler ve karar kayıtları güncellendi.
- [x] Spec `specs/done/` altına taşındı.

## VERIFY

Bağımsız QA, 30.12.2026, 45042c1. `./scripts/check` tam profilde 8 adımı 1120 saniyede tamamladı. 47 birim, 98 Flutter ve 40 entegrasyon testi geçti. Aşağıdaki kasıtlı hatalar depo dışındaki kopyalarda testleri kırdı. Telefon (360×800) ve tablet (900×1100) için 00–15 numaralı görüntüler başsız Android emülatöründe alındı. Görsel değerlendirme ve SHIP onayı, ahmettbalki, 30.12.2026.

| Acceptance criterion | Evidence | Status |
|---|---|---|
| AC-1 | PaymentsStayScopedOrderedAndUnique ve history_flow_test.dart ilk ayı, sıralamayı ve 3.650,50 TL toplamı doğruladı. Araç filtresi kaldırılınca başka aracın ödemesi bulundu. Görüntüler 00–03. | PASS |
| AC-2 | PaymentsStayScopedOrderedAndUnique dokuz kategoriyi, history_flow_test.dart ay değişirken Vergi seçimini sınadı. Kategori filtresi kaldırılınca tek satır yerine dokuz satır döndü. Görüntüler 05–08. | PASS |
| AC-3 | RangeIncludesBothEndsAndSingleDayAcrossIstanbulMonthChange ve history_flow_test.dart tek günü, ay geçişini ve tarih düzeltmeyi sınadı. Başlangıç ve bitiş ayrı ayrı dışlanınca birer kayıt eksildi. Görüntüler 05, 11–12. | PASS |
| AC-4 | TotalsKeepEveryCentAndOnlyIncludePurchaseForLifetime ve history_flow_test.dart kategori toplamlarını ve özel aralığı doğruladı. Alış iki kez eklenince 85365050 yerine 170365050 kuruş döndü. Görüntüler 07–08, 12. | PASS |
| AC-5 | PaymentsStayScopedOrderedAndUnique tekrarda iki kaydı ve iki kuruşu doğruladı. Ters sıra yakalandı. TotalsKeepEveryCentAndOnlyIncludePurchaseForLifetime bir kuruş fazlayı yakaladı. | PASS |
| AC-6 | PaymentsStayScopedOrderedAndUnique ve history_flow_test.dart kayıtsız araçla eşleşmeyen filtreyi ayırdı. Diğer aylardaki ödemeler yok sayılınca HasPayments denetimi başarısız oldu. Görüntüler 06, 13. | PASS |
| AC-7 | HistoryAcrossSessions ve history_flow_test.dart iki ayrıntıyı ve dönüşte filtreleri doğruladı. Dolum ayrıntısı kaldırılınca 25,000 L bulunamadı. Görüntüler 04, 08–09. | PASS |
| AC-8 | HistoryAcrossSessions 75,00 TL artışı, history_flow_test.dart hata ve yeniden denemeyi sınadı. Geç yanıt uygulanınca history_controller_test.dart bakım yerine yakıt buldu. Görüntüler 01–03, 10. | PASS |
| AC-9 | HistoryAcrossSessions, garage_controller_test.dart ve history_controller_test.dart sahipliği, cihaz seçimini ve oturum sonunu sınadı. Yabancı hesaba 404 yerine 200 dönmesi ve geç ret sonrasında verinin kalması yakalandı. Görüntüler 14–15. | PASS |
| AC-10 | history_accessibility_test.dart klavye akışını, semantik sırayı, tutar genişliğini ve kontrastı sınadı. Araç adı kaldırılınca iki boyutta da okuma sırası testi kırıldı. Görüntüler 02–05, 08–11. | PASS |

## Scorecard (fill at ship)

| Metric | Value |
|---|---|
| Spec revisions | 0 |
| Fix rounds | 1 |
| Review findings: real / noise / deferred | 4 / 0 / 0 |
| Regressions introduced | 0 doğrulanmış |
| Bugs escaped to production | Henüz üretime çıkmadı |
