# Spec 0006 — Yakıt dışı araç giderlerini elle kaydetme

- Status: Shipped
- Mode: lite
- Plan: `specs/plans/0006-plan.md`
- Self-critique: done

## Intent

Araç sahibi bakım, sigorta ve diğer yakıt dışı ödemelerini telefonundan veya tabletinden seçili aracına kaydeder. Onaydan önce aracı, gideri ve ödediği tutarı kontrol eder. Bağlantı kesilse bile aynı taslaktan ikinci bir ödeme oluşmaz. Kullanıcı diğer cihazında listeyi yenileyerek kaydı ve ayrıntılarını görebilir. Dönem toplamları ve raporlar bu çalışmanın dışındadır.

## Requirements

- BR-1 ve BR-8 gereği yalnız oturum açmış araç sahibi kendi aracının giderlerini ekleyebilir, listeleyebilir ve inceleyebilir. Taslak açıldığı hesaba ve araca bağlı kalır. Diğer cihazın seçimi taslağı değiştirmez.
- BR-3 ve BR-4 gereği kategori, ödeme tarihi ve ödenen TL tutarı zorunludur. Gider kategorileri bakım, onarım, lastik, sigorta, vergi, muayene, otopark ve geçiştir. Yakıt seçimi mevcut dolum akışını açar. Yakıt, diğer gider olarak kaydedilemez.
- Ödeme tarihi alış günü ile Türkiye'de bugün arasında olmalıdır. İki sınır dahildir. Tutar 0,01 TL ile 9.999.999.999.999.999,99 TL arasında, en çok iki ondalık basamaklıdır. Fazla basamaklar yuvarlanmaz.
- Kilometre, işletme adı ve açıklama isteğe bağlıdır. Boş kilometre sıfır sayılmaz. Yalnız boşluk içeren metinler girilmemiş sayılır. İşletme adı en fazla 120, açıklama en fazla 500 karakter olabilir. Sınırı aşan metin kesilmez, kullanıcıya düzeltmesi gereken alan gösterilir.
- BR-2 gereği dolum ve diğer giderler aynı aracın sayaç geçmişini birlikte belirler. Girilen kilometre negatif olmayan tam sayıdır. Alt sınır önceki günlerin son bilinen sayacı, yoksa alış kilometresidir. Üst sınır sonraki sayaç bulunan ilk günün en küçük değeridir. İki sınıra eşit değerler geçerlidir. Aynı gün giriş sırası serbesttir ve günün en yüksek sayacı esas alınır. Alış kilometresi değişmez. Son sayaç her iki listede de yenileme sonrası aynıdır.
- Kullanıcı kaydetmeden önce araç adını, kategori, tarih, tutar ve isteğe bağlı bilgileri görür. Düzenleme yeniden kontrole döner. Onaysız vazgeçme ödeme oluşturmaz.
- Aynı araç, kategori, ödeme günü ve tutar eşleşirse önceki gider gösterilir. Kilometre, işletme veya açıklama farklı olsa da uyarı çıkar. Birden fazla eşleşme varsa en son kaydedilen eşleşme gösterilir.
- Önceki gideri incelemek veya uyarıdan vazgeçmek kayıt oluşturmaz. Ayrı ödeme onayı normal onayın yerini alır ve yalnız incelenen taslak ile eşleşme için geçerlidir. Girdi veya eşleşen kayıt değiştiğinde yeniden kontrol gerekir.
- Bir taslak en fazla bir ödeme üretir. Taslak ve yarım kalmış işlem geçmişte görünmez. Kayıt sonucu belirsizse girişler korunur ve aynı işlem yeniden denenebilir. Başarıyla tamamlanmış işlemin tekrarı aynı kaydı döndürür. Kesin redden sonra kullanıcı girdiyi düzeltebilir.
- Seçili aracın diğer giderleri en yeni ödeme tarihi üstte olacak şekilde listelenir. Ayrıntıda tüm girilen bilgiler okunabilir. Dolumlar ve alış bedeli bu listeye girmez. Diğer giderler dolum listesinde görünmez.

## User experience

- Flow: Garaj → seçili aracın diğer giderleri → gider ekle → kategori ve bilgileri gir → kontrol et → onayla → listeden ayrıntıyı aç. Olası tekrarda önceki gider incelenebilir, taslak düzenlenebilir, işlemden vazgeçilebilir veya ayrı ödeme onaylanabilir.
- States: Yükleniyor, boş liste, ilk yükleme hatası, liste, yenileme hatası, taslak, alan hatası, onay, olası tekrar, kaydediliyor, belirsiz sonuç, başarı, ayrıntı, erişim reddi ve oturum sonu.
- Design reference: Araç Karnesi Alan Tanım Dokümanı v1.4, sayfa 4–6, masraf girişi, işlem geçmişi ve garaj örnekleri. Elle giriş için yukarıdaki akış geçerlidir.
- Accessibility: Telefon ve tablette Türkçe alan adları, hatalar ve eylemler görsel sırayla okunur. Klavyeyle tüm akış tamamlanır. Hatalar metinle açıklanır. Normal metin kontrastı en az 4,5:1 olur.

## Constraints & out of scope

- Sensitive area: Kimlik doğrulama ve yetkilendirme, kişisel veriler, finansal hesaplamalar, cihazlar arası eşitleme.
- Belge ve fotoğraf ekleme, sesli giriş, kaydedilmiş gideri düzenleme veya silme, birleşik işlem geçmişi, filtreler, raporlar, toplamlar ve aylık tahmin kapsam dışıdır. Yeniden deneme açık taslakla sınırlıdır.

## Acceptance criteria

- [x] AC-1 — Clio giderleri açıldığında yükleme görünür. Kayıt yoksa boş liste ve ekleme eylemi sunulur. İlk yükleme hatasında boş liste yerine açıklama ve yeniden deneme görünür. Yenileme hatasında mevcut satırlar korunur. Başarılı deneme güncel listeyi gösterir.
- [x] AC-2 — 01.12.2026'da alınan Clio için 10.12.2026 tarihli 2.400,00 TL bakım gideri, isteğe bağlı alanlar boşken araç, kategori, tarih ve tutarla onaya gelir. Vazgeçince sıfır, tek onayla bir ödeme oluşur. Başarı mesajından sonra ayrıntıda kilometre, işletme ve açıklama girilmemiş görünür.
- [x] AC-3 — Sekiz gider kategorisinin her biri kaydedilebilir. Tanımsız kategori reddedilir. Yakıt seçimi dolum formunu açar. Bir dolum ve farklı günlere ait iki gider kaydedilince yeniden açılan gider listesinde yalnız iki gider, yeni tarih üstte görünür. Dolum listesinde yalnız dolum kalır.
- [x] AC-4 — Her zorunlu alan ayrı ayrı boşken, tarih geçersizken, alıştan bir gün önce veya Türkiye'de yarınken, tutar sıfır, negatif, 0,001 TL veya 10.000.000.000.000.000,00 TL iken kayıt engellenir. Düzeltince ilgili hata kalkar. Alış günü, bugün, 0,01 TL ve üst sınır kabul edilir. 1.250,50 TL yeniden açıldığında aynen görünür. İşletme adında 120, açıklamada 500 karakter eksiksiz kaydedilir. 121 ve 501 karakter ayrı ayrı alan hatası verir ve kaydı engeller.
- [x] AC-5 — Alış sayacı 48.000, önceki dolum 48.200 ve sonraki gider 48.500 iken araya 48.200 veya 48.500 girilebilir. 48.199, 48.501, negatif ve kesirli değerler reddedilir. Giderin belirlediği sınırı ihlal eden dolum da reddedilir. Son gün 48.700 ve ardından 48.600 girilince iki listede güncel sayaç 48.700 kalır. Kilometresiz ve eski kayıtlar alış ve güncel sayaçları değiştirmez.
- [x] AC-6 — Aynı araç, gün, kategori ve tutarda işletme veya açıklama farklı olsa bile önceki gider gösterilir. Dört eşleşme alanından biri değişince başka eşleşme yoksa uyarı kalkar. İnceleme ve vazgeçme sayıyı değiştirmez. Ayrı ödeme onayı bir kayıt ekler. Üçüncü eşleşen taslakta önceki iki giderden en son kaydedilenin işletmesi ve açıklaması gösterilir. Eşzamanlı iki farklı taslakta ikinci eşleşen ödeme açık ayrı ödeme onayı olmadan oluşmaz.
- [x] AC-7 — Kayıt sürerken ilerleme görünür. Çift dokunma, eşzamanlı gönderim ve yanıt kaybı sonrası yeniden deneme tek ödeme üretir. Bağlantı hatasında kilometre, işletme ve açıklama dahil girişler korunur. Tekrar aynı ayrıntıyı açar. Yarım kalan yazımda ödeme veya gider kalmaz. Kesin sayaç reddinden sonra düzeltme ve yeniden onay mümkündür.
- [x] AC-8 — Telefonda Clio taslağı açıkken tablette Egea seçilirse telefondaki araç değişmez. Clio'ya kaydedilen 2.400,00 TL, 48.500 km, Örnek Servis ve “Yağ değişimi” bilgileri tablette Clio yenilendiğinde tek kayıtta eksiksiz görünür. Egea giderleri ve cihazların kendi seçimleri korunur.
- [x] AC-9 — Oturumsuz veya yabancı hesapla liste, ayrıntı, tekrar kontrolü ve kayıt reddedilir. Başka hesaba ait araç veya gider bilgisi gösterilmez. Oturum sona erdiğinde veya hesap değiştiğinde liste, taslak, ayrıntı ve gecikmiş yanıt görünmez.
- [x] AC-10 — Telefon ve tablette klavyeyle gider eklenir, tekrar uyarısından önceki kayda gidilip dönülür ve ayrıntı açılır. Ekran okuyucu araç, alanlar, tutar, hatalar ve eylemleri görsel sırada adlandırır. Dar ekranda açıklamalar kesilmez. Normal metin kontrastı en az 4,5:1 olur.

## Definition of Done

- [x] Her kabul kriteri bağımsız kanıta ve kasıtlı hatayı yakalayan teste bağlandı.
- [x] `scripts/check` tam profilde başarılı.
- [x] Bağımsız inceleme ve insan değerlendirmesi tamamlandı. Gerçek bulgular giderildi, reddedilenler gerekçelendirildi ve ertelenenler kaydedildi.
- [x] İlgili belgeler ve karar kayıtları güncellendi.
- [x] Spec `specs/done/` altına taşındı.

## VERIFY

Bağımsız QA, 30.12.2026, 0e79974. `./scripts/check` tam profilde 753 saniyede tamamlandı. 44 birim, 81 Flutter ve 37 entegrasyon testi geçti. Geçici kopyalarda 10 istemci ve 3 sunucu hatası ayrı testlerde yakalandı. e349d23 sürümündeki telefon ve tablet galerisi (00–18, 11b ve 14b) yeniden incelendi. İki sürüm arasında mobile/lib ve backend/Api değişmedi. Görsel değerlendirme ve SHIP onayı, ahmettbalki, 30.12.2026.

| Acceptance criterion | Evidence | Status |
|---|---|---|
| AC-1 | expense_flow_test.dart yükleme, hata ve yeniden denemeyi sınadı. Yükleme mesajı kaldırılınca test başarısız oldu. Görüntüler 01–03, 09–10. | PASS |
| AC-2 | expense_form_test.dart ve OnlyConfirmedExpensesPersistAndReopenSeparately iptali, tek ödemeyi ve boş alanları doğruladı. Bir kuruşluk fark yakalandı. Görüntüler 04, 06–08. | PASS |
| AC-3 | EveryExpenseCategorySurvivesReopening, OnlyConfirmedExpensesPersistAndReopenSeparately ve expense_flow_test.dart sekiz kategoriyi, tarih sırasını ve dolum ayrımını sınadı. Geçiş seçeneğinin kaldırılması yakalandı. Görüntüler 10, 17. | PASS |
| AC-4 | ExpenseRulesTests, expense_form_test.dart ve OnlyConfirmedExpensesPersistAndReopenSeparately tarih, kuruş ve metin sınırlarını sınadı. 121 karakterin kabulü yakalandı. Görüntü 05. | PASS |
| AC-5 | BothKindsShareInclusiveBoundsAndCurrentReading ve expense_form_test.dart negatif kilometrenin kabulünü ve 48.700 yerine 48.000 gösterilmesini yakaladı. Görüntüler 07, 10. | PASS |
| AC-6 | OnlyLatestReviewedMatchCanBeConfirmed, expense_api_test.dart ve expense_flow_test.dart eski eşleşmenin seçilmesini ve önceki kayıt kimliğinin gönderilmemesini yakaladı. Görüntüler 11, 11b, 12. | PASS |
| AC-7 | OneDraftAcrossConcurrentRetriesAndPaymentTypes, FailedExpenseLeavesNoDraftOrPayment ve expense_controller_test.dart tek ödemeyi ve geri almayı sınadı. Tekrarı yeni sayma ve yeniden denemede ayrıntıyı açmama yakalandı. Görüntüler 13–15, 14b. | PASS |
| AC-8 | OwnerDevicesShareOnlyTheirVehiclesOverHttps ve expense_controller_test.dart iki cihazdaki kayıtları doğruladı. Egea yerine Clio sorgulanınca otopark kaydı bulunamadı. Görüntüler 00, 15. | PASS |
| AC-9 | OwnerDevicesShareOnlyTheirVehiclesOverHttps ve expense_controller_test.dart dört işlemin erişimini ve geciken yanıtı sınadı. Çıkışta eski listenin kalması iki hesap senaryosunda yakalandı. Görüntüler 16, 18. | PASS |
| AC-10 | expense_accessibility_test.dart iki boyutta klavye, semantik sıra ve kontrastı sınadı. 500 karakterlik açıklamanın tek satıra kesilmesi yakalandı. Görüntüler 04–06, 11–12, 15. | PASS |

## Scorecard (fill at ship)

| Metric | Value |
|---|---|
| Spec revisions | 0 |
| Fix rounds | 2 |
| Review findings: real / noise / deferred | 6 / 0 / 0 |
| Regressions introduced | 0 doğrulanmış |
| Bugs escaped to production | Henüz üretime çıkmadı |
