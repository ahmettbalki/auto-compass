# Spec 0009 — Araç karnesi ve yakıt tüketimi

- Status: Shipped
- Mode: lite
- Plan: `specs/plans/0009-plan.md`
- Self-critique: done

## Intent

Araç sahibi seçtiği dönemde aracına ne kadar harcadığını ve kaç litre yakıt aldığını tek ekranda görür. Tüketim değerinin hangi mesafe ve dolumlardan geldiğini anlayabilir. Bir giderin kaynağını görmek için ilgili işlemlere geçer. Karne yalnızca seçilen aracı kapsar.

## Requirements

1. Garajdan seçili aracın karnesi açılır. İşlem geçmişindeki ay, özel tarih aralığı ve alıştan bugüne seçenekleri ile Türkiye tarih sınırları korunur. İlk açılışta içinde bulunulan ay gösterilir.
2. Dönem içindeki kayıtlı ödemeler kategoriye göre toplanır. Yakıt için ödenen tutar ve alınan toplam litre gösterilir. Taslaklar ve silinmiş kayıtlar hariçtir. Alış bedeli yalnızca alıştan bugüne görünümünde ayrı gösterilir ve genel toplama bir kez eklenir.
3. Kategori seçilince aynı aracın aynı dönemdeki işlemleri o kategoriyle açılır. Dönüşte araç ve dönem korunur. Yenilemede ödemeler, litreler ve tüketim birlikte güncellenir.
4. Tüketim aralığı iki tam depo arasındadır. Başlangıç ve bitiş kilometreleri kayıtlı, fark pozitif olmalıdır. İlk dolumun litresi hariç, aradaki kısmi dolumlar ve bitiş dolumu dahildir. Kısmi dolumda kilometre gerekmez.
5. Bitiş dolumu seçilen döneme düşen geçerli aralıklar alınır. Önceki dönemdeki başlangıç ve ara dolumlar hesaba katılabilir. Dönem içindeki satın alımlar ile tüketimde kullanılan litre ve mesafe ayrı belirtilir. Henüz kapanmayan aralık bekler.
6. Geçerli aralıkların litre toplamı 100 ile çarpılıp mesafe toplamına bölünür. Ortak tam depo yalnızca önceki aralığın bitişinde litreye girer. Eksik dolum bildirilen aralık dışlanır. Geçerli aralık yoksa tüketim sıfır gösterilmez.
7. Dolum eklerken ve düzenlerken “Önceki kayıttan beri kaydetmediğim dolum var” seçeneği sunulur. İşaretli dolumun ara veya bitiş kaydı olduğu aralık tüketim hesabından çıkarılır. İşaretli dolum kilometresi bilinen bir tam depoysa sonraki aralığı başlatabilir. İşaret kaldırılınca aralık yeniden değerlendirilir.
8. Aynı gün yapılan dolumlarda ilk kayıt sırası korunur. Depo durumu bilinmeyen bir dolum, kilometresi eksik bir tam depo veya farklı yakıt türleri içeren aralık tüketim hesabına girmez. Hesap sonraki kilometresi bilinen tam depodan yeniden başlar. Geçersiz aralığın iki yanındaki kayıtlar birleştirilmez.
9. Ara değerler yuvarlanmaz. Nihai tüketim bir ondalık basamakla gösterilir ve tam yarımda yukarı yuvarlanır. Dışlanan aralığın nedeni açıklanır. Sonuç varsa yalnızca geçerli aralıkların hesaba katıldığı belirtilir.

## User experience

- Flow: Garaj → seçili araç → Araç karnesi → dönem → kullanım gideri, kategori dağılımı, alınan litre ve tüketim → kategori → işlem geçmişi → karne.
- States: Yükleme, ilk yükleme hatası ve tekrar deneme, boş dönem, sonuç, yetersiz veri, dışlanan aralık, tarih hatası, yenileme hatası, erişim kaybı ve oturum sonu. Yetersiz veride “Sonraki tam depoda hesaplanacak” görünür.
- Design reference: Araç Karnesi Alan Tanım Dokümanı v1.4, s. 2–3 ve 6. Mevcut telefon ve tablet teması korunur.
- Accessibility: Klavye ile dönem ve kategori seçilir. Türkçe etiketler, birimler ve uyarılar görsel sırada okunur. Normal metin kontrastı en az 4,5:1 olur.

## Constraints & out of scope

- Sensitive area: Finansal hesaplamalar, hesap ve araç yetkilendirmesi, cihazlar arası eşitleme.
- Garaj genel toplamı, aylık tahmin, bildirim, fiş ve ses tanıma ile görsel yenileme kapsam dışıdır.

## Acceptance criteria

- [x] AC-1 — Aralıkta 30, 10 ve 25 L dolum için 1.500,00, 500,00 ve 1.250,00 TL ile 2.400,00 TL bakım kaydedildiğinde yakıt 65 L ve 3.250,00 TL, kullanım gideri 5.650,00 TL olur. Başka ödeme yoksa alıştan bugüne 850.000,00 TL alışla toplam 855.650,00 TL olur. Aynı tarihleri özel aralıkta seçmek alış bedelini eklemez.
- [x] AC-2 — 48.000 km tam 30 L, kilometresi boş kısmi 10 L ve 48.500 km tam 25 L için tüketimde 35 L, 500 km ve 7,0 L/100 km görünür. İlk dolum tek başına kaldığında “Sonraki tam depoda hesaplanacak” görünür.
- [x] AC-3 — 30 Kasım tam depo, 1 Aralık kısmi 10 L ve 4 Aralık tam 25 L ile 500 km gidilmişse yalnızca 4 Aralık seçildiğinde alınan 25 L, tüketilen 35 L ve 7,0 L/100 km görünür. 3 Aralıkta biten döneme bu aralık girmez.
- [x] AC-4 — Aynı dönemde biten ardışık 500 km için 35 L ve 100 km için 10 L aralıkları toplam 600 km ve 45 L üzerinden 7,5 L/100 km verir. 400 km için 25 L sonucu 6,3 L/100 km görünür.
- [x] AC-5 — AC-4 örneğinde ikinci aralığın bitişinde eksik dolum bildirilirse yalnız ilk aralıktan 7,0 L/100 km hesaplanır. Düzenlemede işaret görünür ve kaldırılınca 7,5 geri gelir. Bunun yerine iki aralığın ortak tam deposu işaretlenirse yalnız ikinci aralıktan 10,0 L/100 km hesaplanır. AC-2’de kısmi dolum işaretlenirse tek aralık dışlanır, nedeni gösterilir ve tüketim değeri verilmez. Ödemeler ve alınan litre değişmez.
- [x] AC-6 — Eşit kilometre, kilometresi eksik tam depo, bilinmeyen depo durumu ve farklı yakıt ayrı ayrı sınanır. Geçersiz aralık atlanır. Sonraki güvenilir başlangıç ve bitişle sonuç yeniden oluşur. Aynı gün artan kilometreli iki tam depo kayıt sırasıyla hesaplanır.
- [x] AC-7 — Yakıt üç dolumu, Bakım tek gideri açar. Geri dönünce dönem korunur. Başka cihazda 10 L kısmi dolum 15 L olarak düzeltilince yenilemede toplam 70 L ve tüketim 8,0 olur. Son tam depo silinince toplam 45 L kalır ve tüketim beklemeye döner.
- [x] AC-8 — Alış öncesi, yarın, eksik veya ters aralık alan hatası verir. Düzeltince hata kalkar. İki uç gün dahildir. Boş dönemde 0,00 TL, 0 L ve yetersiz veri açıklaması görünür. İlk yüklemede bekleme ve hata boş sonuçtan ayrılır. Tekrar deneme çalışır. Yenileme hatasında yalnız aynı seçimdeki son sonuç uyarıyla korunur.
- [x] AC-9 — Oturumsuz veya yabancı hesap başka aracın verisini alamaz. Araç veya hesap değişince, çıkışta ve erişim reddinde önceki değerler gizlenir. Geciken yanıtlar bu değerleri geri getirmez.
- [x] AC-10 — Telefon ve tablette klavyeyle karneyi açma, dönem değiştirme, kategoriye girme ve geri dönme tamamlanır. Araç, dönem, tutar, litre, mesafe, tüketim ve uyarılar Türkçe ve sıralı okunur. Büyük tutarlar kesilmez. Normal metin kontrastı en az 4,5:1 olur.

## Definition of Done

- [x] Her kabul kriteri bağımsız kanıta ve kasıtlı hatayı yakalayan teste bağlandı.
- [x] `scripts/check` tam profilde geçti.
- [x] Bağımsız inceleme ve insan değerlendirmesi tamamlandı, gerçek bulgular giderildi ve diğer kararlar gerekçeleriyle kaydedildi.
- [x] İlgili belgeler ve karar kayıtları güncellendi.
- [x] Spec `specs/done/` altına taşındı.

## VERIFY

Bağımsız QA, 31.12.2026 tarihinde temiz geçici klonda `./scripts/check` çalıştırdı. CHECK GREEN (full, 8 steps, 1206 s) @9569ca7. Android APK derlendi. 53 birim, 160 Flutter ve 71 entegrasyon testi geçti. Atlanan test yok. Geçici kopyalarda 13 kasıtlı hata yakalandı. Android 36 üzerinde 360×800 ve 900×1100 boyutlarında 10 önceki ve 58 güncel görüntü karşılaştırıldı. Görüntü numaraları her iki boyut için geçerlidir.

Tekrar için depo kökünde `dotnet test backend/AutoCompass.slnx --disable-build-servers --filter FullyQualifiedName~VehicleReport` ve mobile altında `flutter test test/missing_refueling_test.dart test/vehicle_report_api_test.dart test/vehicle_report_controller_test.dart test/vehicle_report_flow_test.dart test/vehicle_report_accessibility_test.dart` çalıştırılır.

| Acceptance criterion | Evidence | Status |
|---|---|---|
| AC-1 | PeriodTotalsMatchHistory 65 L, 3.250 TL yakıt, 5.650 TL kullanım ve yalnız alıştan bugüne 855.650 TL doğruladı. Kayıt başına bir kuruş eklenince 325000 yerine 325003 bulundu. Görüntüler 11–13, 18. | PASS |
| AC-2 | PartialWithoutOdometer ve vehicle_report_flow_test.dart ile 35 L, 500 km ve 7,0 L/100 km doğrulandı. Kilometresiz kısmi dolum atlanınca 25000 mL bulundu. Görüntüler 11–12, 21. | PASS |
| AC-3 | CountByClosingDay 4 Aralıkta alınan 25 L ile tüketimde kullanılan 35 L ayrımını sınadı. Önceki dolumlar atlanınca hesapta 0 mL kaldı. Görüntü 18 benzer bir tek gün seçimini gösterir. | PASS |
| AC-4 | WeightByDistanceAndRoundOnce 45 L ve 600 km için 7,5 sonucunu doğruladı. 25 L ve 400 km için yarım aşağı yuvarlanınca 63 yerine 62 bulundu. | PASS |
| AC-5 | MissingBeforeChangesConsumptionButNotPurchases, MissingBeforeFill, ChangingOnlyMissingBeforeRequiresFreshDuplicateApproval ve missing_refueling_test.dart işaretin etkisini ve değişmeyen alımları sınadı. İşaret okunmayınca 70 yerine 75 bulundu. Görüntüler 02–07, 22–23. | PASS |
| AC-6 | InvalidIntervalsRestart, MissingReadingClosesReasonsInTheirOwnPeriod ve SameDayOriginalSequence ile dönem ve sıra doğrulandı. Bilinmeyen depo kabul edilince sonuçsuz aralıkta 90 çıktı. Aynı gün sırasının ters çevrilmesi yakalandı. Görüntü 23. | PASS |
| AC-7 | SecondDeviceRefresh, ConcurrentDeleteSnapshot ve vehicle_report_flow_test.dart düzenleme sonrası 70 L ve 8,0 değerlerini, silme sonrası 45 L ve beklemeyi doğruladı. ReadCommitted ile ikinci sorguda kayıt kayboldu. Görüntüler 14–16, 25–26. | PASS |
| AC-8 | DateBounds, vehicle_report_flow_test.dart ve vehicle_report_controller_test.dart sınırlar, boş dönem ve yenileme hatalarını doğruladı. Kategori kontrolü ters çevrilince 400 yerine 200 geldi. Alış günü dışlanınca beklenen tarih hatası kayboldu. Görüntüler 09–11, 17–20. | PASS |
| AC-9 | OwnerOnly ve araç karnesi denetleyici ve akış testleri ret ile oturum değişimini sınadı. 404 yerine 200 dönmesi ve çıkışta karne verisinin kalması yakalandı. Ek gözlemde geciken Clio yanıtı Egea sonucunu değiştirmedi. Görüntüler 27–28. | PASS |
| AC-10 | vehicle_report_accessibility_test.dart iki boyutta klavye, Türkçe okuma sırası, kontrast ve büyük tutarı doğruladı. Mesafe birimi mil yapılınca her iki boyutta 500 km etiketi kayboldu. Görüntüler 08, 11–16, 23–24. | PASS |

## Scorecard (fill at ship)

| Metric | Value |
|---|---|
| Spec revisions | 0 |
| Fix rounds | 1 |
| Review findings: real / noise / deferred | 3 / 0 / 0 |
| Regressions introduced | 0 doğrulanmış |
| Bugs escaped to production | Henüz üretime çıkmadı |
