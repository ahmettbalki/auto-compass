# Araç Karnesi

Kaynak: Araç Karnesi Alan Tanım Dokümanı v1.4 ve kurulum görüşmesi. Araç sahibi, kullanım giderlerini ve alış dahil toplam ödemeyi ayrı görür.

## Ubiquitous language

| Terim | Kod karşılığı | Anlamı |
|---|---|---|
| Hesap / garaj | Account / Garage | Tek sahibin araçları ve cihaz tercihleri |
| Araç kartı | VehicleProfile | Marka, model, yıl, motor, yakıt, vites ve isteğe bağlı plaka |
| Alış kaydı | PurchaseRecord | Alış tarihi, bedeli (PurchasePrice), ilk kilometre (OdometerAtPurchase), donanım, renk, durum, ekspertiz ve fotoğraflar |
| İşlem taslağı | TransactionDraft | Alan değerleri, kaynakları, belirsizlikler, durum ve varsa sonuç işlem kimliği |
| Dolum | Refueling | Yakıt türü, litre, tutar, varsa birim fiyat (UnitPrice), istasyon, kilometre ve depo durumu |
| Tam / kısmi dolum | FullTank / PartialFill | Depo doldu / dolmadı. Bilinmiyor ayrı bir durumdur. |
| Diğer gider | Expense | Bakım, onarım, lastik, sigorta, vergi, muayene, otopark veya geçiş ödemesi |
| Fiş tarama | ReceiptScanning | Yakıt fişinden (FuelReceipt) taslağa aktarım |
| İşlem geçmişi | TransactionHistory | Kaydedilen ödemeler, en yeni önce |
| Araç karnesi | VehicleReport | Kullanım giderleri (RunningCosts), litre ve hesaplanabilen yakıt tüketimi (FuelConsumption) |
| Aylık tahmin | MonthlyForecast | Araç ve hedef ay için kategori dağılımı, planlı ödemeler ve bildirim anındaki değer |

## Business rules

- BR-1. E-posta ve parolayla aynı hesaba telefon ve tabletten eşzamanlı girilebilir. Araç yoksa ilk kart, varsa garaj açılır. Seçim cihaza özeldir. Açık taslak başka cihazın seçimiyle araç değiştirmez.
- BR-2. Araç eklerken marka, model, model yılı, yakıt türü, alış tarihi, bedeli ve kilometresi gerekir. Araç başına tek alış kaydı vardır. Güncel kilometre en son tarihli geçerli sayaçtır. Tarih sırasındaki komşularla tutarsız değer düzeltilmelidir.
- BR-3. Elle, fotoğrafla ve sesle giriş aynı taslağı besler. İzin veya tanıma yoksa elle giriş sürer. Çelişen değerleri yan yana göster. Zorunlu eksikleri ve belirsizlikleri çözmeden kaydetme. Tutar görüldükten sonra tek kullanıcı onayı gerekir.
- BR-4. Dolumda tarih, pozitif litre ve tutar, yakıt türü gerekir. Diğer giderde kategori, ödeme tarihi ve pozitif tutar gerekir. Yakıt seçimi dolum açar. Kilometre isteğe bağlıdır. Belge eklemek ödeme oluşturmaz.
- BR-5. Karışık fişte sadece yakıt satırını al. Farkı ve nedenini göster, ayrışmıyorsa tutarı sor. Aynı araç, tarih, istasyon, litre ve tutarda önceki kaydı göster. Uyarıyı kapatmak toplamı değiştirmez. Ayrı alım açıkça doğrulanmalıdır.
- BR-6. Ay, tarih aralığı veya alıştan bugüne filtrele. Kullanım gideri dolum ve diğer ödemelerin toplamıdır. Alış bedelini yalnızca alıştan bugüne ayrı göster ve bir kez ekle. Kategoriden işlemlere geçilir. Düzeltme aynı kaydı değiştirir, onaylı silme toplamdan çıkarır. Garaj aynı dönemin kullanım giderlerini toplar.
- BR-7. Araç başına iki geçerli tam depo kilometresi ve pozitif mesafe gerekir. İlk dolum hariç, ara kısmi dolumlar ve son dolum dahil litre toplamını 100 ile çarpıp km farkına böl. Eksik dolum bildirilmişse sonuç verme. Yetersiz veride “Sonraki tam depoda hesaplanacak” göster.
- BR-8. Çevrimiçi değişiklikler yenilemede diğer cihazlarda görünür. Sürüm çakışmasında iki sürümü göster ve seçimi kullanıcıya bırak. Çıkışta o cihazda hesap verileri görünmez.
- BR-9. Gelecek ay için yakıt ve düzenli giderlerin son üç tam aylık ortalamasına sadece vadesi gelen bilinen ödemeleri bir kez ekle. Alış ve tek seferlik giderleri ortalamadan çıkar. Bir veya iki tam ay varsa sayıyı belirt. Yoksa yalnız bilinenleri göster. Tutarı bilinmeyen bakımı uyarıyla dışla.
- BR-10. Ayın son akşamı, ayarlanabilir saatte, seçili her cihaza araç başına bir bildirim gönder. Kapatılabilir. Bildirimden kullanılan aylara, kategorilere ve planlı ödemelere ulaşılır. Bildirim anındaki tahmini sakla ve ay sonunda gerçekleşen farkı kalemleriyle göster.
- BR-11. Fişi önce cihazda oku. Yetersizse izinle buluta gönder. Görsel ve sesin yaşam döngüsü için docs/security.md geçerlidir.

## Diğer giderler

İşletme adı en çok 120, açıklama 500 görünür karakter içerir. Aynı aracın aynı gün, kategori ve tutardaki giderleri olası tekrardır. İşletme, açıklama ve kilometre farklı olsa da en son kaydedilen eşleşme gösterilir. İnceleme veya vazgeçme ödeme oluşturmaz. Ayrı ödeme için açık onay gerekir.

Dolum ve gider listeleri ayrıdır. Kilometre denetimi her ikisini kapsar. Önceki sayaç gününün en yüksek ve sonraki sayaç gününün en düşük değerleri dahil sınırdır. Aynı günün en büyük değeri gün sonu sayacıdır. Kilometresi olmayan işlemler sayacı değiştirmez.

## Birleşik işlem geçmişi

Seçili araçta varsayılan dönem Türkiye'de geçerli ay, kategori Tümü'dür. Aylar alış ayından başlar. Özel aralığın iki günü de dahildir ve aynı gün seçilebilir. İşlemler ödeme gününe, eşitlikte kayıt sırasına göre yeniden eskiye dizilir. Henüz ödemesi olmayan araçla seçime uyan ödemesi olmayan araç farklı mesajlar gösterir.

Kullanım gideri yalnızca dönem ve kategoriyle eşleşen kayıtların ödenen tutarlarını içerir. Alıştan bugüne seçeneğinde alış bedeli ayrıca gösterilir ve bir kez eklenir. Tümü için “Genel toplam”, tek kategori için örneğin “Bakım ve alış bedeli” etiketi kullanılır. Aynı günleri özel aralıkla seçmek alış bedelini eklemez.

## Ödemeyi düzeltme ve silme

İşlem geçmişi, Dolumlar ve Giderler listelerinden açılan ayrıntıda **Düzenle** ve **Sil** bulunur. Düzeltme aracın, işlem türünün ve ilk kayıt sırasının değişmesine yol açmaz. Bakım gideri Onarım olarak düzeltilebilir. Gider doluma dönüştürülemez. Alış kaydı bu işlemlerin dışındadır.

Yeni tarihi ve kilometreyi denetlerken eski ödemeyi sayaçlardan çıkar. Önceki sayaç yoksa alt sınır alış kilometresidir. Aynı kaydı benzer ödeme aramasından da çıkar. Başka bir ödeme eşleşirse kullanıcı ayrı ödeme olduğunu onayladığında yalnızca düzenlediği kayıt değişir. Dolumda hesaplanan tutar farklıysa farkı göster ve ödenen tutarı kullan.

Silmeden önce araç, tarih, kategori, tutar ve geri alınamazlık uyarısı gösterilir. Başka cihazdaki düzeltme önceki onayı geçersiz kılar. Kullanıcı güncel kaydı kabul edebilir veya kendi değişikliğini tekrar kontrol edip onaylayabilir. Silme için güncel kayıt ayrıca incelenip yeniden onaylanır.

Düzeltme veya silme kesinleştiğinde aynı araç, dönem ve kategoriyle listeyi yeniden oku. Başka cihazda silinen kaydı da listeden çıkar. Son sayaç kalktığında kalan en güncel sayaç, hiç sayaç yoksa alış kilometresi geçerlidir. Son ödeme silindiğinde kullanım gideri sıfır olur. Alıştan bugüne genel toplam alış bedelidir.

## Key domain invariants

Hesap sınırı aşılamaz. Sonraki işlemler alış kaydını değiştirmez. Taslak toplama girmez. Bir taslak en fazla bir işlem üretir. Tekil kısıtla korunan işlem ve ona ait dolum veya gider ayrıntısı birlikte yazılır. Tekrar aynı sonucu döndürür. Ayrıntı için ek ödeme oluşmaz.

## Sensitive areas
<!-- Sensitive areas: every gate stays the human's -->

Kimlik doğrulama ve yetkilendirme, kişisel veriler ve belgeler, finansal hesaplamalar, cihazlar arası eşitleme. İlgili spec içinde Sensitive area: alanını doldur. Lite dahil netleştirme ve tüm kapılarda insan karar verir. Yalnız belge düzeltmeleri dışında her tur yeniden incelenir. QA her kriter için kasıtlı bir bozulmanın testi kırdığını gösterir.

## Araç karnesi

Garajda seçilen aracın karnesi içinde bulunulan ayla açılır. BR-6 dönem sınırları işlem geçmişiyle aynıdır. Alınan litre, yakıt ödemeleri ve kategori toplamları yalnızca seçilen tarihlerden gelir. Kategoriye dokununca aynı araç ve dönemle işlem geçmişi açılır. Dönüşte karne yenilenir.

BR-7 için dolumları tarih ve ilk kayıt sırasıyla izle. İki kilometreli tam depo arasında, ilk dolumu dışarıda tutup ara dolumları ve son dolumu say. Kısmi dolumun kilometresi gerekmiyor. Yalnızca kapanış günü seçilen dönemdeki geçerli aralıkları kullan. Örneğin 30 Kasım başlangıcından sonra 1 Aralıkta 10 L ve 4 Aralıkta 25 L ile 500 km gidilirse, yalnız 4 Aralık seçildiğinde alınan 25 L, hesapta kullanılan 35 L ve tüketim 7,0 L/100 km olur.

“Önceki kayıttan beri kaydetmediğim dolum var” işareti kendisine ulaşan aralığı dışlar. Durumu bilinmeyen depo, kilometresi eksik tam depo, farklı yakıt türleri veya artmayan kilometre de aralığı geçersiz kılar. Geçersiz aralığın sonundaki kilometreli tam depo bir sonraki aralığı başlatabilir. Ödeme ve alınan litre değişmez. Geçersizliğin nedenini göster. Geçerli aralık yoksa “Sonraki tam depoda hesaplanacak” yaz.

Geçerli litre toplamının 100 katını geçerli mesafe toplamına böl. Yalnızca nihai sonucu tek ondalığa, tam yarımda yukarı yuvarla. 400 km için 25 L sonucu 6,3 L/100 km olur.
