# Spec 0004 — Garaj ve araç ekleme

- Status: Shipped
- Mode: lite
- Plan: `specs/plans/0004-plan.md`
- Self-critique: done

## Intent

Araç sahibi giriş yaptıktan sonra ilk aracını alış bilgileriyle birlikte kaydeder. Garajında kendi araçlarını görür ve bu cihazda kullanacağı aracı seçer. Alış kaydı, ileride kullanım giderlerinden ayrı gösterilecek ilk ödeme ve kilometre bilgisini sağlar.

## Requirements

- BR-1 ve BR-2 uyarınca araç yoksa ilk araç kaydı, araç varsa garaj açılır. Her araç yalnız sahibine görünür. Seçim cihaza özeldir.
- Marka, model, model yılı, yakıt türü, alış tarihi, alış bedeli ve alış kilometresi zorunludur. Araç başına tek alış kaydı vardır.
- Plaka, motor ve vites isteğe bağlıdır. Fotoğraf ve ekspertiz bu sürümde alınmaz.
- Model yılı 1886 ile içinde bulunulan takvim yılından sonraki yıl arasında olabilir. Alış tarihi bugünden sonra olamaz. Alış bedeli pozitif TL tutarı, alış kilometresi sıfır dahil tam sayı olmalıdır. Sıfır bedelli devir bu sürümün dışında kalır.
- Kayıt sırasında yanıt kaybolur veya zaman aşımı olursa girilenler korunur. Kullanıcı aynı kaydı yeniden deneyebilir; bu işlem ikinci araç veya alış kaydı oluşturmaz.

## User experience

- Flow: Giriş → garajı yükleme → ilk aracı ekleme veya garajdan yeni araç ekleme → araç ve alış bilgilerini girme → kaydetme → garajda aracı görme ve seçme.
- States: Yükleniyor, boş garaj, araç listesi, eksik veya hatalı giriş, kaydediliyor, bağlantı hatası, başarılı kayıt, süresi dolan oturum.
- Design reference: Yok — yukarıdaki akış tasarımdır. Telefon ve tablette form, araç bilgileri ve alış bilgileri olarak iki adımda sunulur.
- Accessibility: Alanlar ve eylemler Türkçe adlandırılır. Hatalar metinle açıklanır. Klavye ve ekran okuyucu sırası görsel sırayı izler.

## Constraints & out of scope

- Sensitive area: Kimlik doğrulama ve yetkilendirme, kişisel veriler ve belgeler, finansal hesaplamalar, cihazlar arası eşitleme.
- Kapsam araç ekleme, listeleme ve cihazda seçimle sınırlıdır. Araç veya alış kaydını düzenleme ve silme sonraki çalışmalara bırakılır.
- Split: Ekleme, listeleme ve seçim tek bir ilk araç kaydı ve garaj akışı olarak tutulur; bu akışın tamamı ilk kullanımı bitirmek için gereklidir.
- Yakıt, diğer giderler, raporlar ve tahminler ayrı çalışmalardır.

## Acceptance criteria

- [x] AC-1 — Geçerli oturumla açılışta yükleme görünür. Araç yoksa ilk araç formuna, varsa yalnız hesap sahibinin araçlarını gösteren garaja geçilir. Yükleme hatası boş garaj gibi gösterilmez ve yeniden denenebilir.
- [x] AC-2 — Her zorunlu alan tek başına boş bırakıldığında ilgili hata metinle belirtilir ve kayıt oluşmaz. İsteğe bağlı alanlar boşken geçerli kayıt tamamlanır.
- [x] AC-3 — Kararlaştırılan yıl, tarih, bedel ve kilometre sınırlarında geçerli değerler kabul edilir. Sınır dışı değerlerde araç ve alış kaydı oluşmaz.
- [x] AC-4 — Başarılı kayıt sonrası garajda bir yeni araç görünür. Yeniden açılışta araç ve ona ait tek alış kaydı aynı bilgilerle korunur.
- [x] AC-5 — Kaydetme sırasında ilerleme görünür. Art arda dokunma ve yanıt kaybı sonrası aynı işlemin yeniden denenmesi ikinci araç veya ikinci alış kaydı oluşturmaz.
- [x] AC-6 — Aynı hesabın telefon ve tabletinde yenileme sonrası yeni araç görünür. Bir cihazda başka araç seçilince diğerinin seçimi değişmez. Yeniden açılışta her cihaz kendi seçimini korur.
- [x] AC-7 — Oturumsuz erişim ve başka hesaba ait aracı okuma veya seçme reddedilir. Oturum sona erdiğinde garaj gizlenir. Farklı hesapla girişte önceki hesabın verisi görünmez.
- [x] AC-8 — Telefon ve tablette klavyeyle kayıt ve seçim tamamlanır. Ekran okuyucu alanları, eylemleri ve hataları adlandırır. Normal metin kontrastı en az 4,5:1 olur.

## Definition of Done

- [x] Her kabul kriterine bağımsız QA kanıtı ve kasıtlı bozulmayı yakalayan test eşlendi.
- [x] `scripts/check` başarılı.
- [x] Bağımsız inceleme ve insan değerlendirmesi tamamlandı, ertelenen bulgular kaydedildi.
- [x] İlgili belgeler ve kararlar güncellendi.
- [x] Spec `specs/done/` altına taşındı.

## Bağımsız QA kanıtları

27 Aralık 2026 tarihinde bağımsız QA, 90c6760 üzerinde sekiz kriteri doğruladı. Her satırdaki kasıtlı değişiklik geçici kopyada ilgili testi başarısız kıldı. Telefon ve tablet için 34'er görüntü incelendi. Ekran okuyucu etiketleri Flutter semantik ağacında sınandı.

| Acceptance criterion | Evidence | Status |
|---|---|---|
| AC-1 | garage_flow_test.dart ve ListAndFindNeverExposeOtherOwnersVehicle yüklemeyi, yeniden denemeyi ve sahip filtresini sınadı. Yükleme metni ve sahip filtresi ayrı ayrı bozuldu. Görüntüler 01–05, 17–18, 23. | PASS |
| AC-2 | HttpsApiRejectsAnonymousAndForeignAccount ve garage_form_test.dart ile yedi ayrı eksik alan ve boş isteğe bağlı alanlar doğrulandı. Marka ve kilometre zorunluluğunun kaldırılması yakalandı. Görüntüler 06–07, 11, 17, 28–34. | PASS |
| AC-3 | InvalidBoundaryValuesCannotCreateVehicle ve ValidYearDatePriceAndOdometerBoundariesPersist yıl, tarih, bedel ve kilometre sınırlarını sınadı. Ek veritabanı denetimi beş geçersiz girişte kayıt sayılarının değişmediğini doğruladı. Görüntüler 08–13, 22. | PASS |
| AC-4 | OneVehicleHasOnePersistedPurchase ve DeviceCanConfirmSignInReopenAndSignOut kalıcılığı doğruladı. Ek kontrolde tüm alanlar yeniden okundu ve bir kuruş fark yakalandı. Görüntüler 17, 23–25. | PASS |
| AC-5 | ConcurrentAndRepeatedSubmissionReturnsOneVehicle, garage_controller_test.dart ve garage_flow_test.dart çift dokunma korumasının kaldırılmasını ve yeniden denemede değişen işlem kimliğini yakaladı. Görüntüler 14–17. | PASS |
| AC-6 | TwoDevicesSeeSameVehicleAfterRefresh ve iki ayrı yerel depoyla yeniden açılış denetimi geçerli seçimi doğruladı. Yerel seçimi okumama yakalandı. Görüntüler 23–25. | PASS |
| AC-7 | GarageAccessTests ve garage_controller_test.dart oturumsuz erişim, yabancı araç seçimi ve gecikmiş yanıtları sınadı. Anonim izin ile sahiplik ve seçim denetimlerinin kaldırılması ayrı ayrı yakalandı. Görüntüler 26–27. | PASS |
| AC-8 | garage_accessibility_test.dart ve garage_form_test.dart klavye sırasını, etiketleri ve kontrastı sınadı. Eksik etiket, kesilen metin ve eski uyarılar yakalandı. Telefon hata metninin kontrastı 6,16:1 ölçüldü. Görüntüler 06–13, 19–25, 28–34. | PASS |

## Scorecard (fill at ship)

| Metric | Value |
|---|---|
| Spec revisions | 0 |
| Fix rounds | 3 |
| Review findings: real / noise / deferred | 9 / 0 / 0 (VERIFY ayrıca 3 gerçek bulgu) |
| Regressions introduced | 0 doğrulanmış |
| Bugs escaped to production | Henüz üretime çıkmadı |
