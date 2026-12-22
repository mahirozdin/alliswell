<!--
  YAYINDAN ÖNCE YAPILMASI GEREKENLER:
  1. info@bubiapps.com kutusu HENÜZ YOK. Ya bu adresi açın ya da bu dosyadaki
     ve PRIVACY.md'deki tüm geçtiği yerleri yeni adresle değiştirin.
  2. Geliştiriciler için: metinde geçen 3 günlük bekleme süresi varsayılan değerdir
     (ACCOUNT_DELETION_GRACE_DAYS, apps/api/src/config.js). Yayındaki kurulumda bu
     değer değiştirilirse her iki politika dosyası da güncellenmelidir.
-->

# Gizlilik Politikası

**Diller:** **Türkçe** · [English](PRIVACY.md)

**Son güncelleme: 22.12.2026**

Bu metin, AllisWell'in hangi verileri neden işlediğini ve bu konuda neler
yapabileceğinizi anlatır. AllisWell uygulamaları ile <https://alliswell.space>
adresindeki hizmet (API: `https://api.alliswell.space`) için geçerlidir.

## Veri sorumlusu

Hizmetin veri sorumlusu **BUBIAPSS BILGI TEKNOLOJILERI ARGE LIMITED SIRKETI**'dir (ticari adı: **BubiApps**).

|             |                                                                             |
| ----------- | --------------------------------------------------------------------------- |
| **Ünvan**   | BUBIAPSS BILGI TEKNOLOJILERI ARGE LIMITED SIRKETI                           |
| **Adres**   | Mevlana Mah. Karasu Cad. No: 14, İç Kapı No: 16 · Talas / Kayseri · Türkiye |
| **E-posta** | **info@bubiapps.com**                                                       |
| **Telefon** | +90 505 493 1041                                                            |

Her türlü gizlilik sorusu ve KVKK başvurusu için: **info@bubiapps.com**.
Başvurulara en geç **30 gün** içinde yanıt veriyoruz (KVKK m.13).

## Hangi verileri işliyoruz

**Hesap bilgileriniz**

- E-posta adresiniz
- Parolanız — yalnızca argon2id ile özetlenmiş (hash) hâlde saklanır. Parolanızın
  açık hâlini ne saklarız ne de görebiliriz.
- Görünen adınız (isteğe bağlı)
- Saat diliminiz ve dil tercihiniz — tarihlerin ve hatırlatıcıların size göre
  doğru çalışması için

**Oluşturduğunuz içerik**

Görevler, projeler, notlar, etiketler, klasörler, hatırlatıcılar ve yüklediğiniz
dosyalar. Bunlar size aittir. Size geri gösterebilmek ve cihazlarınız arasında
eşitleyebilmek için saklarız. İçeriğinizi okumaz, ticari amaçla analiz etmez,
herhangi bir yapay zekâ modelinin eğitiminde kullanmayız.

**Cihazlarınız**

Her kurulum için bir cihaz kimliği, platform bilgisi (iOS, Android, macOS,
Windows, Linux, web) ve isteğe bağlı bir bildirim jetonu tutarız. Bunun tek
amacı, hatırlatıcıların doğru cihazlara ulaşmasıdır.

**Teknik kayıtlar**

Sunucularımız, IP adresinizi de içeren istek kayıtları (log) tutar. Bu kayıtları
hizmeti ayakta tutmak, kötüye kullanımı ve güvenlik sorunlarını incelemek için
kullanırız. Ayrıca her oturum açma işleminin IP adresini, oturum kaydıyla
birlikte tutarız; böylece bir oturumun ne zaman açıldığı belli olur.

## İşleme amaçlarımız ve hukuki sebepler

| Amaç                                             | Hukuki sebep (KVKK, 6698 s.)                                              | Hukuki sebep (GDPR)           |
| ------------------------------------------------ | ------------------------------------------------------------------------- | ----------------------------- |
| Hesabınızı işletmek, içeriğinizi eşitlemek       | Sözleşmenin kurulması/ifasıyla doğrudan doğruya ilgili olması, m. 5/2-(c) | Sözleşmenin ifası, m. 6(1)(b) |
| Hizmeti güvende tutmak, kötüye kullanımı önlemek | Meşru menfaat, m. 5/2-(f)                                                 | Meşru menfaat, m. 6(1)(f)     |
| Google Takvim bağlantısı                         | **Açık rıza**                                                             | Açık rıza, m. 6(1)(a)         |
| iCloud / CalDAV takvim bağlantısı                | **Açık rıza**                                                             | Açık rıza, m. 6(1)(a)         |
| Hukuki yükümlülüklerimizi yerine getirmek        | Hukuki yükümlülük, m. 5/2-(ç)                                             | Hukuki yükümlülük, m. 6(1)(c) |

Bir takvim bağlantısı (Google, iCloud ya da CalDAV) için verdiğiniz açık rızayı, bağlantıyı kaldırarak istediğiniz an
geri alabilirsiniz. Bu, geri almadan önce hukuka uygun şekilde yaptığımız
işlemleri etkilemez.

## Yüklediğiniz dosyalar

Dosyalar, S3 uyumlu bir nesne deposu olan **Cloudflare R2** üzerinde tutulur.
Kova (bucket) herkese kapalıdır.

Dosyalarınızın içeriği API sunucusundan hiç geçmez. Yükleme veya indirme
yaparken sunucu, uygulamanıza kısa ömürlü bir imzalı bağlantı verir — tek dosya
ve tek işlem için, yaklaşık **15 dakika** geçerli — ve dosya doğrudan cihazınızla
depo arasında aktarılır. Barındırdığımız hizmette dosya başına sınır **10 MB**'tır.
(Kendi sunucusunda çalıştıranlar bu iki değeri değiştirebilir.)

## Hatırlatıcılar ve bildirimler

Hatırlatıcılar ve alarmlar **cihazınızda, yerel olarak** planlanır ve çalar. Görev
başlıklarınız ve içerikleriniz Apple'ın, Google'ın veya başka birinin bildirim
servisine gönderilmez.

Sunucularımız iki durumda push gönderir ve ikisi de yalnızca kimlik taşır:

- **Bir hatırlatıcının vakti geldiğinde ve cihazınız onu kendisi planlamış
  olamıyorsa.** Tarayıcıda bu her seferdir: hiçbir tarayıcı, kapalı bir sekme
  için bildirim planlayamaz — orada saat bizim sunucumuzdur. Telefonda veya
  bilgisayarda ise yalnızca o cihaz hatırlatıcı değiştikten sonra hiç senkron
  olmadıysa, yani doğru alarmı taşıyor olamıyorsa.
- **Bir hatırlatıcı değiştiğinde**, cihaza "senkron ol" diyen sessiz bir ipucu
  olarak. Neyin değiştiğini söylemez.

Bildirim servisinden geçen şey: hatırlatıcının ve görevin kimlikleri ve alarmın
ait olduğu an — metniniz hiçbir zaman.

Okuduğunuz cümle cihaza göre değişir:

- **Tarayıcıda** push yalnızca **sabit bir iletinin adını** taşır; sözcükleri
  kendi cihazınızdaki uygulama, zaten elinde olan kopyadan yazar. Okunabilir
  hiçbir şey karşıya geçmez.
- **Telefonda** uygulama kapalıyken görünmesi gereken bir bildirimi Apple veya
  Google, push'un taşıdığı şeyden çizer; bu yüzden **tek bir sabit, genel
  cümle** — "1 hatırlatıcın var" — onunla birlikte yolculuk eder. Bu cümle her
  AllisWell kullanıcısı için aynıdır, push'un gelmiş olmasının zaten söylediği
  şeyden fazlasını söylemez ve görevinizden hiçbir şey içermez.

## Google Takvim (isteğe bağlı)

Yalnızca siz bağlarsanız devreye girer:

- Google OAuth jetonlarınızı **AES-256-GCM ile şifreleyerek** saklarız. Jetonlar
  sunucudan hiç çıkmaz, uygulamaya geri gönderilmez.
- Görevleriniz, seçtiğiniz Google takvimine etkinlik olarak yansıtılır. Yani
  görevin **başlığı ve açıklaması** Google'a aktarılır.
- O takvimdeki etkinlikler geri okunur; böylece görevlerinizle yan yana
  görebilirsiniz.

Bağlantıyı kaldırdığınızda hepsi durur: jetonu iptal eder, sileriz ve Google
etkinliklerinizin bizdeki kopyalarını sileriz. Daha önce Google takviminize
yazılmış etkinlikler orada kalır; onları Google Takvim üzerinden silebilirsiniz.

Google hesabınızdaki verilerin Google tarafından işlenmesi, Google'ın kendi
gizlilik politikasına tabidir.

## Apple Takvim (isteğe bağlı)

Tamamen cihazınızda, Apple'ın EventKit altyapısı üzerinden çalışır. Apple
takvimlerinizle ilgili hiçbir bilgi sunucularımıza gönderilmez; bu verileri
göremeyiz.

## iCloud ya da CalDAV takvimi (isteğe bağlı)

Yalnızca kullandığınız sunucu bunu açmışsa ve siz bağlarsanız devreye girer:

- Takviminizin **kullanıcı adını ve parolasını** verirsiniz — iCloud için
  uygulamaya özel parola, asla Apple Hesabı parolanız değil. Parolayı önce takvim
  sunucusunda dener, yalnızca çalışıyorsa **AES-256-GCM ile şifreleyerek**
  saklarız. Parola sunucudan hiç çıkmaz, uygulamaya geri gönderilmez.
- Görevleriniz, seçtiğiniz takvime etkinlik olarak yazılır. Yani görevin
  **başlığı ve açıklaması** o takvim sunucusuna (iCloud için Apple'a ya da
  belirttiğiniz sunucuya) aktarılır.
- O takvimdeki etkinlikler geri okunur; böylece görevlerinizle yan yana
  görebilirsiniz. Görev etkinliğinizi orada taşımak görevin bloğunu taşır.

Bağlantıyı kaldırdığınızda parola sunucumuzdan silinir ve hepsi durur. Apple'ın
uygulamaya özel parolasını sizin yerinize iptal edemeyiz: appleid.apple.com'da
iptal edin. Takviminize daha önce yazılmış etkinlikler orada kalır. iCloud
verilerinizin Apple tarafından işlenmesi, Apple'ın kendi gizlilik politikasına
tabidir.

## Yapay zekâ özellikleri (isteğe bağlı)

Yapay zekâ, **siz açana kadar kapalıdır** — sağlayıcı yoksa hiçbir AI yüzeyi
görünmez. Buradaki hiçbir şey, siz bir sağlayıcı anahtarı eklemeden ya da bir
paylaşım/ses eylemi başlatmadan gerçekleşmez.

- **Kendi anahtarını getir.** Bir sağlayıcı (Anthropic, OpenAI, Gemini,
  OpenRouter veya kendi Ollama'nız) bağladığınızda, API anahtarınız sunucuda
  **AES-256-GCM ile şifreli** saklanır; size yalnızca son 4 karakteri gösterilir
  ve anahtar ne uygulamaya geri döner ne de o sağlayıcı dışında bir yere gider.
- **Ne gönderilir, kime.** Bir AI eylemi çalıştırdığınızda — sohbet, "bunu göreve
  çevir", özetle — ilgili metin (yazdığınız mesaj, asistanın bağlam olarak
  ihtiyaç duyduğu görev başlıkları ve notlar, paylaşılan metin veya bir ses
  **dökümü**) **seçtiğiniz sağlayıcıya**, yalnızca o anda gönderilir. O metnin
  işlenmesi **o sağlayıcının** gizlilik politikasına tabidir. Yerel bir
  **Ollama**'ya yönlendirirseniz metin kendi makinenizden hiç çıkmaz.
- **Ses cihazda kalır.** Konuşma **cihazınızda** metne çevrilir; yalnızca ortaya
  çıkan metin — ses kaydı asla — ve yalnızca siz gönderince iletilir.
- **Onay hep sizde.** Asistan yalnızca _önerebilir_; her görev veya not sizin
  dokunuşunuzla oluşur, hiçbir zaman kendiliğinden değil.
- **Claude veya ChatGPT'ye bağlama (MCP).** AllisWell'i bir Claude ya da ChatGPT
  aboneliğine bağlarsanız, o asistan görevlerinizi AllisWell'in sunucusu
  üzerinden, iptal edebileceğiniz yetkili bir bağlantıyla okur; okuyabilir ve
  oluşturabilir ama **asla silemez**. Okuduğuyla ne yaptığı, o sağlayıcının kendi
  politikasına tabidir.

Yapay zekâyı kapatmak veya bir bağlantıyı kaldırmak, saklanan anahtarı siler ve
yukarıdakilerin tümünü durdurur. Seçmediğiniz bir sağlayıcıya verinizi asla
göndermeyiz. Kendi sunucunuzda çalıştırıyorsanız, sağlayıcı anahtarlarını
işletmeci sağlamış olabilir — neyi yapılandırdığını işletmecinize sorun.

## Verilerinizi kimlerle paylaşıyoruz

Hizmeti çalıştırmak için gereken altyapı dışında kimseyle. Açıkça belirtelim:

- **Resmî iOS, Android ve macOS uygulamaları Firebase kullanır**; veri işleyen
  Google'dır. Giden veriler:
  - **Kullanım istatistikleri (Google Analytics for Firebase)** — yalnızca dört
    olay; her birinde en fazla, sabit bir listeden tek bir kelime vardır: boş Ana
    sayfadaki seçeneklerden hangisine dokunduğunuz (görev, alarm ya da not); cihazda
    elle oluşturduğunuz ilk öğenin bu üçünden hangisi olduğu, hesap başına bir kez;
    uygulama sorduktan sonra bildirimlere izin verilip verilmediği; ve bir günün
    planının bittiği, günde bir kez. Google'ın kiti kendiliğinden şunları ekler:
    uygulamanın ilk açılışı, oturumları ve güncellemeleri, uygulama sürümü, cihaz
    modeli, sistem sürümü, dil, bağlantınızın geldiği ülke, kuruluma ait rastgele bir
    kimlik ve Android'de, Android ayarlarından silmediyseniz, cihazın reklam kimliği.
    Hangi ekranları açtığınızı ne biz bildiririz ne de bu kit.
  - **Çökme raporları (Crashlytics)** — hata ve hata yığını (stack trace), sistem ve
    cihaz modeli, uygulama sürümü, kuruluma ait rastgele bir kimlik.
  - **Performans** — uygulamanın ne kadar sürede açıldığı ve çizildiği; görebildiği
    ağ isteklerinin adresi, süresi ve boyutu, hiçbir zaman içeriği değil.
  - **Anlık bildirim iletimi (Cloud Messaging)** — cihaz için bir bildirim belirteci
    (push token); bir bildirimin ne taşıdığı "Hatırlatıcılar ve bildirimler"
    bölümünde yazılıdır.
  - **Google ya da Apple ile giriş (Firebase Authentication)** — bunlardan birini
    kullanırsanız uygulama o girişi, sağlayıcının ilettiği e-posta adresi ve adla
    birlikte oraya da kaydeder. AllisWell hesabınız için gerekli değildir ve hesabınızla
    birlikte kendiliğinden silinmez: **info@bubiapps.com** adresine yazın, silelim.

  Kullanım istatistikleri, çökme ve performans raporları AllisWell hesap kimliğinizi
  hiçbir zaman taşımaz ve **yazdığınız içeriği — görev başlıkları, not gövdeleri,
  dosya adları — bunların hiçbirine eklemeyiz.**

- **Kullanım istatistiklerini kapatabilirsiniz**: Ayarlar → Hakkında → Kullanım
  istatistikleri. Yukarıda kullanım istatistikleri başlığında sayılanların tamamını,
  yani dört olayımızı ve Google'ın kitinin kendiliğinden topladıklarını, o anda
  durdurur ve siz yeniden açana kadar o cihazda kapalı kalır. Çökme raporlarını,
  performansı, bildirim iletimini ve girişi kapsamaz.
- **Reklam, atıf (attribution) veya parmak izi çıkarma aracı yoktur**;
  uygulamada da API'de de. Verilerinizi satmıyor, kiralamıyoruz; reklam amacıyla
  kimseyle paylaşmıyoruz.
- **Web uygulamasında ve kendi derlediğiniz sürümlerde bunların hiçbiri yoktur.**
  Firebase yapılandırması herkese açık kaynak kodunda değildir; depodan
  derlenen bir sürümde ne analitik ne çökme raporlama bulunur (docs/FIREBASE.md).
  Mağazalardaki resmî uygulamalarda, hangi sunucuya bağlı olurlarsa olsunlar vardır.
- Hakkınızda profil çıkarmıyoruz ve sizin için hukuki sonuç doğuran ya da benzer
  ölçüde etkili otomatik kararlar almıyoruz.

Çalıştığımız veri işleyenler: sunucu ve veritabanı barındırma hizmetimiz,
yüklediğiniz dosyalar için Cloudflare R2, yukarıda sayılanlar
için **Google (Firebase)** ve — yalnızca bağlarsanız — takvim
eşitlemesi için Google, Apple (iCloud) ya da belirttiğiniz CalDAV sunucusu ile **seçtiğiniz yapay zekâ sağlayıcısı** (Anthropic,
OpenAI, Google Gemini, OpenRouter veya yerel kalan kendi Ollama'nız). Cloudflare,
Google ve bulut yapay zekâ sağlayıcıları uluslararası olduğundan, bu verilerin
**yurt dışında** saklanması veya işlenmesi mümkündür. Bu aktarım, sözleşmenin
ifası için gerekli olduğu ölçüde; takvim bağlantıları ve yapay zekâ özellikleri
bakımından ise açık rızanıza dayanılarak yapılır.

## Kurumsal talep formu

[Kurumsal sayfamızdaki](https://alliswell.space/enterprise/tr) iletişim formunu
doldurursanız, yazdıklarınıza ne olduğunu bu bölüm anlatır — bu politikanın geri kalanı
değil. Yukarıdaki her şeyden farklı bir durum: müşteri değilsiniz, aramızda bir sözleşme
yok, ve bilgilerinizi bir soru sormak için veriyorsunuz.

**Aydınlatma sürümü: 2026-09.** Rızanız bu sürüme karşı kaydedilir. Aşağıdaki metni
değiştirirsek sürüm de değişir, ve eski metni gösteren bir sayfadan gelen gönderim kabul
edilmez, **reddedilir** — böylece onayladığınız metin, size gösterilen metin olur.

**Hukuki sebep: açık rızanız** (KVKK m. 5/1). Onay kutusu zorunludur, bu metin kutunun
yanından linklenir, ve işaretlemezseniz hiçbir şey saklanmaz.

**Neleri saklıyoruz:** adınız, kurumunuz, iş e-posta adresiniz ve — doldurduysanız —
telefonunuz, sorduğunuz kişi ve birim sayıları, adını verdiğiniz paket ve serbest metin
mesajınız. Ayrıca rıza verdiğiniz anı ve gördüğünüz aydınlatma metninin sürümünü de
kaydediyoruz.

**Talebin kendisi hakkında sakladıklarımız:** geldiği IP adresi, tarayıcınızın user-agent
dizgesi ve sizi yönlendiren sayfa. Bunlar tek bir soruyu cevaplıyor — gönderim bir insan
mıydı yoksa bir betik mi — ve geri kalandan **daha kısa** bir saatte tutuluyor.

**Kimler görüyor:** talepleri cevaplayan kişiler. Satılmaz, başka kimseyle paylaşılmaz ve
size pazarlama göndermek için kullanılmaz. Tek amacı size cevap vermek. İki ileti
üretiliyor: size bir teşekkür, ve satış masamıza bir bildirim — bu ikincisi bilerek yalnız
kurumunuzu ve sorduğunuz sayıları taşır; adınızı, adresinizi, telefonunuzu ve mesajınızı
taşımaz.

**Ne kadar süre saklıyoruz:** IP adresi, user-agent ve yönlendiren **30 gün** sonra
siliniyor. Geri kalan her şey, talep bir müşteri ilişkisine dönüşmezse **iki yıl** sonra
siliniyor. Dönüşürse ilişkinin kendi şartları devreye giriyor.

**Daha erken sildirmek isterseniz:** **info@bubiapps.com** adresine yazıp söyleyin. Adınızı,
e-postanızı, telefonunuzu, mesajınızı ve talep bilgilerini kalıcı olarak boşaltıyoruz.
Geriye kalan şey, bir talebin hangi tarihte geldiği, kaç kişi ve birim sorduğu ve ne
olduğu — içinde sizi tanımlayan hiçbir şey olmayan sayılar, ve bunlar sizin bilgilerinizin
silinmesi kendi kayıtlarımızı sessizce değiştirmesin diye tutuluyor.

## Verileri ne kadar süre saklıyoruz

- **İçeriğiniz** — siz silene veya hesabınızı kapatana kadar.
- **Oturumlar** — yenileme jetonları verildikten 30 gün sonra geçerliliğini
  yitirir; onlarla birlikte saklanan oturum açma IP'si de o anda gider.
- **İstek kayıtları** — hizmeti işletmek ve güvenliğini sağlamak için gerekli
  olduğu süre boyunca.
- **Google jetonları** — bağlantıyı kaldırdığınızda silinir.

## Hesabınızı silmek

Hesabınızı uygulama içinden kendiniz silebilirsiniz: **Ayarlar → hesabı sil**.

Süreç tam olarak şöyle işler:

1. Silme işlemi **3 günlük bekleme süresiyle** planlanır. O ana kadar hiçbir şey
   silinmez.
2. Fikrinizi değiştirirseniz bu 3 gün içinde giriş yapıp silme talebini iptal
   edin; her şey kaldığı yerden devam eder. Tekrar silme talebi göndermek ilk
   tarihi ileri atmaz.
3. 3 gün dolduğunda hesabınız ve içeriği **kalıcı ve geri döndürülemez biçimde**
   silinir: görevler, projeler, notlar, etiketler, klasörler, hatırlatıcılar ve
   nesne deposundaki dosyalarınız. Geri yükleyebileceğimiz bir yedek kalmaz.

Uygulama içindeki seçeneğe ulaşamıyorsanız **info@bubiapps.com** adresine
yazın; silme işlemini sizin adınıza yürütelim.

Bilmenizde fayda olan bir sınır: sahibi olduğunuz çalışma alanları silinir. Bir
dosyayı başkasının çalışma alanına yüklediyseniz, o dosya ilgili çalışma alanına
bağlıdır ve onunla birlikte kalır.

## Haklarınız

**KVKK m. 11 uyarınca** şu haklara sahipsiniz:

- kişisel verinizin işlenip işlenmediğini öğrenme;
- işlenmişse buna ilişkin bilgi talep etme;
- işlenme amacını ve amacına uygun kullanılıp kullanılmadığını öğrenme;
- yurt içinde veya yurt dışında verilerin aktarıldığı üçüncü kişileri bilme;
- eksik veya yanlış işlenmişse düzeltilmesini isteme;
- KVKK m. 7'deki şartlar çerçevesinde silinmesini veya yok edilmesini isteme;
- düzeltme ve silme işlemlerinin, verilerin aktarıldığı üçüncü kişilere
  bildirilmesini isteme;
- münhasıran otomatik sistemlerle yapılan analiz sonucu aleyhinize bir sonuç
  doğmasına itiraz etme;
- verilerinizin hukuka aykırı işlenmesi nedeniyle zarara uğrarsanız zararın
  giderilmesini talep etme.

**GDPR kapsamındaysanız** ayrıca verilerinize erişme, düzeltilmesini, silinmesini
veya işlenmesinin kısıtlanmasını isteme, meşru menfaate dayanan işlemeye itiraz
etme ve verilerinizi taşınabilir bir biçimde alma haklarınız vardır.

Başvurularınızı **info@bubiapps.com** adresine iletebilirsiniz. İşlem
yapmadan önce, hesabın e-posta adresinin sizde olduğunu doğrulamanızı
isteyebiliriz. Türkiye'de bulunanlar, ayrıca **Kişisel Verileri Koruma Kurumu**'na
şikâyette bulunabilir; GDPR kapsamındakiler ise kendi ülkelerindeki denetim
makamına başvurabilir.

## Güvenlik

Parolalar argon2id ile özetlenir. Oturumlarda kısa ömürlü jetonlar ve dönüşümlü
yenileme jetonları kullanılır; yenileme jetonları da özetlenmiş hâlde saklanır ve
biri yeniden kullanılırsa tüm oturum ailesi iptal edilir. Google OAuth jetonları
AES-256-GCM ile şifrelenir. Dosyalar, yalnızca süresi dolan tek dosyalık imzalı
bağlantılarla erişilebilen kapalı bir kovada durur. Tüm trafik HTTPS üzerinden
akar.

Hiçbir sistem yüzde yüz güvenli değildir; aksini iddia etmiyoruz. Bir güvenlik
açığı bulursanız bildirim yolu için [SECURITY.md](../SECURITY.md) dosyasına
bakın.

## Çocuklar

AllisWell 13 yaşın altındaki çocuklara yönelik bir hizmet değildir ve bu yaş
grubundan bilerek kişisel veri toplamayız. 13 yaşın altında birinin hesap
açtığını düşünüyorsanız **info@bubiapps.com** adresine yazın; hesabı
silelim.

## Kendi sunucunuzda çalıştırma

AllisWell'in kaynak kodu **PolyForm Noncommercial 1.0.0** lisansıyla herkese açıktır; dileyen kendi
sunucusunda çalıştırabilir. **Bu politika yalnızca BUBIAPSS BILGI TEKNOLOJILERI ARGE LIMITED SIRKETI
tarafından alliswell.space üzerinde işletilen hizmeti kapsar.** Başka birinin
kurduğu bir örneği kullanıyorsanız, veri sorumlusu o işletmecidir: bizim
kurallarımız değil onunkiler geçerlidir ve biz o verilere erişemeyiz.

## Bu politikadaki değişiklikler

Politikayı güncellersek "Son güncelleme" tarihini değiştirir, yeni sürümü
uygulamada ve bu depoda yayımlarız. Sizi önemli ölçüde etkileyen değişiklikleri,
yürürlüğe girmeden önce uygulama içinde duyururuz. Her değişikliğin geçmişi,
projenin Git kayıtlarında herkese açıktır.

## İletişim

**BUBIAPSS BILGI TEKNOLOJILERI ARGE LIMITED SIRKETI** — **info@bubiapps.com**
