# Spec 0004 — Garaj ve araç ekleme

- Status: In progress
- Mode: lite
- Plan: `specs/plans/0004-plan.md`
- Self-critique: done

## Intent

Araç sahibi giriş yaptıktan sonra ilk aracını alış bilgileriyle birlikte kaydeder. Garajında kendi araçlarını görür ve bu cihazda kullanacağı aracı seçer. Alış kaydı, ileride kullanım giderlerinden ayrı gösterilecek ilk ödeme ve kilometre bilgisini sağlar.

## Requirements

- BR-1 ve BR-2 uyarınca araç yoksa ilk araç kaydı, araç varsa garaj açılır. Her araç yalnız sahibine görünür. Seçim cihaza özeldir.
- Marka, model, model yılı, yakıt türü, alış tarihi, alış bedeli ve alış kilometresi zorunludur. Araç başına tek alış kaydı vardır.
- Plaka, motor ve vites isteğe bağlıdır. Fotoğraf ve ekspertiz bu sürümde alınmaz.
- Model yılı 1886 ile içinde bulunulan takvim yılından sonraki yıl arasında olabilir. Alış tarihi bugünden sonra olamaz. Alış bedeli pozitif TL tutarı, alış kilometresi sıfır dahil tam sayı olmalıdır. Sıfır bedelli devir bu sürümün dışında kalır.
- Kayıt sırasında yanıt kaybolur veya zaman aşımı olursa girilenler korunur. Kullanıcı aynı kaydı yeniden deneyebilir; bu işlem ikinci araç veya alış kaydı oluşturmaz.

## User experience

- Flow: Giriş → garajı yükleme → ilk aracı ekleme veya garajdan yeni araç ekleme → araç ve alış bilgilerini girme → kaydetme → garajda aracı görme ve seçme.
- States: Yükleniyor, boş garaj, araç listesi, eksik veya hatalı giriş, kaydediliyor, bağlantı hatası, başarılı kayıt, süresi dolan oturum.
- Design reference: Yok — yukarıdaki akış tasarımdır. Telefon ve tablette form, araç bilgileri ve alış bilgileri olarak iki adımda sunulur.
- Accessibility: Alanlar ve eylemler Türkçe adlandırılır. Hatalar metinle açıklanır. Klavye ve ekran okuyucu sırası görsel sırayı izler.

## Constraints & out of scope

- Sensitive area: Kimlik doğrulama ve yetkilendirme, kişisel veriler ve belgeler, finansal hesaplamalar, cihazlar arası eşitleme.
- Kapsam araç ekleme, listeleme ve cihazda seçimle sınırlıdır. Araç veya alış kaydını düzenleme ve silme sonraki çalışmalara bırakılır.
- Split: Ekleme, listeleme ve seçim tek bir ilk araç kaydı ve garaj akışı olarak tutulur; bu akışın tamamı ilk kullanımı bitirmek için gereklidir.
- Yakıt, diğer giderler, raporlar ve tahminler ayrı çalışmalardır.

## Acceptance criteria

- [ ] AC-1 — Geçerli oturumla açılışta yükleme görünür. Araç yoksa ilk araç formuna, varsa yalnız hesap sahibinin araçlarını gösteren garaja geçilir. Yükleme hatası boş garaj gibi gösterilmez ve yeniden denenebilir.
- [ ] AC-2 — Her zorunlu alan tek başına boş bırakıldığında ilgili hata metinle belirtilir ve kayıt oluşmaz. İsteğe bağlı alanlar boşken geçerli kayıt tamamlanır.
- [ ] AC-3 — Kararlaştırılan yıl, tarih, bedel ve kilometre sınırlarında geçerli değerler kabul edilir. Sınır dışı değerlerde araç ve alış kaydı oluşmaz.
- [ ] AC-4 — Başarılı kayıt sonrası garajda bir yeni araç görünür. Yeniden açılışta araç ve ona ait tek alış kaydı aynı bilgilerle korunur.
- [ ] AC-5 — Kaydetme sırasında ilerleme görünür. Art arda dokunma ve yanıt kaybı sonrası aynı işlemin yeniden denenmesi ikinci araç veya ikinci alış kaydı oluşturmaz.
- [ ] AC-6 — Aynı hesabın telefon ve tabletinde yenileme sonrası yeni araç görünür. Bir cihazda başka araç seçilince diğerinin seçimi değişmez. Yeniden açılışta her cihaz kendi seçimini korur.
- [ ] AC-7 — Oturumsuz erişim ve başka hesaba ait aracı okuma veya seçme reddedilir. Oturum sona erdiğinde garaj gizlenir. Farklı hesapla girişte önceki hesabın verisi görünmez.
- [ ] AC-8 — Telefon ve tablette klavyeyle kayıt ve seçim tamamlanır. Ekran okuyucu alanları, eylemleri ve hataları adlandırır. Normal metin kontrastı en az 4,5:1 olur.

## Definition of Done

- [ ] Her kabul kriterine bağımsız QA kanıtı ve kasıtlı bozulmayı yakalayan test eşlendi.
- [ ] `scripts/check` başarılı.
- [ ] Bağımsız inceleme ve insan değerlendirmesi tamamlandı, ertelenen bulgular kaydedildi.
- [ ] İlgili belgeler ve kararlar güncellendi.
- [ ] Spec `specs/done/` altına taşındı.

## Scorecard (fill at ship)

| Metric | Value |
|---|---|
| Spec revisions | |
| Fix rounds | |
| Review findings: real / noise / deferred | |
| Regressions introduced | |
| Bugs escaped to production | |
