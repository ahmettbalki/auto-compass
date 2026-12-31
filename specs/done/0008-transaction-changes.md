# Spec 0008 — İşlem düzenleme ve silme

- Status: Shipped
- Mode: lite
- Plan: `specs/plans/0008-plan.md`
- Self-critique: done

## Intent

Araç sahibi yanlış girdiği dolumu veya gideri aynı kayıt üzerinde düzeltir. Yanlışlıkla oluşturduğu ödemeyi açıkça onaylayarak silebilir. Geçmiş, gider toplamı ve kilometre bilgisi kalan kayıtları yansıtır. İşlem başka araca taşınmaz ve dolumla diğer gider birbirine dönüştürülmez.

## Requirements

- BR-1 ve BR-8 gereği yalnızca oturum açmış araç sahibi ilgili araçtaki kayıtlı ödemeyi değiştirebilir. İşlem açıldığı hesap ve araca bağlı kalır. Erişim kaybında açık form, karşılaştırma ve önceki veriler gizlenir.
- Düzenle mevcut değerlerle açılır. Tarih, ödenen tutar ve kilometre iki türde de değiştirilebilir. Dolumda yakıt türü, litre, birim fiyat, istasyon ve depo durumu, giderde sekiz gider kategorisinden biri, işletme ve açıklama düzenlenebilir. İsteğe bağlı bilgiler temizlenebilir. Araç ve işlem türü sabittir.
- 0005 ve 0006'daki giriş sınırları, tutar farkı uyarısı ve benzer ödeme denetimi aynen geçerlidir. Düzenlenen kayıt kendisiyle karşılaştırılmaz. Başka kayıtla eşleşme halinde ayrı ödeme olduğunu doğrulamak yalnızca düzenlenen kaydı günceller. Kaydetmeden önce araç ve son değerler görünür. Vazgeçmek kayıtları değiştirmez.
- BR-2 gereği kilometre ve tarih birlikte denetlenir. Eski değer çıkarıldıktan sonra yeni gün için önceki günlerin son sayacı veya alış kilometresi alt sınırdır. Sonraki sayaçlı ilk günün en düşük değeri üst sınırdır. Eşitlik geçerlidir. Aynı günün en büyük sayacı esas alınır. Son sayaç silinir veya temizlenirse kalan en güncel sayaç, yoksa alış kilometresi gösterilir.
- Silme onayı araç, tarih, kategori, tutar ve işlemin geri alınamayacağı bilgisini gösterir. Yalnız açık silme onayı ödemeyi ve ayrıntısını birlikte kaldırır. Vazgeçme veya geri dönüş silmez. Silinen ödeme eski bir kayıt isteği yeniden gönderildiğinde geri gelmez.
- BR-6 gereği düzeltme ilk kayıt sırasını korur. Başarıda seçili araç, dönem ve kategori korunarak liste ve toplam birlikte güncellenir. Filtre dışına çıkan satır kaybolur. Alış kaydı değişmez. Diğer cihazlar ve ilgili dolum veya gider listeleri yenilendiğinde aynı sonucu gösterir.
- Sonucu belirsiz istekte başarı gösterilmez. Girişler aynı oturumda korunur. Aynı işlemi yeniden denemek etkisini tekrarlamaz ve daha yeni değişikliği ezmez. Kesin ret halinde kayıt değişmez.
- BR-8 gereği başka cihazdaki değişiklik sessizce ezilmez. Kullanıcı kendi değerlerini ve güncel kaydı karşılaştırır. Güncel kaydı kabul edebilir veya kendi değişikliğini yeniden kontrol edip onaylayabilir. Eski değerler üzerinden verilen silme onayı güncellenmiş kaydı silmez. Güncel kayıt için yeni onay gerekir.
- Başka cihazda silinen kayıt için düzenleme veya silme girişiminde kullanıcıya kaydın silindiği bildirilir. Eski form kapanır, gelinen liste yenilenir ve işlem yeniden oluşturulmaz.

## User experience

- Flow: Garaj → seçili araç → İşlem geçmişi → ayrıntı → Düzenle → bilgileri kontrol et → Kaydet veya ayrıntı → Sil → silmeyi onayla → filtrelenmiş liste.
- İşlem geçmişi, Dolumlar ve Giderler listelerinden açılan ayrıntılarda Düzenle ve Sil sunulur. Kullanıcı işlem sonunda geldiği listeye döner.
- States: Ayrıntı, düzenleme, alan hatası, benzer kayıt ve fiyat farkı uyarısı, silme onayı, bekleme, başarı, boş sonuç, bağlantı hatası, sürüm çakışması, başka cihazda silinme ve erişim kaybı.
- Design reference: Araç Karnesi Alan Tanım Dokümanı v1.4, s. 4, 03–05 ve s. 10, servis tutarı düzeltme örneği. Yeni eylemler için 30.12.2026 tarihinde onaylanan mevcut ayrıntı akışı esas alınır.
- Accessibility: Telefon ve tablette klavye ile düzenleme, karşılaştırma, onay ve vazgeçme tamamlanır. Türkçe etiketler, tutarlar, hatalar ve geri alınamazlık uyarısı görsel sırayla okunur. Normal metin kontrastı en az 4,5:1 olur.

## Constraints & out of scope

- Sensitive area: Yetkilendirme, kişisel veriler, finansal hesaplamalar ve cihazlar arası eşitleme.
- Split: Düzenleme ve silme, ortak ayrıntı ekranı ve doğrulama kuralları nedeniyle ahmettbalki tarafından 30.12.2026 tarihinde tek kapsam olarak onaylandı.
- Alış kaydını değiştirme, araçlar arası taşıma, tür dönüştürme, toplu silme, geri alma, çevrimdışı değişiklik kuyruğu ve yeni raporlar kapsam dışıdır.

## Acceptance criteria

- [x] AC-1 — 1.250,50 TL dolum ve 2.400,00 TL bakım bulunan ayda bakım 2.100,00 TL yapılınca aynı iki kayıt ve 3.350,50 TL görünür. 850.000,00 TL alışla genel toplam 853.350,50 TL olur. Eşit tarihli kayıtların ilk sırası korunur. Diğer cihaz yenilemede aynı tutarları görür.
- [x] AC-2 — Dolumun mevcut alanlarıyla açılan formda 25,000 L ve 50,0000 TL birim fiyat için 1.250,00 TL hesaplanır. 1.250,50 TL ödeme ile fark gösterilir. İstasyon temizlenip onaylanınca ayrıntıda istasyon yoktur ve ödeme 1.250,50 TL kalır. Başka araç veya gider türü seçilemez. Vazgeçme değişiklik yapmaz.
- [x] AC-3 — Aralık ve Bakım seçiliyken tek eşleşme Kasım ve Onarım olarak düzeltilirse filtreler korunur, eşleşme yok mesajı ve 0,00 TL görünür. Kasım ve Onarım seçildiğinde aynı ödeme bir kez görünür. İlgili gider listesi yenilendiğinde eski kategori ve tarih görünmez.
- [x] AC-4 — Alış günü 15.11.2026, Türkiye'de bugün 30.12.2026 iken iki sınır kabul edilir. 14.11 ve 31.12 tarihleri, sıfır litre, sıfır tutar veya 1,001 TL alan hatası verir. Kendi kaydı tekrar uyarısı üretmez. Başka ödeme ile eşleşmede vazgeçme iki kaydı korur, ayrı ödeme onayı üçüncü kayıt oluşturmaz.
- [x] AC-5 — 10 Aralık'ta 48.000 ve 16 Aralık'ta 48.500 km arasında kalan diğer türdeki bir kayda 47.999 veya 48.501 girilemez. İki sınır kabul edilir. Tarih değişince yeni komşular esas alınır. Aynı günün en yüksek sayacı silinince o günün kalan en yükseği, tüm işlem sayaçları temizlenince alış kilometresi iki listede de görünür.
- [x] AC-6 — Son ödeme silinirken araç, tarih, kategori, tutar ve geri alınamayacağı okunur. İptal ve geri dönüşte kayıt aynıdır. Onaydan sonra ayrıntı alınamaz, geçmiş boş ve kullanım gideri 0,00 TL olur. Alıştan bugüne genel toplam yalnız alış bedelidir. Yenileme ve eski oluşturma isteğinin tekrarı kaydı geri getirmez.
- [x] AC-7 — Düzenleme ve silmede yanıt beklenirken ikinci dokunuş yeni işlem başlatmaz. Yanıt kaybolunca belirsizlik ve yeniden deneme gösterilir. Tekrarda düzeltme veya silme bir kez yansır. Kesin reddedilen değişiklik listeyi ve toplamı etkilemez.
- [x] AC-8 — Telefon 2.400 TL bakımı açık tutarken tablet 2.100 TL kaydederse telefonun 2.200 TL önerisi güncel tutarla birlikte gösterilir. Günceli seçince 2.100 TL kalır. Kendi değerini yeniden onaylayınca arada değişiklik yoksa 2.200 TL olur. Eski silme onayı güncel kaydı kaldıramaz. Tablette silinmiş ödeme telefonda düzenlenmek veya silinmek istendiğinde silindiği bildirilir, eski form kapanır ve gelinen liste yenilenir. Ödeme geri gelmez.
- [x] AC-9 — Oturumsuz, yabancı hesapla veya aynı hesabın başka aracı üzerinden düzenleme ve silme reddedilir. Kayıt bilgileri sızmaz, sahibin toplamı değişmez. Çıkış, hesap değişimi veya erişim reddi sonrasında açık değerler ve geciken yanıtlar görünmez.
- [x] AC-10 — İşlem geçmişi, Dolumlar ve Giderler ayrıntılarında Düzenle ve Sil bulunur. Her girişten kendi listesine dönülür. Telefon ve tablette klavyeyle ayrıntıdan düzenleme, hata düzeltme, sürüm seçme, silmeden vazgeçme ve silmeyi onaylama tamamlanır. Türkçe araç, alan, hata, iki sürümün tutarları ve silme uyarısı görsel sırada okunur. Tutarlar kesilmez ve normal metinde kontrast en az 4,5:1 olur.

## Definition of Done

- [x] Her kabul kriteri bağımsız kanıta ve kasıtlı hatayı yakalayan teste bağlandı.
- [x] `scripts/check` tam profilde başarılı.
- [x] Bağımsız inceleme ve insan değerlendirmesi tamamlandı. Gerçek bulgular giderildi, reddedilenler gerekçelendirildi ve ertelenenler kaydedildi.
- [x] İlgili belgeler ve karar kayıtları güncellendi.
- [x] Spec `specs/done/` altına taşındı.

## VERIFY

Bağımsız QA · 31.12.2026 · `./scripts/check` · CHECK GREEN (full, 8 steps, 1390 s) @2e88ede. 49 birim, 144 Flutter ve 61 entegrasyon testi geçti. Android APK derlendi. Geçici kopyada 14 kasıtlı hata yakalandı. Android emülatöründe sabit verilerle telefon ve tablet için önce 7’şer, sonra 39’ar görüntü incelendi. Galeri numaraları her iki boyut için geçerlidir.

Tekrar için depo kökünde `dotnet test backend/AutoCompass.slnx --disable-build-servers --filter FullyQualifiedName~PaymentChange` ve mobile altında `flutter test test/payment_change_api_test.dart test/payment_change_controller_test.dart test/payment_change_flow_test.dart test/payment_change_accessibility_test.dart` çalıştırılır.

| Acceptance criterion | Evidence | Status |
|---|---|---|
| AC-1 | EditKeepsSequenceAndTotals ve SecondDeviceSeesCorrection sıralamayı ve toplamları doğruladı. Bir kuruş fazlalığı iki test de yakaladı. Görüntüler 20–21. | PASS |
| AC-2 | FuelEditRechecksNeighborsAndKeepsPaidAmount, OwnerVehicleTypeAndDraftCannotChange ve fuel prefill istasyonun temizlenmemesini yakalayan test dahil ödeme farkını ve iptali sınadı. Görüntüler 04–09. | PASS |
| AC-3 | MoveMonthAndCategory ve moving a payment preserves yanlış tarihi Kasım sorgusunda eksik ödeme olarak yakaladı. Görüntüler 22–24. | PASS |
| AC-4 | DateAndPrecisionBounds, ExcludesSelfFromDuplicates ve NewDuplicateRequiresExplicitConfirmation bugünün reddini ve kendi kaydıyla eşleşmeyi yakaladı. Görüntüler 11–13. | PASS |
| AC-5 | RecomputeReadingsAcrossTypes, FuelEditRechecksNeighborsAndKeepsPaidAmount ve ListAndOdometerShareSnapshotAcrossConcurrentDeletion sınırları ve silme anını sınadı. Eşitliğin reddi ve aynı gün 48.400 yerine 48.300 seçilmesi yakalandı. | PASS |
| AC-6 | DeleteLastAndReplayCreation, CompetingEditsAndDeletes ve back cancels deletion iptal ve tekrarı sınadı. Onaysız silme yakalandı. Görüntüler 25–26, 31. | PASS |
| AC-7 | RetryAfterLaterChange, FailureBeforeCommitRollsBackPaymentDetailAndReceipt ve lost reply and double tap tekrarın reddini yakaladı. Görüntüler 17–20, 29–31. | PASS |
| AC-8 | CompetingEditsAndDeletes, OnlyOneWriterWins ve remote deletion eski onaya 409 yerine 200 dönmesini ve iki yazmanın da kabulünü yakaladı. Görüntüler 14–16, 27–28, 32, 34. | PASS |
| AC-9 | RejectsCrossAccountAndVehicle, logout and account replacement ve denial while editing başka araç için 404 yerine 200 dönmesini ve ret sonrası değerlerin kalmasını yakaladı. Görüntüler 33, 35. | PASS |
| AC-10 | payment_change_accessibility_test.dart üç girişte klavye akışını, sırayı, tutarları ve kontrastı sınadı. Silme uyarısı kaldırılınca iki boyutta da test kırıldı. Görüntüler 01–05, 10–16, 25–28. | PASS |

## Scorecard (fill at ship)

| Metric | Value |
|---|---|
| Spec revisions | 0 |
| Fix rounds | 1 |
| Review findings: real / noise / deferred | 3 / 0 / 0 |
| Regressions introduced | 0 doğrulanmış |
| Bugs escaped to production | Henüz üretime çıkmadı |
