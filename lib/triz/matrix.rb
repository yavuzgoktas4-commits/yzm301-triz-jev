# frozen_string_literal: true

module Triz
  # Software engineering adaptation of Altshuller's TRIZ Contradiction Matrix.
  #
  # Key conventions:
  # - Catalog IDs (parameters and principles) are canonical String keys
  #   (e.g. "latency_speed", "other") to align cleanly with JSON/CLI boundaries.
  # - Record metadata fields inside each entry use Symbol keys (e.g. :id, :name).
  module Matrix
    OTHER_ID = "other"

    def self.deep_freeze(value)
      case value
      when Hash
        value.each_value { |item| deep_freeze(item) }
        value.freeze
      when Array
        value.each { |item| deep_freeze(item) }
        value.freeze
      else
        value.freeze
      end
    end
    private_class_method :deep_freeze

    # İyileştirilecek 5 Problem Parametresi + "other" (6. seçenek)
    IMPROVING_PARAMETERS = deep_freeze(
      {
        "latency_speed" => {
          id: "latency_speed",
          name: "Hız / Yanıt Süresi",
          triz_reference: "TRIZ #9 Hız",
          description: "API yanıt sürelerini, sorgu gecikmesini ve uçtan uca işlem hızını iyileştirme."
        },
        "code_review_throughput" => {
          id: "code_review_throughput",
          name: "Kod İnceleme / Code Review Hızı",
          triz_reference: "TRIZ #39 Üretkenlik",
          description: "Özellik geliştirme, yapay zeka destekli kod üretimi ve PR inceleme akış hızını artırma."
        },
        "code_reuse_modularity" => {
          id: "code_reuse_modularity",
          name: "Kod Tekrarını Azaltma ve Modülerlik",
          triz_reference: "TRIZ #35 Uyarlanabilirlik",
          description: "Bileşenlerin yeniden kullanılabilirliğini, DRY prensibini ve modüler esnekliği artırma."
        },
        "memory_resource_efficiency" => {
          id: "memory_resource_efficiency",
          name: "Bellek ve Kaynak Verimliliği",
          triz_reference: "TRIZ #19 Enerji/Kaynak Tüketimi",
          description: "RAM, CPU ve altyapı kaynak tüketimini azaltarak sistem verimliliğini artırma."
        },
        "system_reliability" => {
          id: "system_reliability",
          name: "Hata Toleransı ve Kararlılık",
          triz_reference: "TRIZ #27 Güvenilirlik",
          description: "Kesinti riskini azaltma, hata izolasyonu sağlama ve sistem kararlılığını yükseltme."
        },
        OTHER_ID => {
          id: OTHER_ID,
          name: "Listede uygun aday yok",
          triz_reference: "Fail-Closed / Kapsam Dışı",
          description: "İyileştirilmek istenen problem mevcut 5 parametreyle güvenilir biçimde eşleşmiyor."
        }
      }
    )

    # Bozulan 5 Çelişki Parametresi + "other" (6. seçenek)
    WORSENING_PARAMETERS = deep_freeze(
      {
        "technical_mastery_review_bottleneck" => {
          id: "technical_mastery_review_bottleneck",
          name: "Code Review Darboğazı ve Teknik Hakimiyet Kaybı",
          description: "Yüksek değişiklik hacminin inceleme kuyruğunu tıkaması ve ekibin koda hakimiyetini yitirmesi."
        },
        "external_dependency_risk" => {
          id: "external_dependency_risk",
          name: "Dış Kütüphane Bağımlılığı ve Sürüm Kırılganlığı",
          description: "Üçüncü parti paket güncellemelerinin veya API değişimlerinin projeyi kırması."
        },
        "memory_overhead_stale_cache" => {
          id: "memory_overhead_stale_cache",
          name: "RAM Şişmesi ve Önbellek Veri Bayatlaması",
          description: "Önbellek kullanımının bellek baskısı yaratması veya tutarsız/bayat veri servis etmesi."
        },
        "architectural_complexity" => {
          id: "architectural_complexity",
          name: "Mimari Karmaşıklık ve Hata Ayıklama Zorluğu",
          description: "Ek katmanların ve dağıtık bileşenlerin sistemin anlaşılmasını ve hata ayıklanmasını zorlaştırması."
        },
        "deployment_latency" => {
          id: "deployment_latency",
          name: "Deploy / Yayınlama Hızı Kaybı",
          description: "Derleme, test ve yayınlama süreçlerinin uzayarak canlıya çıkışı yavaşlatması."
        },
        OTHER_ID => {
          id: OTHER_ID,
          name: "Listede uygun aday yok",
          description: "Bozulan çelişki parametresi mevcut 5 adaydan hiçbiriyle güvenilir biçimde eşleşmiyor."
        }
      }
    )

    # 5 TRIZ Çözüm İlkesi + "other"
    SOLUTION_PRINCIPLES = deep_freeze(
      {
        "caching_memoization" => {
          id: "caching_memoization",
          name: "Önbellekleme ve Ön-Hesaplama",
          triz_reference: "TRIZ İlke 10: Önceden Eylem",
          description: "Sık istenen veya maliyetli sonuçları önceden hesaplayıp kontrollü geçersizleştirme ile sunma.",
          tactics: [
            "Sıcak sorgular için TTL ve LRU sınırlı önbellek katmanı ekleyin.",
            "Ağır rapor veya toplamları yazma anında (materialized view / ön-hesaplama) hazırlayın.",
            "Önbellek anahtarlarını sürümleyerek bayat veri riskini kontrol altına alın."
          ]
        },
        "staged_ai_human_gates" => {
          id: "staged_ai_human_gates",
          name: "Kademeli Doğrulama ve Risk Bazlı İnsan Kapısı",
          triz_reference: "TRIZ İlke 11: Önceden Yastıklama",
          description: "Otomatik kalite kapılarıyla düşük riskli değişimleri süzüp insan incelemesini yüksek riskli kodlara odaklama.",
          tactics: [
            "PR'ları değişiklik etki alanına göre düşük/orta/yüksek risk olarak sınıflandırın.",
            "Statik analiz, tip/sözleşme testleri ve güvenlik kontrollerini insan incelemesinden önce koşun.",
            "Mimari ve kritik iş mantığı değişikliklerinde zorunlu insan onay kapısı (CODEOWNERS) uygulayın."
          ]
        },
        "adapter_dependency_inversion" => {
          id: "adapter_dependency_inversion",
          name: "Arayüz Soyutlama ve Adaptör İzolasyonu",
          triz_reference: "TRIZ İlke 2: Çıkarma",
          description: "Dış bağımlılıkları ince bir adaptör arkasına izole ederek çekirdek iş mantığını sürüm kırılmalarından ayırma.",
          tactics: [
            "Çekirdek domain kodunun dış kütüphaneyi doğrudan çağırmasını engelleyen dahili bir arayüz tanımlayın.",
            "Dış pakete özgü tüm veri tiplerini ve çağrıları tek bir adaptör sınıfında toplayın.",
            "Adaptör için sözleşme testleri yazarak sürüm yükseltmelerini tek noktadan doğrulayın."
          ]
        },
        "async_event_partitioning" => {
          id: "async_event_partitioning",
          name: "Asenkron Kuyruk ve Olay Tabanlı Ayrıştırma",
          triz_reference: "TRIZ İlke 1: Bölme",
          description: "Uzun süren işleri ana istek-yanıt akışından ayırarak kuyruk ve bağımsız işleyicilere bölme.",
          tactics: [
            "Kullanıcının anında beklemesi gerekmeyen işlemleri arka plan iş kuyruğuna aktarın.",
            "İdempotent mesaj işleyicileri ve geri deneme (retry + dead-letter queue) mekanizması kurun.",
            "Büyük tekil işlemleri küçük, izole ve gözlemlenebilir olay adımlarına bölün."
          ]
        },
        "parallel_sharding" => {
          id: "parallel_sharding",
          name: "Paralelleştirme ve Yatay Bölümleme",
          triz_reference: "TRIZ İlke 5: Birleştirme",
          description: "Bağımsız iş yüklerini ve veri kümelerini yatay olarak bölüp eşzamanlı çalıştırarak darboğazları aşma.",
          tactics: [
            "Bağımsız test/derleme veya veri işleme adımlarını paralel worker'lara dağıtın.",
            "Büyük veri tablolarını veya iş yüklerini kiracı/anahtar bazında parçalayın (sharding).",
            "Kuyruk ve işlem düğümleri için eşzamanlılık sınırları (backpressure) belirleyin."
          ]
        },
        OTHER_ID => {
          id: OTHER_ID,
          name: "Listede uygun çözüm yok",
          triz_reference: "Fail-Closed / Özel Mimari Tasarım",
          description: "Bu çelişki mevcut 5 TRIZ ilkesinin kapsamı dışında; özel mimari analiz ve tasarım gerekir.",
          tactics: [
            "Problemi alt bileşenlere ayırıp ölçülebilir darboğaz metrikleri toplayın.",
            "Standart TRIZ yazılım şablonları yerine domain'e özgü mimari karar kaydı (ADR) oluşturun."
          ]
        }
      }
    )

    # Hazır 3 Yazılım Mühendisliği Senaryosu
    EXAMPLE_SCENARIOS = deep_freeze(
      [
        {
          id: "ai_code_review_bottleneck",
          number: 1,
          title: "AI Kod Üretimi ve Code Review Darboğazı",
          problem: "AI ile günde 10.000 satır kod üretiyoruz, code review darboğaz oldu",
          expected_improving: "code_review_throughput",
          expected_worsening: "technical_mastery_review_bottleneck",
          expected_principle: "staged_ai_human_gates"
        },
        {
          id: "slow_api_latency",
          number: 2,
          title: "Yavaş API Yanıt Süreleri",
          problem: "Uygulamam çok yavaş, API yanıtları gecikiyor",
          expected_improving: "latency_speed",
          expected_worsening: "architectural_complexity",
          expected_principle: "caching_memoization"
        },
        {
          id: "external_dependency_breakage",
          number: 3,
          title: "Dış Kütüphane Bağımlılığı ve Güncelleme Sorunu",
          problem: "Kod tekrarını azaltmak için dış kütüphane ekledik ama bağımlılık/güncelleme sorunu çıktı",
          expected_improving: "code_reuse_modularity",
          expected_worsening: "external_dependency_risk",
          expected_principle: "adapter_dependency_inversion"
        }
      ]
    )

    # 5x5 Yazılım Mühendisliği TRIZ Çelişki Matrisi Kuralları
    CONTRADICTION_RULES = deep_freeze(
      [
        # --- latency_speed ---
        {
          improving: "latency_speed",
          worsening: "technical_mastery_review_bottleneck",
          principle: "caching_memoization",
          weight: 90,
          rationale: "Karmaşık düşük seviye optimizasyonlar yerine anlaşılır önbellekleme ile inceleme yükünü düşük tutar."
        },
        {
          improving: "latency_speed",
          worsening: "technical_mastery_review_bottleneck",
          principle: "staged_ai_human_gates",
          weight: 80,
          rationale: "Performans odaklı değişiklikleri otomatik benchmark kapılarıyla doğrulayarak inceleme darboğazını azaltır."
        },
        {
          improving: "latency_speed",
          worsening: "external_dependency_risk",
          principle: "caching_memoization",
          weight: 95,
          rationale: "Dış servis yanıtlarını önceden önbelleğe alarak hem gecikmeyi hem dış bağımlılık etkisini azaltır."
        },
        {
          improving: "latency_speed",
          worsening: "external_dependency_risk",
          principle: "adapter_dependency_inversion",
          weight: 85,
          rationale: "Yavaş dış kütüphaneyi adaptör arkasında izole ederek hızlı alternatifle değişimi kolaylaştırır."
        },
        {
          improving: "latency_speed",
          worsening: "memory_overhead_stale_cache",
          principle: "async_event_partitioning",
          weight: 95,
          rationale: "Ağır işi istek döngüsünden ayırarak büyük ve bayatlayan RAM önbelleklerine bağımlı olmadan hız kazandırır."
        },
        {
          improving: "latency_speed",
          worsening: "memory_overhead_stale_cache",
          principle: "parallel_sharding",
          weight: 85,
          rationale: "Çalışma kümesini yatay parçalara bölerek tek düğümdeki RAM şişmesini önlerken yanıt süresini düşürür."
        },
        {
          improving: "latency_speed",
          worsening: "memory_overhead_stale_cache",
          principle: "caching_memoization",
          weight: 75,
          rationale: "Sıkı TTL ve sınırlı boyutlu ön-hesaplama ile önbellek bayatlaması kontrollü biçimde yönetilebilir."
        },
        {
          improving: "latency_speed",
          worsening: "architectural_complexity",
          principle: "caching_memoization",
          weight: 100,
          rationale: "Mimariyi dağıtık servislere bölmeden, düşük karmaşıklıklı ön-hesaplama ve önbellekleme ile hızlı kazanım sağlar."
        },
        {
          improving: "latency_speed",
          worsening: "architectural_complexity",
          principle: "async_event_partitioning",
          weight: 80,
          rationale: "Yalnızca en ağır işlemleri net bir kuyruk sınırıyla ayırarak uçtan uca gecikmeyi düşürür."
        },
        {
          improving: "latency_speed",
          worsening: "architectural_complexity",
          principle: "parallel_sharding",
          weight: 70,
          rationale: "Benzer iş parçacıklarını paralel koşturarak ek soyutlama katmanları olmadan işlem süresini kısaltır."
        },
        {
          improving: "latency_speed",
          worsening: "deployment_latency",
          principle: "caching_memoization",
          weight: 95,
          rationale: "Çalışma zamanı ve derleme ön-hesaplamalarıyla dağıtım hattını ağırlaştırmadan hız artışı sağlar."
        },
        {
          improving: "latency_speed",
          worsening: "deployment_latency",
          principle: "parallel_sharding",
          weight: 80,
          rationale: "Hem canlı iş yükünü hem CI/CD adımlarını paralel çalıştırarak yayınlama süresini korur."
        },

        # --- code_review_throughput ---
        {
          improving: "code_review_throughput",
          worsening: "technical_mastery_review_bottleneck",
          principle: "staged_ai_human_gates",
          weight: 100,
          rationale: "Yüksek hacimli kodu risk seviyesine göre kademeli kapılardan geçirerek insan hakimiyetini kritik kararlara odaklar."
        },
        {
          improving: "code_review_throughput",
          worsening: "technical_mastery_review_bottleneck",
          principle: "adapter_dependency_inversion",
          weight: 70,
          rationale: "Net arayüz sınırları sayesinde her PR'ın etki yüzeyini daraltarak inceleme bilişsel yükünü azaltır."
        },
        {
          improving: "code_review_throughput",
          worsening: "technical_mastery_review_bottleneck",
          principle: "async_event_partitioning",
          weight: 60,
          rationale: "Büyük değişiklikleri küçük ve bağımsız parçalara bölerek inceleme kuyruğundaki tıkanmayı azaltır."
        },
        {
          improving: "code_review_throughput",
          worsening: "external_dependency_risk",
          principle: "adapter_dependency_inversion",
          weight: 95,
          rationale: "Hızlı üretilen kodun dış paketlere doğrudan bağlanmasını engelleyerek sürüm kırılmalarını sınırlar."
        },
        {
          improving: "code_review_throughput",
          worsening: "external_dependency_risk",
          principle: "staged_ai_human_gates",
          weight: 85,
          rationale: "Yeni bağımlılık ekleyen PR'ları otomatik güvenlik/lisans taraması ve zorunlu insan onayına yönlendirir."
        },
        {
          improving: "code_review_throughput",
          worsening: "memory_overhead_stale_cache",
          principle: "staged_ai_human_gates",
          weight: 90,
          rationale: "Hızlı üretilen kodun bellek sızıntısı veya önbellek tutarsızlığı oluşturmasını otomatik yük test kapılarıyla yakalar."
        },
        {
          improving: "code_review_throughput",
          worsening: "memory_overhead_stale_cache",
          principle: "caching_memoization",
          weight: 70,
          rationale: "Standartlaştırılmış ön-hesaplama şablonları kullanarak her geliştiricinin ad-hoc önbellek yazmasını önler."
        },
        {
          improving: "code_review_throughput",
          worsening: "architectural_complexity",
          principle: "staged_ai_human_gates",
          weight: 95,
          rationale: "Mimari kuralları otomatik kontrol kapılarına bağlayarak yüksek kod üretim hızında yapısal bozulmayı engeller."
        },
        {
          improving: "code_review_throughput",
          worsening: "architectural_complexity",
          principle: "adapter_dependency_inversion",
          weight: 85,
          rationale: "Modüller arası sözleşmeleri açık arayüzlerle sabitleyerek hızlı değişikliklerin sistemi karmaşıklaştırmasını önler."
        },
        {
          improving: "code_review_throughput",
          worsening: "deployment_latency",
          principle: "parallel_sharding",
          weight: 95,
          rationale: "Artan PR hacminin test ve derleme adımlarını paralel parçalara bölerek yayınlama süresini kısa tutar."
        },
        {
          improving: "code_review_throughput",
          worsening: "deployment_latency",
          principle: "staged_ai_human_gates",
          weight: 85,
          rationale: "Yalnızca değişen bileşenlere göre kademeli doğrulama çalıştırarak gereksiz CI beklemesini önler."
        },

        # --- code_reuse_modularity ---
        {
          improving: "code_reuse_modularity",
          worsening: "technical_mastery_review_bottleneck",
          principle: "adapter_dependency_inversion",
          weight: 90,
          rationale: "Paylaşılan bileşenleri küçük ve açık sözleşmelerle ayırarak ekibin modüllere hakimiyetini korur."
        },
        {
          improving: "code_reuse_modularity",
          worsening: "technical_mastery_review_bottleneck",
          principle: "staged_ai_human_gates",
          weight: 85,
          rationale: "Ortak modül değişikliklerinde otomatik geriye uyumluluk ve insan onay kapısı uygular."
        },
        {
          improving: "code_reuse_modularity",
          worsening: "external_dependency_risk",
          principle: "adapter_dependency_inversion",
          weight: 100,
          rationale: "Dış kütüphaneyi adaptör arkasına izole ederek kod tekrarını azaltırken sürüm kırılmalarını tek noktada durdurur."
        },
        {
          improving: "code_reuse_modularity",
          worsening: "external_dependency_risk",
          principle: "staged_ai_human_gates",
          weight: 75,
          rationale: "Bağımlılık güncellemelerini sözleşme test kapılarıyla kademeli doğrulayarak sürpriz kırılmaları önler."
        },
        {
          improving: "code_reuse_modularity",
          worsening: "memory_overhead_stale_cache",
          principle: "adapter_dependency_inversion",
          weight: 85,
          rationale: "Durumsuz (stateless) arayüzler tasarlayarak paylaşılan modüllerin gizli bellek/önbellek şişirmesi yaratmasını önler."
        },
        {
          improving: "code_reuse_modularity",
          worsening: "memory_overhead_stale_cache",
          principle: "async_event_partitioning",
          weight: 75,
          rationale: "Ortak veri akışlarını paylaşımlı bellek yerine olay tabanlı mesajlaşmayla ayırır."
        },
        {
          improving: "code_reuse_modularity",
          worsening: "architectural_complexity",
          principle: "adapter_dependency_inversion",
          weight: 95,
          rationale: "Aşırı genelleştirilmiş soyutlamalar yerine sade ve tek sorumluluklu arayüzlerle karmaşıklığı sınırlar."
        },
        {
          improving: "code_reuse_modularity",
          worsening: "architectural_complexity",
          principle: "async_event_partitioning",
          weight: 75,
          rationale: "Modüller arası sıkı senkron çağrı zincirlerini gevşek bağlı olay sınırlarına bölerek debug kolaylığı sağlar."
        },
        {
          improving: "code_reuse_modularity",
          worsening: "deployment_latency",
          principle: "async_event_partitioning",
          weight: 90,
          rationale: "Modülleri bağımsız yayınlanabilir sınırlarla bölerek her küçük değişiklikte tüm sistemin derlenmesini önler."
        },
        {
          improving: "code_reuse_modularity",
          worsening: "deployment_latency",
          principle: "parallel_sharding",
          weight: 80,
          rationale: "Bağımsız modüllerin test ve paketleme adımlarını paralel yürüterek yayınlama gecikmesini azaltır."
        },
        {
          improving: "code_reuse_modularity",
          worsening: "deployment_latency",
          principle: "adapter_dependency_inversion",
          weight: 75,
          rationale: "Sabit arayüz sözleşmeleri sayesinde sadece değişen adaptör katmanının yeniden paketlenmesini sağlar."
        },

        # --- memory_resource_efficiency ---
        {
          improving: "memory_resource_efficiency",
          worsening: "technical_mastery_review_bottleneck",
          principle: "staged_ai_human_gates",
          weight: 85,
          rationale: "Bellek/CPU profilleme eşiklerini otomatik kapılara bağlayarak uzman inceleme darboğazını hafifletir."
        },
        {
          improving: "memory_resource_efficiency",
          worsening: "technical_mastery_review_bottleneck",
          principle: "async_event_partitioning",
          weight: 80,
          rationale: "Karmaşık bellek hileleri yerine net kuyruk tabanlı akış kontrolü ile kaynak tüketimini anlaşılır biçimde düşürür."
        },
        {
          improving: "memory_resource_efficiency",
          worsening: "external_dependency_risk",
          principle: "adapter_dependency_inversion",
          weight: 95,
          rationale: "Ağır kaynak tüketen dış kütüphaneyi soyutlayarak hafif standart kütüphane veya alternatifle değişimi kolaylaştırır."
        },
        {
          improving: "memory_resource_efficiency",
          worsening: "external_dependency_risk",
          principle: "async_event_partitioning",
          weight: 75,
          rationale: "Dış bağımlılık çalışanlarını ayrı süreç/kuyruk sınırına alarak ana sürecin kaynaklarını korur."
        },
        {
          improving: "memory_resource_efficiency",
          worsening: "memory_overhead_stale_cache",
          principle: "async_event_partitioning",
          weight: 95,
          rationale: "Büyük veri yığınlarını bellekte biriktirmek yerine akış/kuyruk parçaları halinde işleyerek RAM şişmesini engeller."
        },
        {
          improving: "memory_resource_efficiency",
          worsening: "memory_overhead_stale_cache",
          principle: "parallel_sharding",
          weight: 90,
          rationale: "Veri ve bellek yükünü bağımsız parçalara bölerek tek süreçteki bellek baskısını azaltır."
        },
        {
          improving: "memory_resource_efficiency",
          worsening: "memory_overhead_stale_cache",
          principle: "caching_memoization",
          weight: 70,
          rationale: "Sıkı üst sınırlı ön-hesaplama kullanarak tekrarlı ağır nesne üretimini azaltır."
        },
        {
          improving: "memory_resource_efficiency",
          worsening: "architectural_complexity",
          principle: "caching_memoization",
          weight: 85,
          rationale: "Dağıtık mimari kurmadan kontrollü ön-hesaplama ile tekrarlı CPU/RAM tüketimini sade biçimde azaltır."
        },
        {
          improving: "memory_resource_efficiency",
          worsening: "architectural_complexity",
          principle: "async_event_partitioning",
          weight: 80,
          rationale: "Kaynak yoğun görevleri tek bir net kuyruk sınırının arkasına alarak sistemin geri kalanını sade tutar."
        },
        {
          improving: "memory_resource_efficiency",
          worsening: "deployment_latency",
          principle: "parallel_sharding",
          weight: 90,
          rationale: "Kaynak verimli paralel iş parçalarıyla hem çalışma zamanı hem CI/CD verimliliğini artırır."
        },
        {
          improving: "memory_resource_efficiency",
          worsening: "deployment_latency",
          principle: "caching_memoization",
          weight: 85,
          rationale: "Derleme ve ara çıktı ön-hesaplamalarıyla yayınlama süresini uzatmadan kaynak kullanımını optimize eder."
        },

        # --- system_reliability ---
        {
          improving: "system_reliability",
          worsening: "technical_mastery_review_bottleneck",
          principle: "staged_ai_human_gates",
          weight: 95,
          rationale: "Otomatik dayanıklılık testleri ve risk bazlı onay kapılarıyla inceleme darboğazı olmadan güvenilirliği artırır."
        },
        {
          improving: "system_reliability",
          worsening: "technical_mastery_review_bottleneck",
          principle: "adapter_dependency_inversion",
          weight: 80,
          rationale: "Hata sınırlarını açık adaptör arayüzlerinde toplayarak sorunların ekipte hızla anlaşılmasını sağlar."
        },
        {
          improving: "system_reliability",
          worsening: "external_dependency_risk",
          principle: "adapter_dependency_inversion",
          weight: 100,
          rationale: "Dış servis veya kütüphane hatalarını adaptör katmanında yalıtıp fallback/circuit-breaker uygulayarak kararlılığı korur."
        },
        {
          improving: "system_reliability",
          worsening: "external_dependency_risk",
          principle: "staged_ai_human_gates",
          weight: 80,
          rationale: "Dış paket güncellemelerini izole doğrulama kapılarından geçirerek canlı sistem kesintilerini önler."
        },
        {
          improving: "system_reliability",
          worsening: "memory_overhead_stale_cache",
          principle: "async_event_partitioning",
          weight: 95,
          rationale: "Kalıcı kuyruk ve olay tabanlı işleme ile bellek içi bayat veri riski olmadan hata toleransı sağlar."
        },
        {
          improving: "system_reliability",
          worsening: "memory_overhead_stale_cache",
          principle: "parallel_sharding",
          weight: 85,
          rationale: "Hata etki alanını (blast radius) parçalara ayırarak tek düğümdeki bellek sorununun tüm sistemi çökertmesini önler."
        },
        {
          improving: "system_reliability",
          worsening: "architectural_complexity",
          principle: "staged_ai_human_gates",
          weight: 90,
          rationale: "Karmaşık dağıtık kurtarma mekanizmaları eklemeden önce hataları kademeli doğrulama kapılarında durdurur."
        },
        {
          improving: "system_reliability",
          worsening: "architectural_complexity",
          principle: "adapter_dependency_inversion",
          weight: 85,
          rationale: "Hata yönetimini dağınık try/catch blokları yerine tekil adaptör sınırlarına toplayarak okunabilirliği artırır."
        },
        {
          improving: "system_reliability",
          worsening: "architectural_complexity",
          principle: "async_event_partitioning",
          weight: 75,
          rationale: "Kritik olmayan yan etkileri kuyruğa ayırarak ana iş akışının kararlılığını ve izlenebilirliğini korur."
        },
        {
          improving: "system_reliability",
          worsening: "deployment_latency",
          principle: "staged_ai_human_gates",
          weight: 95,
          rationale: "Risk bazlı kademeli test ve canary yayınlama kapılarıyla deploy süresini şişirmeden güvenilirliği artırır."
        },
        {
          improving: "system_reliability",
          worsening: "deployment_latency",
          principle: "parallel_sharding",
          weight: 85,
          rationale: "Kapsamlı güvenilirlik testlerini paralel çalıştırarak yayınlama gecikmesini düşük tutar."
        }
      ]
    )

    module_function

    def improving_ids
      IMPROVING_PARAMETERS.keys
    end

    def worsening_ids
      WORSENING_PARAMETERS.keys
    end

    def principle_ids
      SOLUTION_PRINCIPLES.keys
    end

    def valid_improving_id?(id)
      id.is_a?(String) && IMPROVING_PARAMETERS.key?(id)
    end

    def valid_worsening_id?(id)
      id.is_a?(String) && WORSENING_PARAMETERS.key?(id)
    end

    def valid_principle_id?(id)
      id.is_a?(String) && SOLUTION_PRINCIPLES.key?(id)
    end

    def fail_closed_id?(id)
      id == OTHER_ID
    end

    def improving_parameter(id)
      IMPROVING_PARAMETERS.fetch(id)
    end

    def worsening_parameter(id)
      WORSENING_PARAMETERS.fetch(id)
    end

    def solution_principle(id)
      SOLUTION_PRINCIPLES.fetch(id)
    end

    def find_scenario(identifier)
      EXAMPLE_SCENARIOS.find do |scenario|
        scenario.fetch(:id) == identifier || scenario.fetch(:number) == identifier
      end
    end

    # Returns matching contradiction rules ordered by descending weight using
    # Enumerable#select and Enumerable#sort_by.
    def match_rules(improving:, worsening:)
      return [] unless matchable_pair?(improving: improving, worsening: worsening)

      CONTRADICTION_RULES
        .select do |rule|
          rule.fetch(:improving) == improving && rule.fetch(:worsening) == worsening
        end
        .sort_by do |rule|
          [-rule.fetch(:weight), rule.fetch(:principle)]
        end
    end

    # Returns ranked solution principle recommendations for a contradiction pair.
    # Falls back safely (fail-closed) to SOLUTION_PRINCIPLES.fetch("other").
    def recommend_principles(improving:, worsening:, min_weight: 0)
      matched = match_rules(improving: improving, worsening: worsening)
                .select { |rule| rule.fetch(:weight) >= min_weight }
                .sort_by { |rule| [-rule.fetch(:weight), rule.fetch(:principle)] }

      if matched.empty?
        return [fail_closed_recommendation(improving: improving, worsening: worsening)]
      end

      matched.map { |rule| build_recommendation(rule) }
    end

    # Returns the highest-weighted solution principle using Enumerable#select
    # and Enumerable#max_by. Falls back safely to "other" in fail-closed cases.
    def best_principle(improving:, worsening:)
      return fail_closed_recommendation(improving: improving, worsening: worsening) unless matchable_pair?(
        improving: improving,
        worsening: worsening
      )

      top_rule = CONTRADICTION_RULES
                 .select do |rule|
                   rule.fetch(:improving) == improving && rule.fetch(:worsening) == worsening
                 end
                 .max_by do |rule|
                   [rule.fetch(:weight), rule.fetch(:principle)]
                 end

      return fail_closed_recommendation(improving: improving, worsening: worsening) if top_rule.nil?

      build_recommendation(top_rule)
    end

    def rules_for_principle(principle_id)
      return [] unless valid_principle_id?(principle_id) && !fail_closed_id?(principle_id)

      CONTRADICTION_RULES
        .select { |rule| rule.fetch(:principle) == principle_id }
        .sort_by { |rule| [-rule.fetch(:weight), rule.fetch(:improving), rule.fetch(:worsening)] }
    end

    def matchable_pair?(improving:, worsening:)
      valid_improving_id?(improving) &&
        valid_worsening_id?(worsening) &&
        !fail_closed_id?(improving) &&
        !fail_closed_id?(worsening)
    end

    def build_recommendation(rule)
      principle_id = rule.fetch(:principle)
      {
        principle_id: principle_id,
        principle: SOLUTION_PRINCIPLES.fetch(principle_id),
        weight: rule.fetch(:weight),
        rationale: rule.fetch(:rationale),
        fail_closed: false
      }.freeze
    end

    def fail_closed_recommendation(improving:, worsening:)
      improving_name = IMPROVING_PARAMETERS.dig(improving, :name) || improving.to_s
      worsening_name = WORSENING_PARAMETERS.dig(worsening, :name) || worsening.to_s

      {
        principle_id: OTHER_ID,
        principle: SOLUTION_PRINCIPLES.fetch(OTHER_ID),
        weight: 0,
        rationale: "Kapsam dışı / Fail-Closed eşleşme (İyileştirilen: #{improving_name}, Bozulan: #{worsening_name}). Özel mimari değerlendirme gerekir.",
        fail_closed: true
      }.freeze
    end
  end
end
