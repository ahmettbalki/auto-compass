# Araç Karnesi geliştirme ortamı

## Android hesap testi

Tam profil için JDK 21, Android SDK Command-line Tools, platform-tools, emülatör, Android 35 ve 36 platformları, Build Tools 36.0.0, NDK 28.2.13676358 ve CMake 3.22.1 kur. SDK Manager'da API 36 Google Play x86_64 imajını seç. Windows'ta WHPX, Linux'ta KVM erişimi gerekir. SDK standart konumunda değilse ANDROID_HOME değerini ayarla. Windows'ta Git Bash'i PATH üzerinde bulundur.

Depo kökünde `bash scripts/account-emulator --check` ile araçları denetle. Testi tek başına çalıştırmak için önce mobil bağımlılıkları kilit dosyasına göre yükle, sonra `dotnet test backend/AutoCompass.slnx --filter FullyQualifiedName~AccountJourneyTests` çalıştır. İlk indirmeleri test süresinden ayırmak için mobile altında `flutter build apk --debug` çalıştırabilirsin. Koşucu kendi geçici cihazını oluşturur.

## Hesap hizmeti

ConnectionStrings__App ile uygulama veritabanını ayarla. EF geçişlerini ayrı yetkili dağıtım hesabıyla uygula. Tokens__Issuer, Tokens__Audience ve en az 32 rastgele bayttan türetilen Tokens__SigningKey değerini gizli yapılandırmadan sağla. Data Protection anahtarlarını kalıcı, korumalı ve aynı hizmetin tüm örneklerinin erişebileceği bir yerde tut.

HTTPS posta adaptörü VerificationDelivery__Endpoint, VerificationDelivery__BearerToken ve VerificationDelivery__PublicBaseUri bekler. Canlı gönderim için onaylı sağlayıcı, gönderen ve alan adı gerekir. Doğrulama adresinin alan adını Android Gradle özelliği `verificationHost` ile ayarla. Alan adının Digital Asset Links kaydını uygulama imzasıyla eşleştir. Varsayılan `example.invalid` canlı bağlantı açmaz. Flutter'a `--dart-define=API_BASE_URL=https://...` ile hizmet adresini ver. Parola, belirteç, bağlantı veya imzalama anahtarını komut satırına yazma.

## Garaj hizmeti

Aynı PostgreSQL 18 bağlantısına Identity ve Garage geçişlerini ayrı ayrı uygula. Garage için `dotnet ef database update --project backend/Api --startup-project backend/Api --context GarageDbContext` kullan. Uygulama sürecinin geçiş yetkisine ihtiyaç duymaması için canlı ortamda bunu ayrı dağıtım hesabıyla çalıştır. `/api/v1/garage/vehicles` okuma ve kayıt işlemleri HTTPS ve geçerli cihaz oturumu ister. Kayıtta `requestId` aynı form denemesinde korunur; alış bedeli JSON'da kuruş cinsinden `priceCents` tam sayısıdır. Seçili araç yalnız cihazda saklanır.

## Diğer giderler

Alttaki TransactionsDbContext güncellemesi AddExpenses geçişini de uygular. Önceki ödeme ve dolum kayıtları yerinde kalır. İstemciyi kullanmadan önce geçişi ve yeni sunucu sürümünü birlikte devreye al.

Oturum açıp garajdan bir araç seç. Giderler → Gider ekle yoluyla örneğin bakım gideri gir. Yakıt seçilirse aynı aracın dolum formu açılır.

HTTPS üzerinden `/api/v1/transactions/vehicles/{vehicle}/expenses` altında liste ve ayrıntı için GET ve GET /{id}, ön kontrol için POST /preview, kayıt için POST kullanılır. Girdi alanları `draftId`, `category`, `date`, `amountCents` ve isteğe bağlı `odometer`, `business`, `description` alanlarıdır. Tarih YYYY-MM-DD, tutar tam kuruştur. Kategoriler maintenance, repair, tires, insurance, tax, inspection, parking ve toll değerlerini alır.

Onayda girdiyi `input` içinde gönder. Ayrı ödeme için incelenen kaydın kimliğini `separateFrom`, ön kontrolün verdiği onayı `confirmationToken` olarak ekle. `duplicate_changed` geldiğinde yeni ön kontrolü göster. Yanıt kaybında aynı isteği yinele.

## Yakıt dolumu hizmeti

`ConnectionStrings__App` ile aynı PostgreSQL 18 veritabanını hedefle. Dağıtım hesabıyla depo kökünden sırasıyla çalıştır.

```bash
dotnet ef database update --project backend/Api --startup-project backend/Api --context IdentityDbContext
dotnet ef database update --project backend/Api --startup-project backend/Api --context GarageDbContext
dotnet ef database update --project backend/Api --startup-project backend/Api --context TransactionsDbContext
```

HTTPS ve cihaz oturumu gerektiren temel yol `/api/v1/transactions/vehicles/{vehicle}/refuelings`. Bu yolda `GET` listeyi, `GET /{id}` tek dolumu döndürür. `POST /preview` girdiyi denetler. `POST` gövdesinde aynı girdiyi `input` alanında gönder.

Yalnız açık ayrı alım onayında `separateFrom` alanına gösterilen önceki kaydın kimliğini, `confirmationToken` alanına aynı ön kontrolden dönen belirteci koy. Sunucu Data Protection ile korunan belirteci hesap, araç, taslak kimliği, normalleştirilmiş girdiler ve son eşleşme üzerinden doğrular. `duplicate_changed` yanıtında güncel ön kontrolü göster ve yeniden onay al. Yanıt kaybolursa aynı isteği değiştirmeden tekrarla.

`date` Türkiye takviminde YYYY-AA-GG biçimindedir. `milliliters`, `amountCents` ve isteğe bağlı `unitPriceTenThousandths` sırasıyla mililitre, kuruş ve TL/L değerinin on binde biri cinsinden tam sayılardır. `calculatedCents` büyük değerleri korumak için metin olarak döner. Ödeme için kullanıcının onayladığı `amountCents` geçerlidir.

## Ödeme düzenleme ve silme

Transactions veritabanında `PaymentChanges` geçişini uygula. Dolum ve gider ayrıntısı için mevcut GET uçlarından `id`, `vehicleId`, `version` ve `input` alanlarını oku. `input.draftId` ilk taslağa aittir ve düzenlemede korunur.

Aşağıdaki yollar `/api/v1/transactions/vehicles/{vehicle}/payments/{id}` altındadır. HTTPS üzerinden oturum belirteciyle POST gönder.

| Yol | Gövde | Başarılı yanıt |
|---|---|---|
| `/preview` | `version` ile `expense` veya `refueling` alanlarından yalnız biri. Değer ilgili türün tam girdisidir. | `preview` içinde hesaplanan kuruş, benzer ödeme ve varsa onay belirteci |
| `/edit` | Yeni `requestId` ve `edit` içinde ön kontroldeki gövde. Ayrı ödeme onayında ayrıca `separateFrom` ve `confirmationToken`. | `applied` doğru, önceki başarı tekrarlandığında `replayed` doğru |
| `/delete` | Yeni `requestId`, incelenen `version` ve açık onayla `confirmDelete=true` | Düzenlemeyle aynı başarı alanları |

400 alan veya istek hatasını, 401 geçersiz oturumu, 404 erişilemeyen kaydı belirtir. 409 yanıtında `version_conflict` güncel kaydı `current` içinde, `duplicate_changed` yenilenen kontrolü `preview` içinde verir. `request_conflict` aynı kimlikle farklı istek gönderildiğini bildirir. 410 ve `deleted` gelirse ayrıntıyı kapatıp listeyi yenile. Kaybolan yazma yanıtında aynı gövde ve kimlikle tekrar dene.

## Otomatik doğrulama

Git Bash veya Linux kabuğunda depo kökünden çalış. global.json için .NET SDK 10.0.405, Flutter 3.50.3 stable (Dart 3.14.3) ve tam profilde Linux konteynerlerini çalıştıran Docker gerekir. İlk koşuda NuGet, pub.dev, Flutter eserleri ve konteyner kayıt deposuna erişim gerekir. Windows'ta Docker Desktop'ı aç, docker info ile Linux motorunu doğrula. DOCKER_HOST değerini elle değiştirmeden Testcontainers'ın yerel bağlantıyı algılamasına izin ver.

```sh
./scripts/doctor
./scripts/check --fast
./scripts/check
```

Tam koşu ayrı bir PostgreSQL 18 ve rastgele yerel HTTPS portu açar. Kullanıcı veritabanına bağlanmaz. Flutter'ın test istemcisi yalnız o koşudaki sertifikaya güvenir. Windows özel anahtarı test bittiğinde bırakır. Üretim ortamında rota kayıtlı değildir. Tek başına canlı test dizinini çağırma, hazır veritabanını ve kesinti koşulunu xUnit yönetir.

## Android emülatöründe elle deneme

Aşağıdaki geçici geliştirme örneği için Android SDK, çalışan emülatör, PATH üzerinde adb ve OpenSSL gerekir. Temiz bir Git Bash oturumunda depo kökünden başla. Komutlar geçici veritabanı parolası ve .NET kullanıcı geliştirme sertifikasını kullanır. Sertifika yoksa dotnet dev-certs oluşturur. Sadece açık kısmı dışa aktarılır. 7241 ve 55432 portlarının boş olduğunu doğrula.

```bash
set -u
umask 077
work=$(mktemp -d)
export POSTGRES_PASSWORD=$(openssl rand -hex 24)
db=$(docker run --rm -d -p 127.0.0.1:55432:5432 -e POSTGRES_PASSWORD postgres:18)
cleanup() {
  docker stop "$db" >/dev/null || true
  adb reverse --remove tcp:7241
  rm -f "$work/probe.crt"
  rmdir "$work"
  unset POSTGRES_PASSWORD ConnectionStrings__Probe
}
trap cleanup EXIT
dotnet dev-certs https --format PEM --export-path "$work/probe.crt"
adb reverse tcp:7241 tcp:7241
export ASPNETCORE_ENVIRONMENT=Development
export ConnectionStrings__Probe="Host=127.0.0.1;Port=55432;Username=postgres;Password=$POSTGRES_PASSWORD;Database=postgres"
echo "İkinci terminalde kullanacağın açık sertifika yolu: $work/probe.crt"
dotnet run --no-launch-profile --project backend/Api -- --urls https://localhost:7241
```

İkinci Git Bash terminalinde ilk terminalin verdiği **açık sertifika** yolunu gir. Özel anahtarı uygulamaya aktarma.

```bash
read -r -p 'Açık sertifika yolu: ' cert
cd mobile
flutter pub get --enforce-lockfile
flutter run --debug --dart-define="PROBE_CERT_BASE64=$(openssl base64 -A -in "$cert")"
```

Gerekirse hedefi `--dart-define=PROBE_URL=https://localhost:7241/api/v1/readiness` ile belirt. Başarıdan sonra ilk terminalde Ctrl+C ile sunucuyu durdur, bağlantı kesilince uygulamayı yeniden açıp hata durumunu gözle. İlk kabuktan çıkmak temizlik işlevini çalıştırır. Tekrar deneme için aynı sertifikayla sunucuyu yeniden başlat. Geliştirme ekranı yalnız debug derlemesindedir.

## Birleşik işlem geçmişi

Oturumla HTTPS üzerinden `GET /api/v1/transactions/vehicles/{vehicle}/history` çağrılır. Parametresiz çağrı Türkiye'deki güncel ayı ve tüm kategorileri seçer.

- `period=month&month=2026-12` Aralık ayını seçer.
- `period=range&from=2026-11-15&to=2026-12-30` iki uç dahil özel aralığı seçer.
- `period=lifetime&category=maintenance` alıştan bugüne bakım ödemelerini seçer.

Kategori için `all`, `fuel` veya mevcut sekiz gider kodundan biri geçerlidir. Geçersiz seçim 400, geçersiz oturum 401, bulunamayan veya yabancı araç 404 döndürür. Yanıtın `selection` alanı uygulanan filtreleri, `hasPayments` aracın filtre öncesi kayıt durumunu gösterir. Satırlarda `amountCents` tamsayıdır. `runningCents`, yalnız alıştan bugüne dönen `purchaseCents` ve `totalCents` onluk kuruş dizgeleridir. Mobilde BigInt ile okunur.

## Araç karnesi ve eksik dolum

API güncellemesinden önce TransactionsDbContext için MissingRefueling geçişini hedef ortamın geçiş süreciyle uygula. Eski dolumların MissingBefore alanı yanlış başlar. Dolum girişinde `missingBefore` mantıksal değerdir. Alan gönderilmezse yeni kayıtta işaret yoktur, düzenlemede önceki işaret korunur. İşareti kaldırmak için açıkça false gönder. İşaretsiz yanıt bu alanı atlayabilir.

Oturumla `GET /api/v1/transactions/vehicles/{vehicle}/report` çağrılır. History ile aynı dönem parametreleri geçerlidir. Kategori yalnız all olabilir. Yanıtta categories kategori başına kuruş, purchasedMilliliters dönem içinde alınan yakıttır. consumption içinde milliliters ve kilometers geçerli aralıkların toplamları, tenths tüketimin onda birlik sayısıdır. Sayılar onluk dizgedir. Sonuç yoksa tenths boştur. excluded içinde missing, tank, odometer, fuel ve distance nedenleri bulunabilir.
