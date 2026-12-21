# Araç Karnesi geliştirme ortamı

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
