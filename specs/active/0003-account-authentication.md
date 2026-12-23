# Spec 0003 — Kullanıcı hesabı ve kimlik doğrulama

- Status: In progress
- Mode: lite
- Plan: `specs/plans/0003-plan.md`
- Self-critique: done

## Intent

Araç sahibi e-posta ve parolayla hesap açıp e-posta adresini doğrulayabilmeli. Aynı hesabı telefon ve tabletinde birlikte kullanırken yalnızca kendi bilgilerine erişebilmeli. Bir cihazdan çıktığında diğer cihazında çalışmaya devam edebilmeli. Parola kurtarma, araç ekleme ve garaj yönetimi ayrı özelliklerdir.

## Requirements

- Kayıtta geçerli bir e-posta adresi ve 15–128 karakterlik parola zorunludur. Adresin büyük ve küçük harf kullanımı hesap kimliğini değiştirmez. Tekrarlanan kayıt ikinci hesap oluşturmaz ve yanıt adresin kayıtlı olup olmadığını açıklamaz.
- E-posta doğrulanana kadar korumalı erişim reddedilir. Doğrulama bağlantısı gönderildiği andan itibaren 24 saat boyunca tek kullanımlıktır. Kullanıcı yeni ileti isteyebilir. Yeni bağlantı gönderildiğinde önceki bağlantı geçersiz olur.
- Aynı hesapta art arda beş başarısız girişten sonra beşinci denemeden itibaren 15 dakika boyunca yeni giriş engellenir. Başarılı giriş başarısız deneme sayacını sıfırlar. Hata mesajı hesabın varlığını açıklamaz.
- Doğrulanmış kullanıcı telefonda ve tablette aynı anda oturum açabilir. Her cihazın 30 günlük hareketsizlik süresi o cihazda girişle başlar ve kullanıcının son etkinliğiyle yenilenir. Otomatik arka plan işlemleri ve diğer cihazdaki etkinlik bu süreyi uzatmaz.
- Çıkış yalnızca ilgili cihazın oturumunu sonlandırır. Çevrimdışı çıkışta yerel erişim hemen kesilir. Bağlantı geri geldiğinde eski oturum yeniden açılmaz ve sunucudaki ilgili oturum sonlandırılır.
- Her korumalı işlemde oturum sahibinin yetkisi denetlenir. Önceki hesaba ait bilgiler geri gezinme veya hesap değiştirme yoluyla gösterilmez.

## User experience

- Oturumsuz açılışta kullanıcı e-posta ve parola alanlarını, giriş ve kayıt seçeneklerini görür. Kayıttan sonra kullanıcıdan e-postasını kontrol etmesi istenir. Doğrulama başarılı olunca girişe dönülür. Geçersiz, kullanılmış veya süresi dolmuş bağlantıda açıklama ve yeniden gönderim seçeneği gösterilir.
- Boş veya geçersiz alanın yanında düzeltme açıklanır. Beklerken ilerleme gösterilir ve tekrar gönderim engellenir. Bağlantı hatasında kullanıcı yeniden deneyebilir. Hatalı girişte hangi bilginin yanlış olduğu açıklanmaz.
- Geçerli oturumla açılışta veya başarılı girişte, garaj hazır olana kadar kullanıcı karşılama ekranını görür. Buradan çıkış yapabilir. Hareketsizlik nedeniyle oturum sona erdiğinde kullanıcı nedenini görüp girişe döner.
- Design reference: Araç Karnesi Alan Tanım Dokümanı v1.4 giriş örneği ve yukarıdaki akış. Örnekteki “Parolamı unuttum” eylemi kurtarma özelliğiyle birlikte sunulacaktır.
- Alanlar ve eylemler ekran okuyucuyla adlandırılır. Klavye sırası akışı izler. Hatalar yalnız renkle anlatılmaz. Normal metin kontrastı en az 4,5:1 olur.

## Constraints & out of scope

- Sensitive area: Kimlik doğrulama ve yetkilendirme, kişisel veriler, çoklu cihaz oturumları
- Güvenlik incelemesini ayırmak için önce 0003 ile kayıt, doğrulama ve oturum yönetimi teslim edilir. Ardından ayrı bir parola kurtarma spec’i hazırlanır. Kurtarma için onaylanan kurallar 30 dakika geçerli tek kullanımlık sıfırlama bağlantısı ve başarılı sıfırlamadan sonra tüm oturumların kapatılmasıdır.
- Sosyal giriş sonraki sürüme bırakılır. Araç ekleme, garaj yönetimi ve araç verilerinin eşitlenmesi kapsam dışıdır. Bağlantı denetimi yalnızca geliştirme ortamında kullanıcıya sunulur.
- docs/security.md ve docs/domain.md içindeki hassas alan kuralları geçerlidir. Parola, oturum sırrı ve doğrulama bağlantıları uygulama günlüklerine veya doğrulama kanıtlarına girmez.

## Acceptance criteria

- [ ] AC-1 — Oturumsuz açılışta boş giriş formu görünür. Kayıt ekranına gidilip geri dönülebilir. Boş alanlar ve geçersiz e-posta açıklanır. Kayıtta 14 ve 129 karakterlik parolalar reddedilir, diğer alanlar geçerliyse 15 ve 128 karakterlik parolalar kabul edilir.
- [ ] AC-2 — Geçerli kayıt doğrulama bekler. Doğrulama öncesinde korumalı erişim reddedilir. Aynı adresle harf büyüklüğü değiştirilerek yapılan kayıt ikinci hesap oluşturmaz ve yanıt adresin kayıtlı olduğunu açıklamaz.
- [ ] AC-3 — Geçerli bağlantının 24 saat dolmadan ilk kullanımı hesabı etkinleştirir ve kullanıcı girişe döner. Tam 24 saatte ve sonrasında, tekrar kullanımda veya yeni ileti gönderildikten sonra eski bağlantıyla doğrulama yapılamaz. Hata açıklanır ve yeniden gönderim sunulur.
- [ ] AC-4 — Yanlış parola ve bilinmeyen adres aynı giriş hatasını verir. Dört hatadan sonra doğru giriş başarılı olur ve sayaç sıfırlanır. Art arda beş hatadan sonra doğru giriş de 15 dakika dolmadan reddedilir. Süre dolduğunda doğru giriş başarılı olur.
- [ ] AC-5 — Doğrulanmış kullanıcı telefon ve tablette aynı anda oturum açabilir. Her iki cihazda da girişte ve geçerli oturumla yeniden açılışta karşılama ekranı görünür. Üretim sürümünde bağlantı denetimine erişilemez.
- [ ] AC-6 — Karşılama ekranından çıkınca yalnızca o cihaz girişe döner. Geri gezinme ve yeniden açma önceki bilgileri göstermez. Çevrimdışı çıkış da yerel erişimi hemen keser. Bağlantı döndüğünde eski oturumla erişim reddedilir. Diğer cihazın oturumu açık kalır.
- [ ] AC-7 — Son kullanıcı etkinliğinden 30 gün dolmadan oturum sürer. Tam 30 günde ve sonrasında korumalı erişim kesilir, nedeni gösterilir ve yeniden giriş gerekir. Arka plan işlemleri ve diğer cihazdaki etkinlik süreyi uzatmaz.
- [ ] AC-8 — Oturumsuz istek ve başka hesaba ait bilgiye erişim reddedilir. A hesabından B hesabına geçişte A’nın bilgileri gösterilmez. B yalnızca kendi hesap bilgilerini görebilir.
- [ ] AC-9 — Kayıt, doğrulama iletisini yeniden isteme ve giriş sırasında bekleme durumu görünür. Art arda dokunma ikinci istek oluşturmaz. Ağ hatası açıklanır ve bağlantı döndüğünde yeniden deneme başarılı olur.
- [ ] AC-10 — Telefon ve tablette tüm hesap ekranlarında klavyeyle akış tamamlanabilir. Ekran okuyucu alanları ve eylemleri adlandırır. Hatalar metinle açıklanır ve normal metin kontrastı en az 4,5:1 olur.

## Definition of Done
- [ ] Her kabul kriteri için kanıt ve ilgili denetimin kasıtlı bozulmayı yakaladığına ilişkin bağımsız QA kaydı var.
- [ ] `scripts/check` başarılı.
- [ ] Bağımsız inceleme tamamlandı, bulgular insan tarafından değerlendirildi ve düzeltmeler yeniden incelendi.
- [ ] Davranış veya mimari değiştiyse belgeler ve ilgili karar kayıtları güncellendi.
- [ ] Spec, `specs/done/` altına taşındı.

## Scorecard (fill at ship — honest numbers make the process improvable)
| Metric | Value |
|---|---|
| Spec revisions | 0 |
| Fix rounds | 6 |
| Review findings: real / noise / deferred | 18 / 1 / 1 (VERIFY ayrıca 2 gerçek, 1 reddedilen bulgu) |
| Regressions introduced | 0 doğrulanmış |
| Bugs escaped to production | Henüz üretime çıkmadı |
