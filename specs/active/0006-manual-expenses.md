# Spec 0006 — Yakıt dışı araç giderlerini elle kaydetme

- Status: In progress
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

- [ ] AC-1 — Clio giderleri açıldığında yükleme görünür. Kayıt yoksa boş liste ve ekleme eylemi sunulur. İlk yükleme hatasında boş liste yerine açıklama ve yeniden deneme görünür. Yenileme hatasında mevcut satırlar korunur. Başarılı deneme güncel listeyi gösterir.
- [ ] AC-2 — 01.12.2026'da alınan Clio için 10.12.2026 tarihli 2.400,00 TL bakım gideri, isteğe bağlı alanlar boşken araç, kategori, tarih ve tutarla onaya gelir. Vazgeçince sıfır, tek onayla bir ödeme oluşur. Başarı mesajından sonra ayrıntıda kilometre, işletme ve açıklama girilmemiş görünür.
- [ ] AC-3 — Sekiz gider kategorisinin her biri kaydedilebilir. Tanımsız kategori reddedilir. Yakıt seçimi dolum formunu açar. Bir dolum ve farklı günlere ait iki gider kaydedilince yeniden açılan gider listesinde yalnız iki gider, yeni tarih üstte görünür. Dolum listesinde yalnız dolum kalır.
- [ ] AC-4 — Her zorunlu alan ayrı ayrı boşken, tarih geçersizken, alıştan bir gün önce veya Türkiye'de yarınken, tutar sıfır, negatif, 0,001 TL veya 10.000.000.000.000.000,00 TL iken kayıt engellenir. Düzeltince ilgili hata kalkar. Alış günü, bugün, 0,01 TL ve üst sınır kabul edilir. 1.250,50 TL yeniden açıldığında aynen görünür. İşletme adında 120, açıklamada 500 karakter eksiksiz kaydedilir. 121 ve 501 karakter ayrı ayrı alan hatası verir ve kaydı engeller.
- [ ] AC-5 — Alış sayacı 48.000, önceki dolum 48.200 ve sonraki gider 48.500 iken araya 48.200 veya 48.500 girilebilir. 48.199, 48.501, negatif ve kesirli değerler reddedilir. Giderin belirlediği sınırı ihlal eden dolum da reddedilir. Son gün 48.700 ve ardından 48.600 girilince iki listede güncel sayaç 48.700 kalır. Kilometresiz ve eski kayıtlar alış ve güncel sayaçları değiştirmez.
- [ ] AC-6 — Aynı araç, gün, kategori ve tutarda işletme veya açıklama farklı olsa bile önceki gider gösterilir. Dört eşleşme alanından biri değişince başka eşleşme yoksa uyarı kalkar. İnceleme ve vazgeçme sayıyı değiştirmez. Ayrı ödeme onayı bir kayıt ekler. Üçüncü eşleşen taslakta önceki iki giderden en son kaydedilenin işletmesi ve açıklaması gösterilir. Eşzamanlı iki farklı taslakta ikinci eşleşen ödeme açık ayrı ödeme onayı olmadan oluşmaz.
- [ ] AC-7 — Kayıt sürerken ilerleme görünür. Çift dokunma, eşzamanlı gönderim ve yanıt kaybı sonrası yeniden deneme tek ödeme üretir. Bağlantı hatasında kilometre, işletme ve açıklama dahil girişler korunur. Tekrar aynı ayrıntıyı açar. Yarım kalan yazımda ödeme veya gider kalmaz. Kesin sayaç reddinden sonra düzeltme ve yeniden onay mümkündür.
- [ ] AC-8 — Telefonda Clio taslağı açıkken tablette Egea seçilirse telefondaki araç değişmez. Clio'ya kaydedilen 2.400,00 TL, 48.500 km, Örnek Servis ve “Yağ değişimi” bilgileri tablette Clio yenilendiğinde tek kayıtta eksiksiz görünür. Egea giderleri ve cihazların kendi seçimleri korunur.
- [ ] AC-9 — Oturumsuz veya yabancı hesapla liste, ayrıntı, tekrar kontrolü ve kayıt reddedilir. Başka hesaba ait araç veya gider bilgisi gösterilmez. Oturum sona erdiğinde veya hesap değiştiğinde liste, taslak, ayrıntı ve gecikmiş yanıt görünmez.
- [ ] AC-10 — Telefon ve tablette klavyeyle gider eklenir, tekrar uyarısından önceki kayda gidilip dönülür ve ayrıntı açılır. Ekran okuyucu araç, alanlar, tutar, hatalar ve eylemleri görsel sırada adlandırır. Dar ekranda açıklamalar kesilmez. Normal metin kontrastı en az 4,5:1 olur.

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
