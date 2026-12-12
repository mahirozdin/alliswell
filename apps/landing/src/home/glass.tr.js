import {
  APP_STORE_URL,
  APP_URL,
  DOCS_URL,
  LINUX_DOWNLOAD_URL,
  MCP_GUIDE_URL,
  MCP_URL,
  PLAY_URL,
  VERSION,
  WINDOWS_DOWNLOAD_URL,
} from '../site.js';

export default {
  hero: {
    eyebrow: `v${VERSION} · kaynak kodu erişilebilir · bireysel kullanım ücretsiz`,
    desktopAlt:
      'Web üzerinde AllisWell: geciken ve bugünkü gruplar, proje rozetleri, etiketler, hızlı ' +
      'erişim çubuğu ve ay takvimiyle ana sayfa',
    phoneAlt: "iPhone'da AllisWell: aynı gün, ay takvimi ve geciken görevler grubuyla",
    words: {
      stars: 'yıldız',
      github: "GitHub'da kaynak",
      availableOn: 'Şu platformlarda',
    },
  },

  pillars: [
    {
      key: 'own',
      icon: '🔐',
      title: 'Gerçekten sizin',
      body: 'AllisWell’i kendi sunucunuzda, kendi MySQL veritabanınız ve alan adınızla çalıştırın. Bireysel kullanım ücretsiz.',
    },
    {
      key: 'alarm',
      icon: '⏰',
      title: 'Bildirim değil, alarm',
      body:
        'Acil hatırlatıcılar sessiz moddan ve Odak modundan geçerek çalar, siz onaylayana ' +
        'kadar yeniden uyarır, işletim sistemi engel olduğunda da nedenini açıklayan bir kayıt ' +
        'bırakır.',
    },
    {
      key: 'sync',
      icon: '📅',
      title: 'İki yönlü Google Takvim eşitlemesi',
      body:
        'Görevleriniz Google etkinliği olur, Google’da yaptığınız düzenlemeler geri gelir, ' +
        'mevcut etkinlikleriniz bugünün işlerinin yanında görünür. iPhone ve Mac’te ' +
        'görevleriniz Apple Takvim’e de yazılır; şimdilik tek yönlü.',
    },
    {
      key: 'ai',
      icon: '🤖',
      title: 'Yapay zekâ sizin şartlarınızla; ya da hiç',
      body:
        'AllisWell’i zaten ödediğiniz Claude ya da ChatGPT aboneliğine ekleyin, ya da kendi ' +
        'anahtarınızı kullanın (yerel bir Ollama bile olur). Her öneri sizin dokunuşunuzu bekler.',
    },
  ],

  features: [
    {
      id: 'home',
      eyebrow: 'Gün',
      title: 'Vadesi gelen her şey için tek yüzey',
      body:
        'Geciken, bugün, bu hafta ve önümüzdeki 30 gün tek bir kronolojik akışta, yanında ay ' +
        'takvimi. Aynı günü, adlandırdığınız, gizlediğiniz ve sıraladığınız sütunlarla bir ' +
        'panoya çevirin.',
      points: [
        'Tarihsiz notlar en üstte sabit; hiçbir şey tarihi yok diye kaybolmaz',
        'Sütunlar arasında sürükleyin, ya da sürüklemek zorken görünür durum düğmesini kullanın',
        'Biten görev gece yarısına kadar üstü çizili olarak bugünün listesinde kalır',
      ],
      shot: 'web/home-light.jpg',
      shotDark: 'web/home-dark.jpg',
      alt:
        'Web üzerinde AllisWell ana sayfası: geciken ve bugünkü gruplar, proje rozetleri, ' +
        'etiketler ve ay takvimi',
    },
    {
      id: 'board',
      eyebrow: 'Pano',
      title: 'Aynı görevler, kanban olarak',
      body:
        'Açık, devam eden, bekleyen, tamamlanan; ya da işinizde gerçekten hangi durumlar varsa ' +
        'onlar. Sütunları gizlemek ve sıralamak size kalmış; her kart projesini, etiketlerini, ' +
        'önceliğini ve tekrar rozetini korur.',
      points: [
        'Sütun düzeniniz cihaz başına hatırlanır',
        'Gizlenen durumlar taşıma hedefi olarak erişilebilir kalır',
        'Ayrı bir liste değil: aynı veri, yeniden dizilmiş',
      ],
      shot: 'web/board.jpg',
      alt: 'AllisWell pano görünümü: açık, devam eden, bekleyen ve tamamlanan sütunları',
    },
    {
      id: 'alarms',
      eyebrow: 'Hatırlatıcılar',
      title: 'Sizi toplantıdan çıkaran bir hatırlatıcı',
      body:
        'Sıradan hatırlatıcılar tam dakikasında gelir. Acil olanlar alarm gibi çalar; sessiz ' +
        'modda da, Odak modunda da; ve siz onaylayana kadar zincirleme geri gelir.',
      points: [
        'Tam olarak ne zaman yeniden çalacağını söyleyen erteleme seçenekleri',
        'Bir görevin alarmlarını, görevi tamamlamadan susturun',
        'Kendi zil sesiniz, ya da yüklediğiniz bir ses',
        'Kilit ekranında görevin metnini gizleyen bir gizlilik modu',
      ],
      shot: 'web/reminders.jpg',
      alt: 'AllisWell hatırlatıcı ayarları: alarm profili, yeniden uyarı zinciri, ses kitaplığı',
    },
    {
      id: 'recurrence',
      eyebrow: 'Tekrarlar',
      title: "Ayın 31'ini isteyin, Şubat cevap versin",
      body:
        "Her gün, her iş günü, ayın son günü, ayın 2. salısı, 22'sinden sonraki ilk pazartesi. " +
        'Bir ayda olmayan bir gün seçin; AllisWell en yakın gerçek güne çeker, Google Takvim ' +
        'ise o ayı tamamen atlar.',
      points: [
        'Canlı "sonraki 5" önizlemesi günleri siz onaylamadan gösterir',
        'Tekrarlar gerçek görevlerdir: aramada, takvimde ve widget’ta görünür',
        'Birini düzenlemek ne kadar ileri gideceğini sorar: bu, bu ve sonrakiler, ya da hepsi',
        'Ya da tamamladıktan N gün, hafta veya ay sonra tekrarlar: su filtresi, son değişimden 90 gün sonra',
      ],
      shot: 'web/home-dark.jpg',
      alt: 'AllisWell’de tekrarlayan bir görev, liste satırında tekrar rozetiyle',
    },
    {
      id: 'notes',
      eyebrow: 'Notlar ve dosyalar',
      title: 'İşin belge tarafı',
      body:
        'Yazarken canlı sözdizimi gösteren Markdown notlar ve gerçek bir okuma görünümü: ' +
        'tablolar, görev listeleri, KaTeX, Mermaid. Satır içi görseller, görevlere ve projelere ' +
        'bağlantılar, .md ya da PDF olarak dışa aktarma. Her şeye dosya ekleyin, hepsini iç içe ' +
        'klasörlü bir Dosyalar bölümünde gezin.',
      points: [
        'Bir projenin README notu, projenin genel bakış sayfası olur',
        'Ekler doğrudan Cloudflare R2 ya da herhangi bir S3’e gider; baytlar API’den geçmez',
        'Sabitle, arşivle, kart ızgarası ya da liste',
      ],
      shot: 'web/notes.jpg',
      alt: 'AllisWell Notlar: sabitlenmiş notlar, proje bağlantıları, README filtresi',
    },
    {
      id: 'markdown',
      eyebrow: 'Notlar',
      title: 'Bir metin kutusu değil, bir Markdown çalışma alanı',
      body:
        'Notlar GitHub tarzı Markdown’ı düzgün gösterir: hizalı tablolar, görev listeleri, ' +
        'uyarı kutuları, gerçek matematik, renkli kod, diyagram olarak çizilen Mermaid ' +
        'diyagramları. Tek belge, iki bakış: okuma görünümü ve yazarken canlı sözdizimli kaynak.',
      points: [
        'Kendi bilgisayarınızdan bir .md dosyası açın, düzenleyin, aynı dosyaya geri kaydedin',
        'Dosya asla arkanızdan yazılmaz; başka bir şey değiştirdiyse ne olacağına siz karar verirsiniz',
        'Ana hat, katlama, bul ve değiştir, komut paleti ve her yerde eğik çizgi komutları',
      ],
      ratio: '1440 / 900',
      shot: 'web/project-readme.jpg',
      alt:
        'AllisWell’de bir projenin README’si, Markdown’ı belge olarak çizilmiş: başlıklar, bir ' +
        'tablo, bir görev listesi ve bir alıntı',
    },
    {
      id: 'files',
      eyebrow: 'Dosyalar',
      title: 'Klasörler, ve her yere eklenmiş her şey',
      body:
        'İç içe klasörlü, çalışma alanı genelinde bir dosya yöneticisi; artı her projede bir ' +
        'Dosyalar sekmesi ve her görevde bir Ekler bölümü.',
      points: [
        'Ön imzalı yüklemeler: sizin depolamanız, sizin kovanız, sizin faturanız',
        'Kaynaklar görünümü her dosyanın nereye eklendiğini gösterir',
        'Yerelde MinIO, üretimde R2 ile çalışır',
      ],
      shot: 'web/files.jpg',
      alt: 'AllisWell Dosyalar bölümü: klasörler ve yüklenmiş belgeler',
    },
    {
      id: 'search',
      eyebrow: 'Arama',
      title: 'Aksanları önemsemeyen arama',
      body:
        '"muller" yazın, Müller’i bulun. "cafe" yazın, café’yi bulun. Başlık → etiket → gövde ' +
        'sırasıyla, cihazdaki veri kopyası üzerinde çalışır; anında cevap verir, internet ' +
        'olmadan da çalışır.',
      points: [
        'Latin alfabelerinde büyük-küçük harf ve aksan duyarsız: ß, ñ, å, ø, ł, č ve diğerleri',
        'Veritabanı motorlarının yanlış yaptığı harfleri doğru ele alır; sonuç sunucunuzun karşılaştırma ayarına bağlı değildir',
        'Çevrimdışı, çünkü dizin yereldir',
      ],
      shot: 'web/search.jpg',
      alt: 'AllisWell notlarında "muller" araması "Kickoff at Café Müller" notunu buluyor',
    },
    {
      id: 'widget',
      eyebrow: 'Ana ekran',
      title: 'Gününüz, hiçbir şeyin kilidini açmadan',
      body:
        'Widget, ana sayfanın gruplarını aynen yansıtır: geciken, tarihsiz, bugün; üstte tarih, ' +
        'sistem saati ve bugünün gerçekten kaç görev taşıdığı. Uygulamayla aynı veriyi okur, ' +
        'kilit açmadan.',
      points: [
        'Gerçekten işleyen bir saat; son yenilemede donmuş bir sayı değil',
        'Sayı, bugün üzerinizde olan iştir: geciken artı bugün vadesi gelen; sıfırken gizli',
        'iPhone ve Android, açık ve koyu temada, aynı görev verisinden',
      ],
      frame: 'phone',
      ratio: '1320 / 2868',
      shot: 'ios/12-widget.jpg',
      shotDark: 'ios/13-widget-dark.jpg',
      alt:
        'iPhone ana ekranında AllisWell widget’ı: başlıkta tarih ve sistem saati, altında ' +
        'bugünün açık görev sayısı, sonra geciken, tarihsiz ve bugünkü görevler',
    },
  ],

  recurrence: {
    eyebrow: 'Tekrar',
    title: '"Ayın 31’i" ay sonu demek olmalı',
    lede:
      'Aylık bir görevi ayın 31’ine kurun; RFC 5545’i harfiyen izleyen bir takvim, 31’i ' +
      'olmayan her ayı düpedüz atlar. Kiranız Şubat’ı atlamaz.',
    note:
      'AllisWell son gerçek güne geri çeker; değer değer, ve sonuç bir kümedir: 28 günlük ' +
      'Şubat’ta 23–29 gibi bir pencere 28’i iki kez üretmek yerine tek güne iner.',
    rule: 'Kural: her ay 31. gün',
    columns: { month: 'Ay', them: 'RFC 5545 / Google', us: 'AllisWell' },
    skipped: '— atlandı —',
    months: [
      { label: 'Aralık', them: '31 Ara', us: '31 Ara' },
      { label: 'Ocak', them: '31 Oca', us: '31 Oca' },
      { label: 'Şubat', them: null, us: '28 Şub' },
      { label: 'Mart', them: '31 Mar', us: '31 Mar' },
      { label: 'Nisan', them: null, us: '30 Nis' },
    ],
  },

  mobile: {
    eyebrow: 'Tek kod tabanı',
    title: 'Aynı uygulama, neredeyseniz orada',
    lede:
      'iPhone, Android, tarayıcı; macOS, Windows ve Linux için yerel derlemeler. Tek bir ' +
      'Flutter kod tabanından, her birinde yerel bir veritabanıyla.',
    shots: [
      {
        src: '/shots/ios/01-home.jpg',
        caption: 'Ana sayfa — iPhone',
        alt: 'iPhone’da AllisWell ana sayfası, ay takvimi ve geciken görevlerle',
      },
      {
        src: '/shots/ios/07-task-detail-repeat.jpg',
        caption: 'Tekrarlayan bir görev',
        alt: 'iPhone’da görev detayı: acil alarm, "her ay 31. gün" tekrar kuralı, vade 30 Eylül',
      },
      {
        src: '/shots/ios/08-repeat-dialog.jpg',
        caption: 'Sonraki beş gün',
        alt: 'iPhone’da Tekrar penceresi, sonraki beş tekrarın canlı önizlemesiyle',
      },
      {
        src: '/shots/android/01-home.jpg',
        caption: 'Ana sayfa — Android',
        alt: 'Bir Android telefonda AllisWell ana sayfası',
      },
      {
        src: '/shots/android/09-alarm-ring.jpg',
        caption: 'Android’de bir alarm',
        alt: 'Android’de AllisWell’in tam ekran acil hatırlatıcısı, Onayla düğmesi ve erteleme seçenekleriyle',
      },
      {
        src: '/shots/android/04-projects.jpg',
        caption: 'Projeler — Android',
        alt: 'Bir Android telefonda AllisWell Projeler ekranı',
      },
    ],
  },

  ai: {
    eyebrow: 'Yapay zekâ · tamamen isteğe bağlı',
    title: 'Bir modeli kullanmanın iki dürüst yolu; ve sıfır da bir seçenek',
    lede:
      'Kayıt tutmak hiç yapay zekâ olmadan çalışır. İstediğinizde de size hiçbir şey yeniden ' +
      'satılmaz, hiçbir şey sizin verinizle eğitilmez.',
    tracks: [
      {
        title: 'AllisWell’i Claude ya da ChatGPT’ye ekleyin',
        body:
          'AllisWell uzak bir MCP sunucusudur. Zaten ödediğiniz aboneliğe bağlayın ve gününüzü ' +
          'zaten kullandığınız asistanın içinden sorun.',
        points: [
          'PKCE ile OAuth 2.1: dinamik kayıt ve istemci metadata belgeleri, Claude’un her seçeneği çalışır',
          'Önce-oku araçları; silme aracı yok, hiç olmayacak',
          'Kendi sunucusuna kuranlar dizin listesi gerektirmeyen kendi bağlayıcı adresini alır',
        ],
        link: { label: 'Bağlayıcı adresi ve kurulum', href: '/tr#mcp' },
      },
      {
        title: 'Kendi anahtarınızı getirin',
        body:
          'Anthropic, OpenAI, Gemini, OpenRouter; ya da hiçbir şeyin makineden çıkmadığı yerel ' +
          'bir Ollama. Görevlerinizle sohbet edin, basılı tutup birini sesle oluşturun, ya da ' +
          'herhangi bir metni uygulamaya paylaşın.',
        points: [
          'Ses cihazda yazıya dökülür: sesiniz cihazdan çıkmaz, yalnız metin çıkar',
          'Model yazma aracı almaz; önerir, siz tek dokunuşla onaylarsınız',
          'Onay ekranı her sağlayıcının gerçek veri politikasını söyler; sizinle eğitim yapanlar dahil',
        ],
        link: {
          label: 'Yapay zekâ burada nasıl çalışır',
          href: `${DOCS_URL}/AI.md`,
        },
      },
    ],
    foot:
      'İlgilenmiyor musunuz? Kapalı bırakın. AllisWell’in yapay zekâ hesabı yoktur, varsayılan ' +
      'olarak hiçbir yere hiçbir şey göndermez ve her kayıt yüzeyi modelsiz çalışır.',
  },

  mcp: {
    eyebrow: 'MCP bağlayıcısı',
    title: 'Gününüzü Claude’a ya da ChatGPT’ye sorun',
    lede:
      'AllisWell uzak bir MCP sunucusudur. Zaten ödediğiniz asistana tek bir adres ' +
      'yapıştırın, bir kez giriş yapın; görevlerinizi ve notlarınızı okuyabilir, onayınızla ' +
      'yenilerini ekleyip bitirebilir.',
    urlLabel: 'alliswell.space hesapları için bağlayıcı adresi',
    url: MCP_URL,
    selfHost:
      'Kendi sunucunuz mu var? Adresiniz API_PUBLIC_URL değerinizin sonuna /mcp eklenmiş ' +
      'hâlidir; uygulama onu Ayarlar → Entegrasyonlar altında kopyalama düğmesiyle gösterir.',
    clients: [
      {
        name: 'Claude',
        note: 'Free, Pro ve Max',
        steps: [
          'Ayarlar (Settings) → Connectors → Add custom connector',
          'Yukarıdaki adresi yapıştırın, Add ve ardından Connect deyin',
          'AllisWell e-posta adresiniz ve parolanızla giriş yapın',
        ],
      },
      {
        name: 'Claude Team ve Enterprise',
        note: 'Bir Owner bir kez ekler',
        steps: [
          'Owner: Organization settings → Connectors → Add custom connector, yukarıdaki adresle',
          'Her OAuth seçeneği çalışır; girilecek bir client ID ya da secret yoktur',
          'Her üye: Settings → Connectors → Connect, kendi hesabıyla',
        ],
      },
      {
        name: 'ChatGPT',
        note: 'Plus, Pro ve Business',
        steps: [
          'Ayarlar → Apps & Connectors → Advanced settings → Developer mode',
          'Yukarıdaki adresle ve OAuth ile bir bağlayıcı oluşturun',
          'Giriş yapıp onaylayın; Claude’dakiyle aynı',
        ],
      },
    ],
    promptsTitle: 'Sonra sadece sorun',
    prompts: [
      'Bugün gecikmiş neyim var?',
      'Önümüzdeki cumaya Ayak işleri projesine acil bir pasaport yenileme görevi ekle',
      'Tadilat notlarımı özetle ve açık görevleri listele',
    ],
    safety:
      'Her yazma işlemi önce onayınızı ister, yapay zekânın her değişikliği işlem günlüğüne ' +
      'düşer ve hiç silme aracı yoktur.',
    link: { label: 'Kurulum rehberi ve sorun giderme', href: MCP_GUIDE_URL },
    copyLabel: 'Kopyala',
    copiedLabel: 'Kopyalandı',
  },

  api: {
    eyebrow: 'REST API',
    title: 'Uygulamanın yaptığı her şeyi betikleriniz de yapabilir',
    lede:
      'Ayarlar’dan kişisel bir API anahtarı üretin; bütün yüzey açılır: görevler, notlar, ' +
      'projeler, dosyalar, hatırlatıcılar. Düz bearer kimlik doğrulama, OAuth dansı yok, ' +
      'kurulacak SDK yok. Bir cron işi üç satır.',
    // i18n-same — it is a shell command, not prose
    command: `export ALLISWELL_KEY="awk_…"     # Settings -> API access and management

curl -X POST "https://api.alliswell.space/api/v1/workspaces/$WS/tasks" \\
  -H "Authorization: Bearer $ALLISWELL_KEY" \\
  -H 'Content-Type: application/json' \\
  -d '{"title": "Pay the electricity bill", "isUrgent": true}'`,
    points: [
      'Her uç nokta parametreleri, örnek istek ve örnek yanıtıyla belgelenmiş; sunucunun kendi şemalarından üretildiği için sapamaz',
      'Bir anahtar tek bir çalışma alanına bağlıdır; hesabınızı asla silemez, yapay zekâ sağlayıcı anahtarlarınıza dokunamaz, yeni anahtar üretemez, şifrenizi değiştiremez',
      'Notlar ve görevler için toplu içe ve dışa aktarma, üstelik Todoist ve TickTick dışa aktarımları olduğu gibi okunur; taşınmak bir destek talebi değil, bir betiktir',
    ],
    link: { label: 'API belgelerini okuyun', href: '/docs/api' },
    secondary: {
      label: 'Postman koleksiyonu',
      href: '/downloads/alliswell.postman_collection.json',
    },
    terminalTitle: 'cron işiniz',
    copyLabel: 'Kopyala',
    copiedLabel: 'Kopyalandı',
  },

  switchFrom: {
    eyebrow: 'Taşınmak',
    title: 'Todoist ya da TickTick’ten geçin',
    lede:
      'Görevlerinizi yanınızda getirin. Bıraktığınız uygulamadan dışa aktarın, dosyayı ' +
      'Ayarlar › Veri › İçe aktar’da seçin ve hiçbir şey yazılmadan önce neyin geleceğine bakın.',
    steps: [
      {
        title: 'Dışa aktarın',
        body:
          'Todoist: Ayarlar › Yedekler ya da bir projenin CSV olarak dışa aktarımı. TickTick: ' +
          'web’de Ayarlar › Yedekleme ve İçe Aktarma › Yedek oluştur.',
      },
      {
        title: 'Önizleyin',
        body:
          'Görevler, tekrarlayan görevler, alt maddeler, projeler ve etiketler sayılır; tam ' +
          'taşınamayan her şey geldiği satırla birlikte listelenir.',
      },
      {
        title: 'İçe aktarın',
        body:
          'Aynı dosyayı sonra yeniden içe aktarsanız da hiçbir şey çoğalmaz. Sildiğiniz görev ' +
          'silinmiş kalır.',
      },
    ],
    mapping: [
      'Projeler ve listeler proje olur; etiketler, bölümler ve pano sütunları etiket olur',
      'Alt görevler kontrol listesi maddesi olur; p1–p4 öncelikleri yüksek, orta, düşük ve yok olur',
      'Bitiş tarihleri saatini ve saat dilimini korur; kural birebir karşılanıyorsa tekrarlar AllisWell tekrarına dönüşür, karşılanmıyorsa açıklamada kalır',
      'İçe aktarılan görevler asla acil alarm olarak çalmaz; tamamlanmış görevler isteğe bağlıdır',
    ],
    note: 'Apple Anımsatıcılar’ın dışa aktarma dosyası yok, bu yüzden onun için içe aktarıcı yok.',
    link: {
      label: 'Aynı içe aktarma tek bir API çağrısıyla',
      href: '/docs/api',
    },
  },

  comparison: {
    eyebrow: 'Dürüst karşılaştırma',
    featureHeading: 'Özellik',
  },

  selfHost: {
    eyebrow: 'Kendi sunucunuzda',
    // i18n-same — it is a shell command, not prose
    command: `curl -O https://raw.githubusercontent.com/mahirozdin/alliswell/main/docker-compose.selfhost.yml
curl -o .env https://raw.githubusercontent.com/mahirozdin/alliswell/main/.env.selfhost.example

echo "JWT_ACCESS_SECRET=$(openssl rand -hex 32)"  >> .env
echo "JWT_REFRESH_SECRET=$(openssl rand -hex 32)" >> .env
nano .env            # your domains + database passwords

docker compose -f docker-compose.selfhost.yml up -d`,
    terminalTitle: 'sunucunuz',
    copyLabel: 'Kopyala',
    copiedLabel: 'Kopyalandı',
  },

  download: {
    eyebrow: 'Edinin',
    title: 'Tarayıcınızda, telefonunuzda ve masaüstünüzde',
    lede:
      'Web uygulaması yayında ve eksiksiz: kaydolun, sahip olduğunuz her cihazda çalışsın. ' +
      'Android uygulaması Google Play’de, iPhone uygulaması App Store’da; ikisi de ücretsiz. ' +
      'Windows ve Linux sürümleri her sürüme ekli; macOS kaynaktan derlenir.',
    web: {
      title: 'Web uygulaması',
      status: 'Yayında',
      body:
        'Tam uygulama alliswell.space/app adresinde; çevrimdışı çalışır, yüklenebilir, indirecek ' +
        'bir şey yok.',
      cta: { label: 'alliswell.space/app’i aç', href: APP_URL },
    },
    stores: [
      {
        name: 'Google Play',
        status: 'Yayında',
        body:
          'Android uygulaması mağazada: alarm gücünde hatırlatıcılar, çevrimdışı öncelikli ' +
          'eşitleme ve ana ekran widget’ı dahil.',
        icon: 'android',
        cta: { label: "Google Play'den indir", href: PLAY_URL },
      },
      {
        name: 'App Store',
        status: 'Yayında',
        body:
          'iPhone uygulaması mağazada: aynı alarm gücünde hatırlatıcılar, çevrimdışı öncelikli ' +
          'eşitleme ve ana ekran widget’ı.',
        icon: 'apple',
        cta: { label: "App Store'dan indir", href: APP_STORE_URL },
      },
      {
        name: 'Windows',
        status: 'İndir',
        body:
          'Windows 10 ve 11, 64 bit: zip’i açın, alliswell.exe’yi çalıştırın. Henüz kod imzalı ' +
          'değil, bu yüzden SmartScreen bir kez sorar: Daha fazla bilgi › Yine de çalıştır.',
        icon: 'windows',
        cta: { label: 'Windows için indir (.zip)', href: WINDOWS_DOWNLOAD_URL },
      },
      {
        name: 'Linux',
        status: 'İndir',
        body:
          '64 bit: arşivi açın, ./alliswell’i çalıştırın. GTK 3, libsecret ve GStreamer ister; ' +
          'çoğu masaüstünde zaten vardır.',
        icon: 'linux',
        cta: { label: 'Linux için indir (.tar.gz)', href: LINUX_DOWNLOAD_URL },
      },
    ],
    selfHostNote: 'Aynı uygulamayı kendi sunucunuzda da çalıştırabilirsiniz.',
    comingSoon: 'Yakında',
  },

  footer: {
    blurb:
      'Kaynak kodu erişilebilir, kendi sunucunuza kurulabilen görevler, notlar ve alarm gücünde ' +
      'hatırlatıcılar. Bireysel kullanım için ücretsiz. Açıkta, her seferinde bir görev ' +
      'olarak geliştiriliyor.',
    privacyLabel: 'Gizlilik',
    supportLabel: 'Destek',
    starsWord: 'yıldız',
    forksWord: 'çatal',
  },
};
