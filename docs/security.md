# Güvenlik

## Secrets

Parola, anahtar ve bağlantı sırları depo, spec, istem, sohbet, çıktı veya loglara girmez. Hata ayıklamada bile değerleri gösterme. Ortama özel güvenli yapılandırma kullan. Yerel .env Git dışında kalır, .env.example yalnız boş örnekler taşır. Veritabanı ve özel dosyaları depoda şifrele.

## Input & output

Yalnız HTTPS kullan. API sınırında tür, uzunluk, aralık, zorunlu alan, araç ilişkisi ve sürüm doğrula. Sorguları parametrele, çıktıları hedef bağlama göre kodla. Hatalarda standart Problem Details kullan. Loglarda token, kişisel belge içeriği, fotoğraf veya konuşma metni bulunmaz. İstek ve giriş denemelerini sınırla.

Dosya boyutu, türü ve gerçek içeriğini doğrula. Özel dosyaları herkese açık adresle sunma. Her okumada sahipliği denetle. Fişi cihazda işle, yetersizse ancak kullanıcı izniyle buluta gönder. Ses için de buluta aktarım izni gerekir. Mikrofon yalnız açık kullanıcı eylemiyle başlar, durdurma ve iptal görünür. Metne dönüşen sesi sil. Geçici görsel ve sesi başarı, hata ve iptalde temizle. Yalnız açıkça saklanması seçilen görseli özel arşive aktar. İzin verilmezse elle giriş sürer.

## AuthN / AuthZ

ASP.NET Core Identity ile e-posta, parola ve parola sıfırlama kullan. Kısa ömürlü JWT ve her kullanımda yenilenen refresh token kullan. Mobilde Keychain veya Android Keystore destekli güvenli depolama kullan. Çıkış ilgili cihaz oturumunu sonlandırır ve yerel hesap verilerini erişimden kaldırır.

Varsayılan ret uygula. Açıkça herkese açık kimlik uçları dışında oturum gerekir. Her korumalı istekte hesabı doğrulanmış kimlikten al, araç ve alt kaynakların sahipliğini sunucuda denetle. İstemciden gelen hesap kimliğine güvenme. Hesaplar arası erişimi negatif testlerle sına.

## Dependencies

Yeni bağımlılığın gerekçesini, lisansını, bakımını ve bilinen açıklarını incele. Sürümleri sabitle, kilit dosyalarını Git'e ekle. Kimlik, ödeme veya kişisel veri işleyen kütüphaneler için eklemeden önce insan onayı al. OCR, Türkçe konuşma ve bildirim sağlayıcılarını prototipte doğruluk, gizlilik ve maliyet üzerinden değerlendir.

## Review lens

Her bağımsız inceleme güvenliği kapsar. Hassas alanlarda docs/domain.md içindeki insan onayı ve negatif doğrulama kuralları geçerlidir.
