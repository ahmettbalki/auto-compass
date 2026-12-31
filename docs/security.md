# Güvenlik

## Secrets

Parola, anahtar ve bağlantı sırları depo, spec, istem, sohbet, çıktı veya loglara girmez. Hata ayıklamada bile değerleri gösterme. Ortama özel güvenli yapılandırma kullan. Yerel .env Git dışında kalır, .env.example yalnız boş örnekler taşır. Veritabanı ve özel dosyaları depoda şifrele.

## Input & output

Yalnız HTTPS kullan. API sınırında tür, uzunluk, aralık, zorunlu alan, araç ilişkisi ve sürüm doğrula. Sorguları parametrele, çıktıları hedef bağlama göre kodla. Hatalarda standart Problem Details kullan. Loglarda token, kişisel belge içeriği, fotoğraf veya konuşma metni bulunmaz. İstek ve giriş denemelerini sınırla.

Dosya boyutu, türü ve gerçek içeriğini doğrula. Özel dosyaları herkese açık adresle sunma. Her okumada sahipliği denetle. Fişi cihazda işle, yetersizse ancak kullanıcı izniyle buluta gönder. Ses için de buluta aktarım izni gerekir. Mikrofon yalnız açık kullanıcı eylemiyle başlar, durdurma ve iptal görünür. Metne dönüşen sesi sil. Geçici görsel ve sesi başarı, hata ve iptalde temizle. Yalnız açıkça saklanması seçilen görseli özel arşive aktar. İzin verilmezse elle giriş sürer.

## AuthN / AuthZ

ASP.NET Core Identity ile e-posta, parola ve parola sıfırlama kullan. Kısa ömürlü JWT ve her kullanımda yenilenen refresh token kullan. Mobilde Keychain veya Android Keystore destekli güvenli depolama kullan. Çıkış ilgili cihaz oturumunu sonlandırır ve yerel hesap verilerini erişimden kaldırır.

Varsayılan ret uygula. Açıkça herkese açık kimlik uçları dışında oturum gerekir. Her korumalı istekte hesabı doğrulanmış kimlikten al, araç ve alt kaynakların sahipliğini sunucuda denetle. İstemciden gelen hesap kimliğine güvenme. Hesaplar arası erişimi negatif testlerle sına.

## Ödeme değişikliklerinde erişim ve saklama

Oturumdaki hesap, araç ve ödeme birlikte doğrulanır. Yabancı araçla yanlış ödeme eşleşmesi aynı ayrıntısız 404 yanıtını verir. Güncel ödeme değerleri yalnızca sahibine sürüm çakışmasında gösterilir. Silinme bilgisi yalnızca doğru hesap, araç ve ödeme için saklanan silme kaydıyla doğrulanır. Yanıtlar `Cache-Control: no-store` taşır.

`PaymentChanges` hesap, istek, araç ve ödeme kimliklerini, silme işaretini ve isteğin SHA-256 özetini saklar. Eski form, tutar, işletme, istasyon veya açıklama bu tabloya yazılmaz. Kullanılmış taslağın kimliği tekrar oluşturmayı engeller. Benzer ödeme onayı Data Protection ile korunur ve hesap, araç, düzenleme girdisi, güncel ve eşleşen kayıtların kimlikleri, değerleri ve sürümlerine bağlıdır.

Çıkış, hesap değişimi veya erişim reddi açık formu, karşılaştırmayı ve bekleyen isteği temizler. Gecikmiş yanıt yeni oturumda gösterilmez. İstek gövdesini, oturum ve onay belirteçlerini günlüklerde veya kalıcı mobil depoda tutma.

## Dependencies

Yeni bağımlılığın gerekçesini, lisansını, bakımını ve bilinen açıklarını incele. Sürümleri sabitle, kilit dosyalarını Git'e ekle. Kimlik, ödeme veya kişisel veri işleyen kütüphaneler için eklemeden önce insan onayı al. OCR, Türkçe konuşma ve bildirim sağlayıcılarını prototipte doğruluk, gizlilik ve maliyet üzerinden değerlendir.

## Review lens

Her bağımsız inceleme güvenliği kapsar. Hassas alanlarda docs/domain.md içindeki insan onayı ve negatif doğrulama kuralları geçerlidir.

## Araç karnesi erişimi

Karne isteğinde hesap oturumdan alınır. Araç kimliği, dönem ve kategori sınırları sunucuda doğrulanır. Kimlik doğrulanamadığında 401, yabancı veya bulunamayan araç için ayrıntısız 404 döner. Yanıt yalnızca özetleri taşır. Önceki aya ait dolum geçmişi ve istasyon bilgileri istemciye aktarılmaz.

HTTPS isteği yönlendirme izlemez. Oturum değişikliği ve ret, önceki karneyi ve filtreleri temizler. Gecikmiş başarı eski seçimi geri getiremez. Aynı seçimde geçici bağlantı hatası olursa son başarı yalnızca bellekte ve uyarıyla gösterilir.
