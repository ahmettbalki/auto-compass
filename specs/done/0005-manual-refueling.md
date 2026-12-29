# Spec 0005 — Elle yakıt dolumu kaydetme

- Status: Shipped
- Mode: lite
- Plan: `specs/plans/0005-plan.md`
- Self-critique: done

## Intent

Araç sahibi yakıt alımını telefonundan veya tabletinden elle kaydeder. Onay vermeden önce hangi araca ne kadar yakıt aldığını ve ödediği tutarı görür. Bağlantı kesilse bile aynı alımı iki kez ödemiş gibi görünmeden kaydı tamamlayabilir. Diğer cihazında ilgili aracın dolumlarını yenilediğinde aynı ödemeyi bir kez görür.

## Requirements

- BR-1, BR-3 ve BR-8 uyarınca yalnızca oturum açmış araç sahibi kendi aracına dolum ekleyebilir ve dolumlarını okuyabilir. Taslak açıldığı araca bağlı kalır. Diğer cihazdaki araç seçimi taslağı etkilemez.
- BR-4 uyarınca dolum tarihi, yakıt türü, pozitif litre ve pozitif ödenen TL tutarı zorunludur. Yakıt türü boşluklardan ibaret olamaz. İstasyon, kilometre, litre başına fiyat ve depo durumu isteğe bağlıdır. Depo durumu tam, kısmi veya bilinmiyor olabilir. Seçim yapılmazsa bilinmiyor olarak kalır.
- Dolum tarihi aracın alış gününden önce veya Türkiye'deki bugünün tarihinden sonra olamaz. Her iki sınır günü de kabul edilir.
- BR-2 gereği kilometre girilirse negatif olmayan tam sayı olmalı ve tarih sırasındaki komşu sayaçlarla tutarlı olmalıdır. Boş kilometre sıfır sayılmaz. Alış kilometresi değişmez. Güncel kilometre en son tarihli geçerli sayaç değeridir.
- Aynı gün birden fazla dolum yapılabilir. O günün sayaç değerleri giriş sırasından bağımsız olarak küçükten büyüğe sıralanır. Eşit değerler geçerlidir. Gün sonu sayacı o günün en yüksek değeridir. Alt sınır önceki günlerin son bilinen sayacı, yoksa alış kilometresidir. Sonraki günlerde sayaç varsa en yakın günün en düşük değeri üst sınırdır. Her iki sınıra eşit değerler kabul edilir.
- Litre en fazla üç, tutar iki, varsa pozitif birim fiyat dört ondalık basamak içerir. Fazla basamaklar sessizce yuvarlanmaz. Ödeme olarak yalnızca kullanıcının onayladığı tutar sayılır.
- Birim fiyat girilmişse litre ile birim fiyat çarpılır. Yalnızca sonuç en yakın kuruşa yuvarlanır, yarım kuruş yukarı tamamlanır. Hesaplanan tutar ödenen tutardan farklıysa onaydan önce iki tutar yan yana gösterilir ve fark açıklanır. Kullanıcı girişi düzeltebilir veya fiilen ödediği tutarı tek onayla kaydedebilir. Hesaplama ödenen tutarı değiştirmez.
- BR-5 gereği aynı araç, tarih, istasyon, litre ve tutarla başka bir dolum bulunduğunda önceki kayıt gösterilir. Kullanıcı mevcut kaydı inceleyebilir veya ayrı alımı açıkça onaylayabilir. Uyarıyı kapatmak ödeme oluşturmaz. Değiştirilen değerler yeniden kontrol edilir.
- İstasyon adları karşılaştırılırken baştaki ve sondaki boşluklar atılır, sözcükler arasındaki ardışık boşluklar tek boşluk sayılır. Türkçe büyük ve küçük harf farkı göz ardı edilir. İki boş istasyon eşleşir. Yalnız biri boşsa eşleşme olmaz.
- Her taslak en fazla bir ödeme ve ona bağlı bir dolum oluşturur. Onaydan önce taslak geçmişte görünmez. Kayıt tamamlanamazsa eksik ödeme veya tek başına dolum kalmaz. Yanıt kaybolduğunda aynı işlemin tekrarında önceki sonuç gösterilir. Bu tekrar ayrı alım sayılmaz.
- Dolum listesi yalnız ilgili araca ait kayıtları en yeni tarih üstte olacak şekilde gösterir. Kullanıcı kayda dokunarak girdiği bilgileri okuyabilir. Bağlantı hatasında mevcut liste korunur. Oturum sona erdiğinde önceki hesaba ait liste ve taslak gizlenir.

## User experience

- Flow: Garaj → seçili aracın dolumları → dolum ekle → araç adını, girilen bilgileri ve ödenen tutarı kontrol et → tek onayla kaydet → listede kaydı gör → ayrıntıyı aç. Olası tekrarda ayrı alım onayı normal kaydetme onayının yerini alır.
- States: Yükleniyor, boş liste, dolum listesi, ayrıntı, taslak, hatalı giriş, fiyat farkı uyarısı, olası tekrar, kaydediliyor, bağlantı hatası, başarı, oturum sonu.
- Design reference: Araç Karnesi Alan Tanım Dokümanı v1.4, sayfa 4–6, dolum kontrolü, elle giriş, işlem geçmişi ve garaj örnekleri. Elle giriş için yukarıdaki akış esas alınır.
- Accessibility: Telefon ve tablette alanlar, hatalar ve eylemler Türkçe adlandırılır. Klavye ve ekran okuyucu sırası görsel sırayı izler. Hata açıklamaları kesilmez ve yalnız renkle bildirilmez. Normal metin kontrastı en az 4,5:1 olur.

## Constraints & out of scope

- Sensitive area: Kimlik doğrulama ve yetkilendirme, kişisel veriler ve belgeler, finansal hesaplamalar, cihazlar arası eşitleme.
- Kapsam seçili araca elle dolum kaydetme ve bu kaydı iki cihazda doğrulamak için gereken salt okunur dolum listesi ve ayrıntısıdır.
- Fiş tarama, fotoğraf, ses, diğer giderler, kayıt düzenleme veya silme, genel işlem geçmişi filtreleri, tüketim hesabı, rapor ve tahmin kapsam dışıdır.
- Bağlantı hatasında açık formdan yeniden deneme desteklenir. Çevrimdışı otomatik gönderim ve cihazlar arasında taslak paylaşımı kapsam dışıdır.

## Acceptance criteria

- [x] AC-1 — Oturum açmış kullanıcı seçili aracın dolumlarını açınca önce yükleme durumunu görür. Kayıt yoksa boş liste ve ekleme eylemi görünür. Liste alınamazsa boş liste yerine açıklama ve yeniden deneme sunulur. Yenileme hatası mevcut satırları silmez.
- [x] AC-2 — Clio için 16.12.2026, benzin, 25 L ve 1.250,00 TL girildiğinde araç, tarih, yakıt, litre ve tutar onaydan önce görünür. İsteğe bağlı alanlar boşken tek onayla bir ödeme ve bir dolum oluşur. Ayrıntıda depo durumu bilinmiyor, kilometre boş kalır. Onaysız vazgeçme kayıt oluşturmaz.
- [x] AC-3 — Dört zorunlu alan ayrı ayrı boş bırakıldığında, yakıt türü yalnız boşluk olduğunda, litre veya tutar sıfır ya da negatif olduğunda ilgili hata gösterilir. Alış günü ve Türkiye'de bugün kabul edilir. Alıştan bir gün önce, yarın, geçersiz tarih, sıfır veya negatif birim fiyat ve fazla ondalık basamak kaydı engeller. 0,001 L ve 0,01 TL kabul edilir. Hatalı alan düzeltildiğinde eski uyarı kalkar.
- [x] AC-4 — Alış kilometresi 48.000 olan araçta önceki günün son sayacı 48.200 ve sonraki günün ilk sayacı 48.500 ise araya 48.200 veya 48.500 girilebilir. 48.199, 48.501, negatif ve kesirli kilometre reddedilir. En son güne sırasıyla 48.700, 48.600 ve 48.700 km girilirse üçü de kabul edilir ve güncel sayaç 48.700 kalır. Kilometresiz veya daha eski tarihli dolum güncel sayacı ya da alış kilometresini değiştirmez.
- [x] AC-5 — İstasyon, kilometre, birim fiyat ve depo durumu ayrıntıda korunur. Tam ve kısmi dolum ayırt edilir. 1 L × 50,0050 TL/L için 50,01 TL hesaplanır. Ödenen 50,01 TL ise fark uyarısı çıkmaz. Ödenen 50,00 TL ise iki tutar gösterilir ve tek onayla yalnız 50,00 TL kaydedilir. Yeniden açılışta en yeni tarih üsttedir.
- [x] AC-6 — Araç, gün, litre ve tutar aynıysa “İNCİ  PETROL” ile “inci petrol” eşleşir. İki istasyon da boşsa önceki dolum yine gösterilir. Yalnız biri boşsa veya araç farklıysa uyarı çıkmaz. Uyarıyı kapatmak veya önceki kaydı açmak kayıt sayısını artırmaz. Ayrı alım onayı tam bir yeni kayıt ekler.
- [x] AC-7 — Kayıt sürerken ilerleme görünür. Art arda dokunma, eşzamanlı gönderim ve kayıt tamamlandıktan sonra yanıtın kaybolması aynı taslaktan ikinci ödeme oluşturmaz. Hata sonrası tüm girişler korunur. Yeniden deneme mevcut sonucu gösterir. Yarım kalan kayıtta tek başına ödeme veya dolum bulunmaz.
- [x] AC-8 — Telefonda Clio taslağı açıkken tablette Egea seçilirse taslak Clio'ya bağlı kalır. Telefonda kaydedilen 1.250,00 TL tablette Clio listesi yenilendiğinde bir kez görünür. Egea listesi ve her cihazın seçimi değişmez.
- [x] AC-9 — Oturumsuz ve başka hesaba ait araç için listeleme, ayrıntı okuma ve kayıt reddedilir. Önceki kayıt uyarısı da başka hesaptan bilgi göstermez. Oturum sona erdiğinde veya hesap değiştiğinde açık taslak, liste ve gecikmiş yanıt yeni kullanıcıya görünmez.
- [x] AC-10 — Telefon ve tablette klavyeyle dolum ekleme, olası tekrar uyarısından dönüş ve ayrıntı açma tamamlanır. Ekran okuyucu araç adını, alanları, tutarı, hataları ve eylemleri sırayla adlandırır. Dar ekranda açıklamalar kesilmez. Normal metin kontrastı en az 4,5:1 olur.

## Definition of Done

- [x] Her kabul kriteri bağımsız kanıta ve kasıtlı hatayı yakalayan teste bağlandı.
- [x] `scripts/check` tam profilde başarılı.
- [x] Bağımsız inceleme ve insan değerlendirmesi tamamlandı. Düzeltmeler yeniden incelendi ve ertelenen bulgular kaydedildi.
- [x] İlgili belgeler ve karar kayıtları güncellendi.
- [x] Spec `specs/done/` altına taşındı.

## VERIFY

Bağımsız QA, 29.12.2026, 7561af4. Tam koşuda `./scripts/check` ile 42 birim, 62 Flutter ve 29 entegrasyon testi geçti. Telefon ve tablet için 01–40 numaralı ekranlar sabit HTTP yanıtlarıyla depo dışında yakalandı. Cihazlar arası veri ve yetki ayrıca HTTPS üzerinden sınandı. Her satırdaki kasıtlı hata geçici kopyada testin başarısız olmasına yol açtı.

| Acceptance criterion | Evidence | Status |
|---|---|---|
| AC-1 | refueling_flow_test.dart ve refueling_controller_test.dart ilk hata ve yenilemede satırların korunduğunu sınadı. Yükleme metni kaldırılınca iki boyutta hata yakalandı. Görüntüler 01–04, 20–21. | PASS |
| AC-2 | refueling_form_test.dart ve OnlyConfirmedPaymentPersistsWithOriginalValues vazgeçmeyi, tek ödemeyi ve boş alanları doğruladı. Litre gösterimini iki basamağa indirme yakalandı. Görüntüler 05–06, 12–19. | PASS |
| AC-3 | IstanbulMidnightAndInclusiveDates, RejectsInvalidFieldsBeforePersistence ve refueling_form_test.dart sınırları ve düzeltmeyi sınadı. Alış günü ve bir kuruşun reddi ayrı ayrı yakalandı. Görüntüler 07–12. | PASS |
| AC-4 | InclusiveNeighbors ve NeighborBoundsIgnoreSameDayAndMissingReadings komşuları, gün sonunu ve alış kilometresini doğruladı. 48.500 üst sınırının dışlanması yakalandı. Görüntüler 25–26. | PASS |
| AC-5 | ExactAmountsAndTurkishStation ve OnlyConfirmedPaymentPersistsWithOriginalValues hesaplanan 50,01 TL ile ödenen 50,00 TL ayrımını ve ayrıntıları doğruladı. Çift sayıya yuvarlama yakalandı. Görüntüler 22–24, 27–28, 34. | PASS |
| AC-6 | DuplicateNeedsLatestExplicitConfirmation, ExactAmountsAndTurkishStation ve refueling_flow_test.dart tekrar onayını sınadı. Türkçe harf dönüşümünün kaldırılması yakalandı. Görüntüler 29–36. | PASS |
| AC-7 | RetriesAndConcurrentDevicesResolveOnePayment, FailedRefuelingInsertRollsBackDraftAndPayment ve refueling_controller_test.dart tekrarın yeni kayıt sayılmasını ve erken işlem onayından kalan taslağı yakaladı. Görüntüler 16–18. | PASS |
| AC-8 | OwnerDevicesShareOnlyTheirVehiclesOverHttps ve refueling_controller_test.dart cihaz seçimlerini ve tek kaydı sınadı. Araç filtresi kaldırılınca Egea listesinde 125.000 kuruş yakalandı. Görüntüler 37–39. | PASS |
| AC-9 | OnlyOwnerCanReadPurchase, OwnerDevicesShareOnlyTheirVehiclesOverHttps ve refueling_controller_test.dart erişimi ve geç yanıtları sınadı. Sahiplik denetimi kaldırılınca yabancı hesapta 404 yerine 200 yakalandı. Görüntü 40. | PASS |
| AC-10 | refueling_accessibility_test.dart klavyeyi, okuma sırasını, metin sınırlarını ve kontrastı sınadı. Tekrar uyarısı semantik ağaçtan çıkarılınca iki boyutta hata yakalandı. Görüntüler 07–10, 24, 29–31, 35–36. | PASS |

## Scorecard (fill at ship)

| Metric | Value |
|---|---|
| Spec revisions | 0 |
| Fix rounds | 2 |
| Review findings: real / noise / deferred | 5 / 0 / 0 |
| Regressions introduced | 0 doğrulanmış |
| Bugs escaped to production | Henüz üretime çıkmadı |
