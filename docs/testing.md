# Test ve doğrulama

## The contract

Her kabul kriteri planda en az bir testle eşleşir. Testler yalnız durum kodunu veya iç uygulamayı değil gözlemlenebilir davranışı doğrular. Tüm testler ./scripts/check içinde çalışır.

## Frameworks & layout

Koşucu test APK'sını geçici emülatör açılırken derler. Android açılışını `sys.boot_completed` ile doğrular ve cihaz adının bu koşuya ait olduğunu kontrol eder. `flutter drive` hazır APK'yı kullanır. Sürücü yalnız başarılı testin gönderdiği `accountJourney` sonucunu kabul eder. ADB hazır olma sorguları hesap işlemlerini tekrarlamaz.

AccountJourneyTests, Category=Integration altında tek başına çalışır. Dinamik yerel HTTPS portunu yalnızca kendisinin oluşturduğu Android cihazına yönlendirir. Test posta kutusu bu geçici sunucudadır. Flutter integration_test kayıt, kullanıcı onayı, giriş, güvenli depodan yeniden açılış ve çıkışı sınar. İkinci oturum bağımsız bir API isteğiyle yenilenir. Yeniden açılış uygulama ağacını ve denetleyiciyi yeniden oluşturur. İşletim sistemi sürecini öldürmez. On dakikalık üst sınır PostgreSQL başlangıcını da kapsar. Test sunucusunun açık sertifikasına yalnız o testin istemcisi güvenir.

backend/tests altında xUnit, mobile/test altında Flutter birim ve widget testleri yer alır. Category=Integration tam profilde Testcontainers ile PostgreSQL 18 ve geçici HTTPS sunucusunu başlatır. mobile/live_test içindeki gerçek ağ testi Flutter ekranını bağlı ve kesik durumda sınar. Fiziksel cihaz gerektirmez. ArchUnitNET modül sınırlarını, integration_test mobil kullanıcı yolculuğunu sınar. Test adı davranışı açıklar. Yerel adımlar [geliştirme rehberinde](development.md).

Flutter Integration Test için tek bir koşucu geçici veritabanını, API'yi, uygulamayı ve gerekli başsız emülatörleri başlatır. Tek çalışan kullanır. Başarı, hata ve zaman aşımında kendi kaynaklarını temizler ve asıl çıkış kodunu korur. Test derlemesinde ve test aracında animasyonlar kapatılır. Sabit saat, saat dilimi, tr-TR, sabit tohum ve sahte OCR, ses ve bildirim hizmetleri kullanılır.

## What must be tested

Tüm BR kuralları, modül sınırları, yetki reddi, dosya temizliği, eşzamanlılık, yeniden deneme, işlem bütünlüğü ve sayısal sınırlar sınanır. Hassas alanlardaki her kriterin kasıtlı bozulmayı yakaladığı bağımsız QA tarafından kanıtlanır.

| Örnek | Beklenti |
|---|---|
| 1.330 TL fişte 80 TL market, iki tarama | Tek onayla 1.250 TL eklenir, uyarıyı kapatmak toplamı değiştirmez |
| Litre eksik | 25 L girilip onaylanana kadar toplam değişmez |
| 48.000 km ilk tam 30 L, ara 10 L, 48.500 km tam 25 L | 65 L alış, 7,0 L/100 km tüketim. Eksik dolum bildirilirse sonuç yok |
| 3.250 TL yakıt, 2.400 TL bakım, 850.000 TL alış | 5.650 TL kullanım, 855.650 TL genel toplam. Bakım 2.100 TL olunca kullanım 5.350 TL |
| Üç aylık ortalama 3.600 TL yakıt ve 600 TL otopark, 2.000 TL planlı bakım | 6.200 TL tahmin. 6.650 TL gerçekleşince fark 450 TL |
| 1.000 işlemli araç | Özet en geç 2 saniyede açılmalı. Tarama ilerlemesi görünür olmalı |

Pilot hedefi okunaklı fişin 30 saniyede kaydı ve aylık toplama ana ekrandan erişimdir. Sahte hizmetlerle gerçek tanıma başarısı kanıtlanamaz.

## Test layers

1. Kriteri doğru nedenle yakalayan en düşük katmanı seç. Arayüz durumlarını telefon ve tablet boyutlarında widget testleriyle kanıtla.
2. Uçtan uca bütçe toplam 10 dakika ve üç akıştır. Giriş → araç ekleme → garaj. Fiş → sesle kilometre → tek kayıt ve toplam. İki cihaz → eşitleme → tekrar ve sürüm çakışması. Bütçe aşılırsa yeni senaryoyu alt katmana taşı.
3. Yavaş testler yalnız tam profilde çalışır. check dışında kalan test kanıt sayılmaz.
4. Arayüz için ayrıca ekran görüntüsü gerekir. Görsel kanıt tek başına uçtan uca test gerektirmez.

## Protected-tests rule

Yeşil sonuç almak için doğrulamayı zayıflatma, test silme veya atlama yasaktır. Kırmızı testte prompts/recovery/red-test.md (R-02) uygulanır. Genişleyen listelerde yalnız kriterin gerektirdiği öğe ve sıra sınanır. Tam liste davranışsa onu koru. Önceden sabitlenen genişleyebilir listeye yeni beklenen değer eklemek, eskileri korumak ve plan ile commit mesajında belirtmek koşuluyla mümkündür. İzin listeleri ve hassas listeler için reddedilen yeni öğeyi kabul etmek ayrı CHANGE mini-spec ve Supersedes: <NNNN>/AC-x gerektirir. Kaldırma veya sırayı değiştirme yeni kriter gerektirir.

## Characterization tests

Testsiz kodu yeniden düzenlemeden veya mevcut davranışı değiştirmeden önce korunacak davranışı kusurlarıyla birlikte gözlemleyip testle sabitle.

## Evidence for UI criteria

VERIFY ajanı spec'teki her ekran ve durum için sabit verilerle başsız emülatörde görüntü alır. Boş, yükleniyor, hata, başarı ve izin reddi durumlarını kapsa. Değişikliklerde önce ve sonrayı göster. Görselleri ve geçici yakalama betiğini check ve depo dışında tut, SHIP sonrasında sil. İnsan SHIP sırasında galeriyi tasarımla karşılaştırır. Kanıt tablosunda görüntü kimliklerini, değerlendiren kişiyi ve tarihi belirt. İnsan yalnız ajanın erişemediği fiziksel cihaz veya harici sistem görüntüsünü sağlar, istisnayı kaydet. PR eki isteğe bağlıdır.

## Evidence policy

1. Depoda yalnız kriter, test adı ve tekrar komutu eşlemesi tutulur.
2. Üretilebilir çıktı, log, kapsam raporu ve konsol dökümü eklenmez.
3. Tekrar üretilemeyen kanıt PR'da veya SHIP sırasında gösterilir ve tabloda belirtilir.
4. Depo içine kopya veya klon oluşturulmaz. Temiz klon dış geçici dizinde çalışır, tek satır sonuç kaydedilir ve klon silinir.
5. evidence/ ve .evidence/ dizinleri yasaktır.

## Resource hygiene

1. Derleyici, paket hizmeti, test çalışanı, izleyici, tarayıcı, uygulama, konteyner ve emülatör çalışır kalamaz.
2. check.conf değişince ajan ./scripts/residue ve ./scripts/residue --fast çalıştırır. Her profil art arda iki koşuda süreç soyunu denetler. Yetim ve zombi süreçler sayılır. Önceden yaşayan başka üst süreçler altındaki işler ve çekirdek iş parçacıkları hariçtir. Önceden açık hizmete devredilen iş ölçülemeyebilir. Bellek bilgi amaçlıdır. Sızıntıda adımı ve çözümünü insana sun. İnsan makineyi boşaltmak zorunda değildir.
3. Hız için kalıcı sunucu bırakma. Anahtar değişikliklerinde iki profilde test sayılarının korunduğunu doğrula.
4. Etkileşimli mod yasaktır. Temizlik, hata halinde de aynı adımda yapılır.
5. Her koşu yeni veritabanı veya şema, dosya, kuyruk ve nesne alanı kullanır. Yarıda kesilen koşu sonrakini etkilemez. Süreç ölçümü veri izolasyonunu kanıtlamaz.

## Two speeds, one contract

1. ./scripts/check --fast geliştirme, ./scripts/check tam kanıt içindir.
2. Aşama çıkışı, PROVE, kurtarma çıkışı, VERIFY ve CI için CHECK GREEN (full, …) gerekir.
3. Fast derleme, analiz, biçim, birim, mimari ve widget testlerini içerir. Entegrasyon, uçtan uca ve yaklaşık bir dakikayı aşan adımlar tam profile ayrılır. Gerekirse önce analiz, sonra biçim ve birim testlerini taşı. Derlemeyi hızlı profilde mümkün olduğunca koru.
4. Bir test grubunu ayırırken dosya listesi yerine filtre ve tersini kullan. Her yeni test kapsanır.
5. Süreler check çıktısındaki en az üç koşunun medyanıdır.
6. Aynı commit'in tam başarısını SHA ve CI bağlantısıyla tekrar kullan. Yeni commit yeni tam koşu gerektirir. Yalnız specs/ değiştiren SHIP commit'i, commit öncesi doctor --strict çıktısı ve iki SHA arasında specs/ dışı boş fark kanıtıyla önceki başarıyı bir kez devralabilir. İki SHA'yı da belirt.
7. Yazarken tek testi kendi filtresiyle çalıştır. Bu, tam kanıt yerine geçmez.
8. Push öncesinde hızlı profil ve etkilenen yavaş testler çalışır. CI aynı commit'i tam sınayacaksa yerelde tam koşuyu yineleme.
9. Makine gereksinimleri check.conf içinde requires ile belirtilir. Eksik koşulda atlama yapılmaz. R-13 kararı ilk iskeletin PLAN aşamasında verilir.

## Elle yakıt dolumu

Depo kökünden `./scripts/check --fast` ile sayı, tarih, sayaç, mobil oturum ve ekran testlerini çalıştır. Telefon ve tablet akışını tek başına sınamak için `mobile` dizininde `flutter test test/refueling_flow_test.dart test/refueling_form_test.dart test/refueling_accessibility_test.dart` çalıştır. Sahte hizmet kayıp yanıt ve yinelenen dokunmaları denetler. İstasyon eşlemesini sunucu testleri doğrular.

Docker Linux çalışırken depo kökünden `dotnet test backend/AutoCompass.slnx --disable-build-servers --filter 'Category=Integration&FullyQualifiedName~Refueling'` ile PostgreSQL üzerinde geçiş, eşzamanlı kayıt, geri alma ve HTTPS sahiplik testlerini çalıştır. İki cihaz testi ayrı istemciler kullanır. Teslim kanıtı için Android önkoşullarıyla birlikte `./scripts/check` çalıştır.

## Yakıt dışı giderler

Depo kökünde `dotnet test backend/AutoCompass.slnx --disable-build-servers --filter 'FullyQualifiedName~Expense|FullyQualifiedName~Refueling'` ile iki ödeme türünün sınırlarını, PostgreSQL geçişini, ortak kilometre geçmişini, tekrar onayını ve HTTPS erişimini birlikte sına. Geçiş testi ayrı veritabanında eski şemaya bir dolum yazar ve güncellemeden sonra aynı kaydı okur.

`mobile` dizininde `flutter test test/expense_api_test.dart test/expense_controller_test.dart test/expense_flow_test.dart test/expense_form_test.dart test/expense_accessibility_test.dart` ile ağ, oturum sonu, form ve erişilebilirliği doğrula. Bağımsız QA sırasında iki boyutta hata ve yeniden deneme dahil tüm durumların görüntülerini depo dışında tut.

## Ödeme düzenleme ve silme

Depo kökünde `dotnet test backend/AutoCompass.slnx --disable-build-servers --filter FullyQualifiedName~PaymentChange` ile alan sınırlarını, geçişi, işlem bütünlüğünü, eşzamanlılık ve tekrar denetimlerini, iki HTTPS oturumunu ve yabancı hesabı sına. PostgreSQL testleri Linux Docker kullanır.

`mobile` dizininde `flutter test test/payment_change_api_test.dart test/payment_change_controller_test.dart test/payment_change_flow_test.dart test/payment_change_accessibility_test.dart` komutunu çalıştır. Mobil testler kontrollü yanıtlarla çalışır. Üç girişte de bekleyen yenilemenin eski satırları göstermediğini, başarısız yenilemede yalnız okumanın tekrarlandığını ve dönem ile kategorinin korunduğunu denetle.

360×800 ve 900×1100 boyutlarında klavyeyle alan hatasını düzelt, çakışan tutarları karşılaştır, yeniden onayla, silmeden vazgeç ve güncel sürümü sil. Bağımsız QA, her kabul kriteri için geçici kopyadaki kasıtlı bozulmayı yakalayan testi ve arayüz durumlarının görüntülerini kaydeder.

## Determinism

Kararsız testi atlama veya başarıya kadar tekrarlama. R-03 düzeltmesini art arda beş yeşil koşuyla kanıtla. Altyapı arızasında yalnız etkilenen işleri yeniden çalıştır ve nedeni yaz. Yukarıdaki sabit test ortamında süre beklemek yerine durumu doğrula.

## Birleşik işlem geçmişi

Depo kökünde `dotnet test backend/AutoCompass.slnx --disable-build-servers --filter 'FullyQualifiedName~History|FullyQualifiedName~ArchitectureTests|FullyQualifiedName~OnlyOwnerCanReadPurchase'` komutuyla tarihleri, tutarları, modül sınırlarını, PostgreSQL sırasını ve HTTPS yetkisini sına. Docker Linux gerekir.

Mobil dizininde `flutter test test/history_api_test.dart test/history_controller_test.dart test/history_flow_test.dart test/history_accessibility_test.dart` ile ağ sözleşmesini, filtre yarışını, ayrıntıdan dönüşü ve iki boyutta erişilebilirliği doğrula. Bağımsız QA her kriter için kasıtlı hata deneyini geçici kopyada yapar. Telefon ve tablet galerisine ilk hata, sonuçsuz filtre, kayıtsız araç, yenileme hatası, erişim reddi ve oturum sonunu da ekler.

## Araç karnesi

Depo kökünde `dotnet test backend/AutoCompass.slnx --disable-build-servers --filter 'FullyQualifiedName~VehicleReport|FullyQualifiedName~ArchitectureTests|FullyQualifiedName~HistoryAccessTests'` çalıştır. PostgreSQL 18 testleri önceki şemayı, aynı gün sırasını, eşzamanlı silmeyi ve dönem sınırlarını kapsar. HTTPS testleri hesap, araç ve iki oturum arasında güncellemeyi sınar.

mobile içinde `flutter test test/missing_refueling_test.dart test/vehicle_report_api_test.dart test/vehicle_report_controller_test.dart test/vehicle_report_flow_test.dart test/vehicle_report_accessibility_test.dart` çalıştır. Bağımsız QA için iki boyutta giriş, ay ve aralık, kategoriye geçiş ve dönüş, eksik dolum, dışlanan aralıklar, erişim kaybı, boş sonuç ve hata ekranlarını karşılaştır. Her kriterde geçici kopyada kasıtlı hatayı sınayıp tam profil kanıtını kullan.
