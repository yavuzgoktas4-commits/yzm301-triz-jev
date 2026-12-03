# Yazılım Mühendisliği için TRIZ Yenilik Algoritması (`ruby yenilik.rb`)

Altshuller'in **TRIZ Çelişki Matrisi**'ni yazılım mühendisliği mimari problemlerine uyarlayan, **System 1 Karar Modelleri** (OpenRouter uyumlu kalibreli sınıflandırıcı veya TypeSafe Jev / MixRoute System 1 API) ile milisaniyeler içinde karar veren ve mühendislik sezgilerini oyunlaştırılmış bir karneyle ölçen **Ruby 3.4** CLI uygulamasıdır.

---

## Proje Özeti

Klasik üretken yapay zeka modelleri (System 2 LLM'ler) her adımda serbest metin ürettiği için ortalama **~7.500 ms** gecikme yaratır ve kapalı küme karar/yönlendirme işlerinde gereksiz maliyet oluşturur. Bu proje üç temel prensibi bir araya getirir:

1. **Altshuller TRIZ Çelişki Matrisi (Yazılım Uyarlaması):**
   - **5 İyileştirilecek Parametre + `other`:** `latency_speed`, `code_review_throughput`, `code_reuse_modularity`, `memory_resource_efficiency`, `system_reliability`, `other`.
   - **5 Bozulan Çelişki Parametresi + `other`:** `technical_mastery_review_bottleneck`, `external_dependency_risk`, `memory_overhead_stale_cache`, `architectural_complexity`, `deployment_latency`, `other`.
   - **5 TRIZ Çözüm İlkesi + `other`:** `caching_memoization`, `staged_ai_human_gates`, `adapter_dependency_inversion`, `async_event_partitioning`, `parallel_sharding`, `other`.
2. **Paralel System 1 Refleks Hızı:**
   - Kullanıcı Adım 2 ve Adım 3 boyunca seçeneklerini incelerken `Triz::DecisionClient` arka planda (`Thread`) karar API'sini çağırır, toplamı `1.0` olan kalibreli olasılık dağılımını ayrıştırır ve `Process.clock_gettime(Process::CLOCK_MONOTONIC)` ile gerçek `latency_ms` süresini kaydeder.
3. **Fail-Closed Güvenlik ve Oyunlaştırılmış Karne:**
   - En yüksek olasılıklı seçenek `other` ise veya en yüksek olasılık `0.45` altındaysa sistem `fail_closed: true` döndürür ve kararı insana devreden belirgin bir `FAIL-CLOSED` uyarısı basar.
   - 1. aday eşleşmesi = `0` ceza (`+30 XP`), 2. güçlü aday eşleşmesi = `1` ceza (`+15 XP`), diğer seçimler = `2` ceza (`+5 XP`); toplam cezaya göre mühendislik rozeti (*Altshuller Başmimarı*, *TRIZ Çelişki Stratejisti*, *Yenilik Çırağı*) atanır.

---

## Kurulum ve Ortam Değişkenleri

Uygulama yalnızca **Ruby 3.4 standart kütüphanesini** (`net/http`, `uri`, `json`, `minitest`, `time`) kullanır; harici gem veya Bundler gerektirmez.

> **Güvenlik Kuralı:** API anahtarları hiçbir dosyaya, `.env` içine veya git geçmişine yazılmaz; yalnızca `ENV.fetch("DECISION_API_KEY")` ile okunur.

### Varsayılan Sağlayıcı — OpenRouter (`openrouter/free`)

```bash
export DECISION_API_KEY="your_openrouter_api_key"
# İsteğe bağlı (varsayılan değerler):
export DECISION_PROVIDER="openrouter"
export DECISION_API_URL="https://openrouter.ai/api/v1/chat/completions"
export DECISION_MODEL="openrouter/free"
```

**Windows PowerShell:**

```powershell
$env:DECISION_API_KEY = "your_openrouter_api_key"
```

### İsteğe Bağlı Sağlayıcı — TypeSafe Jev / MixRoute System 1 API

```bash
export DECISION_PROVIDER="mixroute"
export DECISION_API_KEY="your_mixroute_or_typesafe_api_key"
export DECISION_API_URL="https://api.mixroute.ai/v1/systemone"
export DECISION_MODEL="jev-latest"
```

### Uygulamayı Çalıştırma

```bash
ruby yenilik.rb
```

### Birim Testlerini Çalıştırma (Ağ Bağlantısı Gerektirmez)

```bash
ruby -Ilib:test test/all_tests.rb
```

---

## Araştırma Raporu: Fortune 500 + TypeSafe Jev Kullanım Senaryoları

### Kurumsal Benimsenme ve Şeffaflık

- **Bloomberg (9 Ekim 2026)** ve **The Wall Street Journal (2 Ekim 2026)** haberlerine göre TypeSafe, **Fortune 500 şirketlerinin yaklaşık üçte birinin (~167 şirket)** System 1 karar modeli **Jev**'i kullandığını açıklamıştır; ancak kurumsal gizlilik anlaşmaları nedeniyle müşteri şirket isimleri kamuya açıklanmamaktadır.
- TypeSafe yatırımcısı **Andreessen Horowitz (a16z)** ise bağımsız olarak **~125 kurumsal entegrasyon** saydığını doğrulamıştır.

### Neden Üretken LLM Yerine TypeSafe Jev (System 1) Seçiliyor?

Üretken LLM'ler (System 2) belirteç-belirteç serbest metin üretmek üzere tasarlanmıştır; bu yüzden sınıflandırma, yönlendirme, önceliklendirme ve politika kontrolü gibi kapalı seçenekli kararlarda yüksek gecikme (saniyeler), yüksek maliyet ve tutarsız çıktı formatı üretirler. **Jev** gibi System 1 karar modelleri ise otoregresif metin üretimi yapmadan tek geçişte **kalibreli olasılık dağılımı** ve **güven skoru** döndürür; böylece düşük güvenli vakalar güvenle insana devredilebilir (fail-closed).

### Doğrulanabilir Gerçek Kurumsal Senaryolar

1. **Büyük Ölçekli Veri Sınıflandırma (MotherDuck Vaka Analizi):**
   - **Senaryo:** 100.000 haber makalesinin yüksek hacimli otomatik kategorizasyonu.
   - **Jev (System 1) Performansı:** **40 saniye**, **$0.50** toplam maliyet, **%89 doğruluk**.
   - **Üretken LLM (System 2) Kıyaslaması:** Aynı veri kümesinde **$37.58** maliyet ve dakikalar süren işlem süresi (~75 kat daha düşük maliyet, sipariş büyüklüğünde hız avantajı).
   - **Neden Jev?** Milyonlarca satırlık analitik/ETL boru hatlarında serbest metin açıklamasına değil, deterministik şemalı, ucuz ve hızlı kategori etiketine ihtiyaç duyulur.

2. **Yüksek Hacimli Triyaj ve Fail-Closed İnsan Devri (TypeSafe Enterprise Use Cases):**
   - **Senaryo:** Sigorta hasar dosyaları, faturalar ve kurumsal destek taleplerinin otomatik triyajı ve yönlendirilmesi.
   - **Jev (System 1) Performansı:** Rutin vakalar milisaniyeler içinde otonom yönlendirilirken güven eşiği altında kalan belirsiz vakalar (`score < 0.60`) insan uzmanlara devredilmiştir. Bu kalibreli eşikleme karar tutarlılığını **%90.8'den %99.2'ye** yükseltmiştir.
   - **Neden Jev?** Üretken LLM'ler belirsiz durumlarda dahi kendinden emin tonla halüsinasyon üretebilir; kalibreli olasılık skoru ise denetlenebilir fail-closed otomasyon sağlar.

3. **Ajan Korkulukları (Guardrails) ve Eval / LLM-as-a-Judge İkamesi:**
   - **Senaryo:** Çok adımlı yapay zeka ajanlarında her araç çağrısı veya kullanıcı yanıtı öncesinde politika uyumu, güvenlik denetimi ve kalite değerlendirmesi (eval).
   - **Jev (System 1) Performansı:** Her ajan adımında **100–250 ms** içinde güvenli/güvensiz kararı üreterek System 2 LLM-as-a-Judge darboğazını ortadan kaldırır.
   - **Neden Jev?** Çok adımlı bir ajan akışında her adımın önüne 5–8 saniyelik bir yargıç LLM koymak kullanıcı deneyimini kullanılamaz hâle getirir; System 1 karar katmanı milisaniye seviyesinde gerçek zamanlı koruma sağlar.

### Kaynakça

- TypeSafe Use-Case Map: https://docs.typesafe.ai/concepts/use-case-map
- Introducing System One Models and Jev: https://typesafe.ai/blog/introducing-system-one-models-and-jev
- Jev Enterprise Use Cases: https://promptql.io/blog/jev-enterprise-use-cases
- Bloomberg (9 Ekim 2026) ve The Wall Street Journal (2 Ekim 2026) — TypeSafe Fortune 500 benimsenme raporları (~167 şirket açıklaması, müşteri isimleri gizli; Andreessen Horowitz ~125 kurumsal entegrasyon doğrulaması).

---

## Örnek Terminal Karne Çıktısı

```text
╔══════════════════════════════════════════════════════════════════════════════╗
║                    TRIZ YENİLİK ALGORİTMASI — TUR KARNESİ                    ║
╚══════════════════════════════════════════════════════════════════════════════╝
Problem: Uygulamam çok yavaş, API yanıtları gecikiyor

┌────────────────────┬────────────────────────┬────────────────────────┬─────────┬────────────┬────────┬─────────┐
│ Adım               │ Senin Seçimin          │ Model (1. Aday)        │ Güven   │ Süre       │ Ceza   │ XP      │
├────────────────────┼────────────────────────┼────────────────────────┼─────────┼────────────┼────────┼─────────┤
│ Adım 1 (Problem)   │ Hız / Yanıt Süresi     │ Hız / Yanıt Süresi     │ %85     │ 160.0 ms   │ 0      │ +30 XP  │
│ Adım 2 (Çelişki)   │ RAM Şişmesi ve Önbell… │ Mimari Karmaşıklık ve… │ %40     │ 164.0 ms   │ 1      │ +15 XP  │
│ Adım 3 (Çözüm)     │ Paralelleştirme ve Ya… │ Önbellekleme ve Ön-He… │ %80     │ 162.0 ms   │ 1      │ +15 XP  │
└────────────────────┴────────────────────────┴────────────────────────┴─────────┴────────────┴────────┴─────────┘

Adım Adım Karşılaştırma
• Adım 1 (Problem): Model %85 Hız / Yanıt Süresi dedi (2. güçlü: %10 Bellek ve Kaynak Verimliliği). Sen Hız / Yanıt Süresi dedin → 0 ceza puanı.
• Adım 2 (Çelişki): Model %40 Mimari Karmaşıklık ve Hata Ayıklama Zorluğu dedi (2. güçlü: %35 RAM Şişmesi ve Önbellek Veri Bayatlaması). Sen RAM Şişmesi ve Önbellek Veri Bayatlaması dedin → 1 ceza puanı.
• Adım 3 (Çözüm): Model %80 Önbellekleme ve Ön-Hesaplama dedi (2. güçlü: %15 Paralelleştirme ve Yatay Bölümleme). Sen Paralelleştirme ve Yatay Bölümleme dedin → 1 ceza puanı.

┌──────────────────────────────────────────────────────────────────────────────────────────────────┐
│ FAIL-CLOSED UYARISI: Sabit seçenek kümesi bu problemi tam karşılamıyor; karar insana devredildi. │
│   - Adım 2 (Çelişki): en yüksek güven eşik altında kaldı (%40 < %45)                             │
└──────────────────────────────────────────────────────────────────────────────────────────────────┘

Altshuller TRIZ Çelişki Matrisi Referansı
  Önerilen İlke: Önbellekleme ve Ön-Hesaplama (TRIZ İlke 10: Önceden Eylem)
  Gerekçe      : Mimariyi dağıtık servislere bölmeden, düşük karmaşıklıklı ön-hesaplama ve önbellekleme ile hızlı kazanım sağlar.
    - Sıcak sorgular için TTL ve LRU sınırlı önbellek katmanı ekleyin.
    - Ağır rapor veya toplamları yazma anında (materialized view / ön-hesaplama) hazırlayın.

Refleks Hızı Kıyaslaması (System 1 vs. System 2 LLM)
  System 1 refleks hızı: 162 ms — Generative LLM'e göre ~46x daha hızlı
  Ortalama adım süresi : 162.0 ms  |  Toplam (3 adım): 486.0 ms  |  Generative LLM referansı: 7.500 ms

──────────────────────────────────────────────────────────────────────────────
Toplam Ceza Puanı: 2   |   Kazanılan XP: 60 / 90 XP
Rozet: TRIZ Çelişki Stratejisti — Güçlü mühendislik sezgisi; alternatif ilkeleri de dengeli okuyorsun.
──────────────────────────────────────────────────────────────────────────────
```

---

## Proje Yapısı

```text
.
├── .gitignore
├── .ruby-version
├── AGENTS.md
├── CLAUDE.md                   -> AGENTS.md (symlink / Git mode 120000)
├── README.md
├── yenilik.rb                  # Ana etkileşimli CLI uygulaması
├── lib/
│   └── triz/
│       ├── matrix.rb           # Altshuller TRIZ yazılım çelişki matrisi ve hazır senaryolar
│       ├── decision_client.rb  # OpenRouter & MixRoute System 1 karar API istemcisi
│       └── scorecard.rb        # ANSI karne, ceza/XP, fail-closed uyarı ve hız analizi
└── test/
    ├── all_tests.rb            # Tüm test paketini çalıştıran giriş noktası
    ├── matrix_test.rb          # TRIZ matrisi birim testleri
    ├── decision_client_test.rb # Stub HTTP istemcili DecisionClient testleri
    └── scorecard_test.rb       # Ceza/XP, rozet ve hız çarpanı testleri
```
