# Geliştirme kuralları

## Language

Görüşme, devir özeti, proje belgeleri, spec, plan, ADR, inceleme ve QA raporları Türkçedir. Arayüz Türkçedir. ANEW çekirdeği, komutlar, dosya yolları, şablon başlıkları ve protokol alanları İngilizce kalır (Status, Approved by / on, Source, Lane, Next). Dil değişirse AGENTS.md ile birlikte güncelle.

## Language & framework versions

Flutter 3.50.3 stable ve Dart 3.14.3, .NET 10 LTS (yerel SDK 10.0.405), C# 14, ASP.NET Core Web API 10, EF Core 10 ve uyumlu Npgsql sağlayıcısı, Docker üzerinde PostgreSQL 18. Proje mevcut yerel PostgreSQL 13 servisini kullanmaz.

## Naming

Kod adları, dallar ve commit mesajları İngilizcedir. C# türleri ve metotları PascalCase, yerel değişkenler camelCase, Dart türleri UpperCamelCase, üyeler lowerCamelCase, dosyalar lower_snake_case. Test adı beklenen davranışı belirtir. Dal kuralları docs/git.md içindedir.

## Error handling

REST ve JSON sözleşmesi /api/v1 altında sürümlenir. API hataları Problem Details ve sabit makine koduyla döner. İstemci kodu Türkçe, düzeltilebilir bir mesaja çevirir. Teknik ayrıntı, yığın izi, SQL ve gizli bilgiler yanıta girmez.

## Data rules

- Kimlikler UUID v7. Sistem anları UTC, alış ve işlem günleri DateOnly / date olarak tutulur. API gün biçimi YYYY-MM-DD.
- Para TL, C# decimal ve PostgreSQL numeric(18,2). Mobilde kuruş cinsinden tamsayı veya kesin ondalık kullan. Para double üzerinden geçmez.
- Litre numeric(12,3), birim fiyat numeric(12,4), kilometre tam sayı. Hesap ortasında yuvarlama yapma. Sonuç hassasiyeti ve eşit uzaklıktaki değerlerin yuvarlama yönü ilgili hesap spec'inde örneklerle belirlenir.
- Türkçe gösterim ile API veri biçimini ayır. Örneğin 1.250,50 TL tam olarak 125050 kuruştur.

## Known traps

ASP.NET Core `UseStatusCodePages` gövdesi boş hata yanıtlarını biçimlendirir. İstisnaları yakalamaz. Hesap uçlarında yanıt başlamadan oluşan istisnaları ayrı yakala ve güvenli durum koduna dönüştür. İstemciye istisna ayrıntısı veya yığın izi gönderme.

Kaynak: kurulum görüşmesi ve v1.4. Para ve tarih dönüşümünde yukarıdaki kuralları sınır değerlerle test et. Tekrarlanan isteği taslak kimliği ve tekil kısıtla, eşzamanlı yazmayı sürüm denetimiyle koru. OCR ve ses taslağı otomatik kaydetmez. Geçici dosyaları hata dahil her çıkışta temizle. Dar telefon ve geniş tablet düzenlerinde taşma testi çalıştır.

Dart jsonDecode aynı anahtarı tekrar gördüğünde önceki değeri ezer. Tek alanlı yanıtı doğrularken ayrıştırma sırasında alan sayısını denetle. Kaynak: 0001, M-1.

## Enforced by tooling

C# nullable ve uyarıların hata sayılması, Dart biçim kontrolü ve statik analiz scripts/check içinde zorunludur. İş modülleri eklendiğinde yasak bağımlılıklar mimari testlerle korunacak.
