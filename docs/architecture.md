# Araç Karnesi mimarisi

## System overview

Flutter telefon ve tablet istemcisi özellik bazlı katmanlara ayrılır. ASP.NET Core tek dağıtılan modüler monolittir. Bu seçim ilk sürümün işletimini basit tutarken iş kurallarını sunucuda toplar. Yalnızca sunucu PostgreSQL bağlantısı açar.

## Modules / components and ownership

| Modül | Sorumluluk ve sahip olduğu veri |
|---|---|
| Identity | Hesap, kimlik doğrulama, oturum, cihaz bağlantısı ve erişim politikası |
| Garage | Araç, sahiplik ve alış kaydı |
| Transactions | Taslak, işlem, dolum, kategori ve tekrarlı istek denetimi |
| Reports | Geçmişten türetilen özet ve tüketim, ödeme kopyası tutmaz |
| Forecasting | Düzenli gider tahmini, planlı ödeme ve aylık tahmin kaydı |
| Notifications | Araç ve cihaz tercihleri, teslim durumu |
| Media | Belge, geçici içerik, OCR ve konuşma adaptörleri |
| Sync | Eşitleme koordinasyonu ve çakışma bilgisi, asıl kayıtlar kendi modülünde kalır |

## Communication rules

Flutter her özellikte görünüm, uygulama mantığı ve veri erişimini ayırır. Görünüm veri adaptörünü doğrudan çağırmaz. Sunucuya yalnız HTTPS üzerinden erişilir. Cihazdaki giriş araçları taslak alanları sağlar. Yetki ve iş doğrulaması API'de yeniden yapılır.

Anlık yanıt gerektiren okumalar ve komutlar modülün açık arayüzünden geçer. Örneğin Transactions, Garage üzerinden sahipliği doğrular. Reports, Transactions üzerinden veri okur. Başarılı kayıt sonrası bağımsız işler olaylarla tetiklenir. .NET zamanlanmış görevi tahmini kaydeder, Notifications kayıt sonrası bildirimi iletir. Sync, kayıt sahibinin sürüm denetimini atlayamaz. Dış sağlayıcılar adaptör arkasında kalır.

## Forbidden dependencies

Hesap işlemlerinin giriş noktası IdentityModule'dür. IdentityDbContext hesap, doğrulama ve cihaz oturumlarını yönetir. Posta işçisi kısa süreli şifreli teslim içeriğini işler. API her korumalı istekte imzalı kimlikteki hesap ve oturumu birlikte doğrular. Yenileme, kullanıcı etkinliğinden ayrıdır. Android'de erişim belirteci bellekte kalır. Çevrimdışı çıkıştan sonra güvenli depoda yalnız ilgili oturumu kapatabilen iptal bilgisi bekler.

Garaj işlemlerinin giriş noktası GarageModule'dür. GarageDbContext araç ile tek alış kaydını yönetir; IdentityDbContext'e veya Identity iç tiplerine erişmez. Her garaj isteğinde mevcut kimlik katmanı oturumu doğrular, Garage ise sahipliği doğrulanmış hesap kimliğinden sınar. Araç ve alış kaydı tek veritabanı işleminde oluşur. Hesap başına tekrar kimliği ve araç başına tek alış kaydı veritabanı kısıtlarıyla korunur. Cihazın seçili araç tercihi istemcide, hesap kimliğiyle ayrılmış güvenli depoda tutulur.

ArchUnitNET ile döngüleri, başka modülün iç tiplerine, veri erişim sınıflarına ve sağlayıcı SDK'larına bağımlılığı yasakla. Başka modülün tablolarına doğrudan SQL veya ORM erişimini entegrasyon testleri ve incelemeyle denetle. İstemciye veritabanı sürücüsü veya bağlantı bilgisi koyma.

## Yakıt dolumu ve diğer giderler

Transactions her listeleme, ayrıntı, ön kontrol ve kayıt isteğinde oturumdaki hesap ile araç kimliğini Garage modülünün `IVehiclePurchaseReader` sözleşmesine iletir. Garage yalnız sahibine alış günü, alış kilometresi ve alış bedelini verir. Başka hesaba ait araç ile bulunmayan araç aynı 404 yanıtını üretir.

Açık taslak mobil oturuma ve araca bağlıdır. Ön kontrol ödeme oluşturmaz. Onayda PostgreSQL işlem kilitleri önce taslak, ardından araç için alınır. Sunucu aynı hesapta daha önce kaydedilmiş taslağı, sayaç sınırlarını ve son benzer dolumu denetler. Taslak, ödeme ve dolum birlikte yazılır. Yanıt kaybında aynı kimlik ve içerikle yapılan istek önceki sonucu döndürür. İçerik değişmişse sunucu `draft_conflict` döndürür.

Diğer giderler de aynı sahiplik ve kilit sırasını kullanır. PaymentHistory, türden bağımsız olarak taslağın önceki sonucunu ve aracın sayaçlarını okur. Liste, ayrıntı ve tekrar aramaları ise yalnız ilgili türü kapsar. Her ödeme tek bir dolum veya gider ayrıntısıyla birlikte kaydedilir. Giderin PaymentId alanı aynı zamanda birincil anahtarıdır.

ExpenseService eşleşen giderleri ödeme sıra numarasına göre sıralar. Ayrı ödeme onayı hesaba, araca, taslak dahil tüm girdiye ve en son eşleşen ödemeye bağlıdır. Gider onayları dolumdan farklı bir Data Protection amacı kullanır. Eşleşme değişirse kullanıcı yeni kaydı görüp yeniden karar verir.

## Birleşik işlem geçmişi

Reports, Transactions modülünün ITransactionHistoryReader sözleşmesini kullanır. Okuyucu önce Garage üzerinden sahipliği doğrular. Ödeme satırları ve araçta ödeme bulunup bulunmadığı aynı PostgreSQL görünümünden okunur. Reports bu satırlardan kullanım giderini ve yalnız alıştan bugüne seçildiğinde alış dahil tutarı üretir. Ayrıntılar mevcut araç kapsamlı dolum ve gider uçlarından alınır.

Mobil istemci sonuçları oturuma, araca ve son isteğe bağlar. Yeni seçime geçerken eski sonucu gizler. Aynı seçimin geçici yenileme hatasında önceki satırları ve toplamı birlikte korur. Erişim kaybında hepsini temizler.

## Ödeme değişiklikleri

`PaymentChanges` geçişi mevcut ödemeleri sürüm 1 ile başlatır. `PaymentChangeService` ön kontrolde yazmaz. Onayda istek kimliği için taslak kilidini, ardından araç kilidini alır. Hesap ve araç sahipliği doğrulandıktan sonra aynı istek için başarı kaydını sürümden önce arar. Aynı istek tekrarlanırsa daha yeni bir sürümü değiştirmeden önceki başarıyı bildirir.

Yeni istekte sürümü ve düzenlemede alanları, sayaç komşularını ve benzer ödeme onayını kilit altında denetler. Düzenleme mevcut ödeme sürümünü bir artırır. Silme ödemeyi ve ayrıntıyı kaldırır. Bu değişiklikler ile istek sonucu aynı PostgreSQL işlemi içinde kesinleşir. Kullanılmış taslak kalır. Silinmiş bir ödeme eski oluşturma isteğiyle geri getirilemez.

`GarageHost` üç girişe aynı `PaymentChangeApi` örneğini verir. `PaymentDetail` ve `PaymentChangeScreen` kayıt kimliği, araç ve sürümle çalışır. `PaymentChangeController` belirsiz yazma sonucunda gövdeyi ve istek kimliğini aynı oturumda korur. Yeni bir onay yeni kimlik alır. Kesinleşen değişiklikte veya başka cihazdaki silinmede önceki liste ve toplam hemen temizlenir. Yenileme hatasında işlem sonucu görünür kalır ve yeniden deneme yalnızca listeyi okur.

## Deliberately out of scope

v1 hesap, çoklu araç, eşitleme, alış, üç giriş yöntemi, karne, tüketim ve aylık tahmin bildirimini kapsar. Bakım, sigorta ve muayene hatırlatmaları ile dışa aktarım v2, aile paylaşımı v3 kapsamındadır. Banka bağlantısı, otomatik araç verisi, servis randevusu, ödeme ve ticari filo yönetimi kapsam dışıdır.

## Araç karnesi okuması

Reports, ITransactionHistoryReader.ReadReportAsync ile seçilen dönemin ödeme satırlarını ve dönem sonuna kadarki dolumları alır. Transactions, Garage üzerinden sahipliği doğrular. İki okuma aynı RepeatableRead işlemini paylaşır. Geçmiş satırları en yeni önce, tüketim girdileri tarih ve ilk kayıt sırasına göre en eski önce döner. Salt geçmiş çağrısı ek dolum sorgusu yapmaz.

VehicleReport, HistoryReport ile aynı dönem ve kuruş toplamını kullanır. FuelConsumption, mililitreleri ve kilometreleri tam sayılarla toplar. Mililitre bölü kilometre, L/100 km değerinin onda birlik birim sayısını verir. Bir kez yuvarlanan sonuç, pay ve payda birlikte gönderilir. Flutter yanıtın araç, dönem ve toplamlarını doğrular. Karne ayrı ödeme kopyası tutmaz.
