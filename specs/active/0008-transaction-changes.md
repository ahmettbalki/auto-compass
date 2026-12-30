# Spec 0008 — İşlem düzenleme ve silme

- Status: In progress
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

- [ ] AC-1 — 1.250,50 TL dolum ve 2.400,00 TL bakım bulunan ayda bakım 2.100,00 TL yapılınca aynı iki kayıt ve 3.350,50 TL görünür. 850.000,00 TL alışla genel toplam 853.350,50 TL olur. Eşit tarihli kayıtların ilk sırası korunur. Diğer cihaz yenilemede aynı tutarları görür.
- [ ] AC-2 — Dolumun mevcut alanlarıyla açılan formda 25,000 L ve 50,0000 TL birim fiyat için 1.250,00 TL hesaplanır. 1.250,50 TL ödeme ile fark gösterilir. İstasyon temizlenip onaylanınca ayrıntıda istasyon yoktur ve ödeme 1.250,50 TL kalır. Başka araç veya gider türü seçilemez. Vazgeçme değişiklik yapmaz.
- [ ] AC-3 — Aralık ve Bakım seçiliyken tek eşleşme Kasım ve Onarım olarak düzeltilirse filtreler korunur, eşleşme yok mesajı ve 0,00 TL görünür. Kasım ve Onarım seçildiğinde aynı ödeme bir kez görünür. İlgili gider listesi yenilendiğinde eski kategori ve tarih görünmez.
- [ ] AC-4 — Alış günü 15.11.2026, Türkiye'de bugün 30.12.2026 iken iki sınır kabul edilir. 14.11 ve 31.12 tarihleri, sıfır litre, sıfır tutar veya 1,001 TL alan hatası verir. Kendi kaydı tekrar uyarısı üretmez. Başka ödeme ile eşleşmede vazgeçme iki kaydı korur, ayrı ödeme onayı üçüncü kayıt oluşturmaz.
- [ ] AC-5 — 10 Aralık'ta 48.000 ve 16 Aralık'ta 48.500 km arasında kalan diğer türdeki bir kayda 47.999 veya 48.501 girilemez. İki sınır kabul edilir. Tarih değişince yeni komşular esas alınır. Aynı günün en yüksek sayacı silinince o günün kalan en yükseği, tüm işlem sayaçları temizlenince alış kilometresi iki listede de görünür.
- [ ] AC-6 — Son ödeme silinirken araç, tarih, kategori, tutar ve geri alınamayacağı okunur. İptal ve geri dönüşte kayıt aynıdır. Onaydan sonra ayrıntı alınamaz, geçmiş boş ve kullanım gideri 0,00 TL olur. Alıştan bugüne genel toplam yalnız alış bedelidir. Yenileme ve eski oluşturma isteğinin tekrarı kaydı geri getirmez.
- [ ] AC-7 — Düzenleme ve silmede yanıt beklenirken ikinci dokunuş yeni işlem başlatmaz. Yanıt kaybolunca belirsizlik ve yeniden deneme gösterilir. Tekrarda düzeltme veya silme bir kez yansır. Kesin reddedilen değişiklik listeyi ve toplamı etkilemez.
- [ ] AC-8 — Telefon 2.400 TL bakımı açık tutarken tablet 2.100 TL kaydederse telefonun 2.200 TL önerisi güncel tutarla birlikte gösterilir. Günceli seçince 2.100 TL kalır. Kendi değerini yeniden onaylayınca arada değişiklik yoksa 2.200 TL olur. Eski silme onayı güncel kaydı kaldıramaz. Tablette silinmiş ödeme telefonda düzenlenmek veya silinmek istendiğinde silindiği bildirilir, eski form kapanır ve gelinen liste yenilenir. Ödeme geri gelmez.
- [ ] AC-9 — Oturumsuz, yabancı hesapla veya aynı hesabın başka aracı üzerinden düzenleme ve silme reddedilir. Kayıt bilgileri sızmaz, sahibin toplamı değişmez. Çıkış, hesap değişimi veya erişim reddi sonrasında açık değerler ve geciken yanıtlar görünmez.
- [ ] AC-10 — İşlem geçmişi, Dolumlar ve Giderler ayrıntılarında Düzenle ve Sil bulunur. Her girişten kendi listesine dönülür. Telefon ve tablette klavyeyle ayrıntıdan düzenleme, hata düzeltme, sürüm seçme, silmeden vazgeçme ve silmeyi onaylama tamamlanır. Türkçe araç, alan, hata, iki sürümün tutarları ve silme uyarısı görsel sırada okunur. Tutarlar kesilmez ve normal metinde kontrast en az 4,5:1 olur.

## Definition of Done

- [ ] Her kabul kriteri bağımsız kanıta ve kasıtlı hatayı yakalayan teste bağlandı.
- [ ] `scripts/check` tam profilde başarılı.
- [ ] Bağımsız inceleme ve insan değerlendirmesi tamamlandı. Gerçek bulgular giderildi, reddedilenler gerekçelendirildi ve ertelenenler kaydedildi.
- [ ] İlgili belgeler ve karar kayıtları güncellendi.
- [ ] Spec `specs/done/` altına taşındı.

## Scorecard (fill at ship)

| Metric | Value |
|---|---|
| Spec revisions | |
| Fix rounds | |
| Review findings: real / noise / deferred | |
| Regressions introduced | |
| Bugs escaped to production | |
