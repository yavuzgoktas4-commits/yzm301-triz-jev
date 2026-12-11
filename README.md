# Vaka 11: Yavuz Göktaş — Mobil Bildirimler (TRIZ #19/#23 + Jev)

Ruby 3.4 standart kütüphanesiyle geliştirilmiş, **Mobil Bildirimler** akışındaki etkileşim–rahatsızlık çelişkisini **Altshuller TRIZ (#19 Periyodik Eylem, #23 Geri Besleme, Zamanda/Koşulda Ayırma)** ve **System 1 Karar Modeli (Jev / OpenRouter)** ile çözen etkileşimli CLI ve 5 koşuluk benchmark uygulaması.

---

## 1. Vaka Kartı

| Alan | Tanım |
| --- | --- |
| **Vaka / Problem** | **Vaka 11 — Mobil Bildirimler:** Uygulama bildirimlerinin her olayda anlık push olarak gönderilmesi, özellikle sessiz saatlerde ve kampanya yoğunluğunda kullanıcı yorgunluğunu ve uygulamayı silme riskini hızla büyütüyor; bildirimleri tamamen kapatmak ise kritik olaylarda etkileşimi öldürüyor. |
| **↑ İyileşen Parametre** | Kullanıcı etkileşimi / açma oranı (`%`) |
| **↓ Bozulan Parametre** | Rahatsızlık ve uygulamayı silme riski (`%`) |
| **TRIZ İlkeleri & Ayırma** | **#19 Periyodik Eylem** (rutin ve tanıtım bildirimlerini tekil push yerine günlük özet kuyruğunda toplama) + **#23 Geri Besleme** (kullanıcı yorgunluk skoru ve sessiz saat sinyaline göre düşük öncelikli bildirimleri bastırma) + **Zamanda/Koşulda Ayırma** (kritik güvenlik/teslimat olaylarını anlık kanalda tutup rutinleri zaman dilimine ayırma). |
| **Jev Karar Noktası (`data/secenekler.yml`)** | **Soru:** *"Bu mobil bildirim olayı için hangi gönderim kararı uygulanmalı?"* |
| **Kapalı Seçenek Kümesi** | `simdi_gonder` (Şimdi Gönder), `gunluk_ozete_ekle` (Günlük Özete Ekle — #19), `gonderme` (Gönderme / Bastır — #23), `hicbiri` (Hiçbiri — Fail-Closed). |
| **Fail-Closed Kuralı** | En yüksek olasılıklı seçenek `hicbiri` ise veya en yüksek olasılık `< 0.45` ise `fail_closed: true` döner; bildirim uydurulmaz, insana devredilir. |

---

## 2. Öncesi / Sonrası Ölçüm Tablosu (5 Koşu Ortalaması)

> **Ölçüm ve Simülasyon Ayrımı Notu:** Aşağıdaki tablo, canlı **`ruby uygulama.rb --benchmark`** koşusunun (**Sağlayıcı:** `openrouter`, **Model:** `openrouter/free`, 5 koşu, 20 olay) gerçek ölçüm sonuçlarıdır. Karar seçimleri, fail-closed tetiklemesi (`1/20`) ve karar süreleri (`ms`) doğrudan **canlı OpenRouter API** yanıtlarıyla ölçülmüştür; etkileşim (`%`) ve rahatsızlık (`%`) değerleri ise bu canlı kararların `data/olaylar.yml` üzerindeki TRIZ motoru (`#19 + #23`) simülasyonundan hesaplanmıştır. Ücretsiz yönlendirme havuzu (`openrouter/free`) kullanıldığı için ortalama canlı karar süresi **18244.8 ms** (toplam **364906.0 ms**) olarak gerçekleşmiştir; adanmış System 1 (`/v1/systemone` / `jev-latest`) uç noktasında gecikmenin çok daha düşük olması beklenir.

| Koşu (`data/olaylar.yml`) | Olay | Öncesi Etkileşim (%) | Sonrası Etkileşim (%) | Öncesi Rahatsızlık (%) | Sonrası Rahatsızlık (%) | Ort. Karar Süresi (ms) | Fail-Closed |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1. Sabah Trafiği | 4 | 51.9% | 65.9% | 16.9% | 3.7% | 11360.5 | 0 |
| 2. Kampanya Yoğunluğu | 4 | 30.4% | 57.2% | 36.2% | 3.6% | 13446.0 | 0 |
| 3. Sessiz Saat Geçişi | 4 | 28.2% | 64.3% | 56.8% | 2.9% | 17066.5 | 0 |
| 4. Yüksek Yorgunluk | 4 | 22.3% | 58.2% | 49.8% | 2.9% | 35446.0 | 0 |
| 5. Karma Akış (Fail-Closed Dahil) | 4 | 29.3% | 66.1% | 42.3% | 1.8% | 13905.0 | 1 |
| **5 Koşu Ortalaması** | **20** | **32.4%** | **62.3%** (`+29.9 puan`) | **40.4%** | **3.0%** (`-37.4 puan`) | **18244.8** *(Toplam: 364906.0 ms)* | **1/20** |

---

## 3. Çalıştırma ve Test Komutları

Yalnızca **Ruby 3.4 standart kütüphanesi** (`net/http`, `uri`, `json`, `yaml`, `minitest`, `stringio`) kullanılır; harici gem yoktur. API anahtarı koda veya git geçmişine yazılmaz, yalnızca `ENV.fetch("DECISION_API_KEY")` (veya `JEV_API_KEY`) ile okunur.

### Ortam Değişkenleri

**OpenRouter (Varsayılan — `openrouter/free`):**
```powershell
$env:DECISION_API_KEY = "openrouter_anahtariniz"
```

**TypeSafe Jev / MixRoute System 1 (İsteğe Bağlı):**
```powershell
$env:DECISION_PROVIDER = "mixroute"
$env:DECISION_API_KEY = "mixroute_veya_jev_anahtariniz"
$env:DECISION_API_URL = "https://api.mixroute.ai/v1/systemone"
$env:DECISION_MODEL = "jev-latest"
```

### Komutlar

```bash
# 1. Canlı etkileşimli demo (Thread.new ile paralel Jev + canlı ms + oyunlaştırılmış karne)
ruby uygulama.rb

# 2. 5 koşuluk öncesi / sonrası benchmark ölçümü
ruby uygulama.rb --benchmark

# 3. Ağ bağlantısız Minitest birim test paketi (SahteModel + stub HTTP)
ruby -Ilib:test test/all_tests.rb
```

---

## 4. Yapamadıklarım

1. **Gerçek APNs / FCM Mobil Cihaz Teslimi:** Mobil işletim sistemi push sunucularına (Apple APNs / Firebase FCM) gerçek bildirim gönderimi yerine `data/olaylar.yml` içindeki 5 farklı zaman/yorgunluk akışı üzerinden etkileşim ve rahatsızlık simülasyonu yapıldı.
2. **Adanmış System 1 (`jev-latest`) Yerine `openrouter/free` Gecikmesi:** Canlı 5 koşuluk benchmark (`ruby uygulama.rb --benchmark`) ücretsiz OpenRouter yönlendirme havuzu (`openrouter/free`) ile çalıştırıldığı için ortalama karar süresi **18244.8 ms** (toplam **364906.0 ms**) olarak ölçüldü; adanmış bir TypeSafe Jev / MixRoute System 1 (`/v1/systemone`) API anahtarı olmadığı için milisaniye altı/yüz ms bandı canlı doğrulanamadı.
3. **Kalıcı Kullanıcı Geçmişi / Veritabanı:** Kullanıcı bazlı çok günlük yorgunluk eğrisi bir veritabanında saklanmadı; her olayın yorgunluk skoru ve sessiz saat sinyali YAML akış verisi üzerinden okunarak oturum içinde değerlendirildi.

---

## Mimari ve Dosya Yapısı

```text
.
├── .gitignore
├── .ruby-version                   # 3.4
├── AGENTS.md                       # Ruby 3.4 & Cookbook mühendislik kuralları
├── CLAUDE.md -> AGENTS.md          # Git mode 120000 symlink
├── README.md
├── uygulama.rb                     # Vaka 11 etkileşimli CLI + --benchmark modu
├── data/
│   ├── secenekler.yml              # Kapalı 4 seçenek (simdi_gonder, gunluk_ozete_ekle, gonderme, hicbiri)
│   └── olaylar.yml                 # 5 bildirim akışı koşusu (20 olay, fail-closed dahil)
├── lib/
│   └── bildirim/
│       ├── tipler.rb               # Data.define değer nesneleri
│       ├── veri_yukleyici.rb       # YAML.safe_load_file + detect
│       ├── jev_istemcisi.rb        # Net::HTTP + retry/cause + case/in + CLOCK_MONOTONIC
│       ├── triz_motoru.rb          # TRIZ #19 + #23 + Zamanda/Koşulda Ayırma simülasyonu
│       └── karne.rb                # yield(olc), case/when Range, sort_by+with_index(1), sum/tally/minmax_by
└── test/
    ├── all_tests.rb                # Tüm Minitest testlerini çalıştırır
    ├── sahte_model.rb              # Ağsız deterministik sahte karar modeli
    └── bildirim_test.rb            # Fail-closed, retry/cause, ceza, girdi döngüsü ve 5 koşu testleri
```
