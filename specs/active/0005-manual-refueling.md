# Spec 0005 — Elle yakıt dolumu kaydetme

- Status: In progress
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

- [ ] AC-1 — Oturum açmış kullanıcı seçili aracın dolumlarını açınca önce yükleme durumunu görür. Kayıt yoksa boş liste ve ekleme eylemi görünür. Liste alınamazsa boş liste yerine açıklama ve yeniden deneme sunulur. Yenileme hatası mevcut satırları silmez.
- [ ] AC-2 — Clio için 16.12.2026, benzin, 25 L ve 1.250,00 TL girildiğinde araç, tarih, yakıt, litre ve tutar onaydan önce görünür. İsteğe bağlı alanlar boşken tek onayla bir ödeme ve bir dolum oluşur. Ayrıntıda depo durumu bilinmiyor, kilometre boş kalır. Onaysız vazgeçme kayıt oluşturmaz.
- [ ] AC-3 — Dört zorunlu alan ayrı ayrı boş bırakıldığında, yakıt türü yalnız boşluk olduğunda, litre veya tutar sıfır ya da negatif olduğunda ilgili hata gösterilir. Alış günü ve Türkiye'de bugün kabul edilir. Alıştan bir gün önce, yarın, geçersiz tarih, sıfır veya negatif birim fiyat ve fazla ondalık basamak kaydı engeller. 0,001 L ve 0,01 TL kabul edilir. Hatalı alan düzeltildiğinde eski uyarı kalkar.
- [ ] AC-4 — Alış kilometresi 48.000 olan araçta önceki günün son sayacı 48.200 ve sonraki günün ilk sayacı 48.500 ise araya 48.200 veya 48.500 girilebilir. 48.199, 48.501, negatif ve kesirli kilometre reddedilir. En son güne sırasıyla 48.700, 48.600 ve 48.700 km girilirse üçü de kabul edilir ve güncel sayaç 48.700 kalır. Kilometresiz veya daha eski tarihli dolum güncel sayacı ya da alış kilometresini değiştirmez.
- [ ] AC-5 — İstasyon, kilometre, birim fiyat ve depo durumu ayrıntıda korunur. Tam ve kısmi dolum ayırt edilir. 1 L × 50,0050 TL/L için 50,01 TL hesaplanır. Ödenen 50,01 TL ise fark uyarısı çıkmaz. Ödenen 50,00 TL ise iki tutar gösterilir ve tek onayla yalnız 50,00 TL kaydedilir. Yeniden açılışta en yeni tarih üsttedir.
- [ ] AC-6 — Araç, gün, litre ve tutar aynıysa “İNCİ  PETROL” ile “inci petrol” eşleşir. İki istasyon da boşsa önceki dolum yine gösterilir. Yalnız biri boşsa veya araç farklıysa uyarı çıkmaz. Uyarıyı kapatmak veya önceki kaydı açmak kayıt sayısını artırmaz. Ayrı alım onayı tam bir yeni kayıt ekler.
- [ ] AC-7 — Kayıt sürerken ilerleme görünür. Art arda dokunma, eşzamanlı gönderim ve kayıt tamamlandıktan sonra yanıtın kaybolması aynı taslaktan ikinci ödeme oluşturmaz. Hata sonrası tüm girişler korunur. Yeniden deneme mevcut sonucu gösterir. Yarım kalan kayıtta tek başına ödeme veya dolum bulunmaz.
- [ ] AC-8 — Telefonda Clio taslağı açıkken tablette Egea seçilirse taslak Clio'ya bağlı kalır. Telefonda kaydedilen 1.250,00 TL tablette Clio listesi yenilendiğinde bir kez görünür. Egea listesi ve her cihazın seçimi değişmez.
- [ ] AC-9 — Oturumsuz ve başka hesaba ait araç için listeleme, ayrıntı okuma ve kayıt reddedilir. Önceki kayıt uyarısı da başka hesaptan bilgi göstermez. Oturum sona erdiğinde veya hesap değiştiğinde açık taslak, liste ve gecikmiş yanıt yeni kullanıcıya görünmez.
- [ ] AC-10 — Telefon ve tablette klavyeyle dolum ekleme, olası tekrar uyarısından dönüş ve ayrıntı açma tamamlanır. Ekran okuyucu araç adını, alanları, tutarı, hataları ve eylemleri sırayla adlandırır. Dar ekranda açıklamalar kesilmez. Normal metin kontrastı en az 4,5:1 olur.

## Definition of Done

- [ ] Her kabul kriteri bağımsız kanıta ve kasıtlı hatayı yakalayan teste bağlandı.
- [ ] `scripts/check` tam profilde başarılı.
- [ ] Bağımsız inceleme ve insan değerlendirmesi tamamlandı. Düzeltmeler yeniden incelendi ve ertelenen bulgular kaydedildi.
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
