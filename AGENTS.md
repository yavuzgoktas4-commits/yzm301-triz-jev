# AGENTS.md — Vaka 11: Yavuz Göktaş — Mobil Bildirimler (TRIZ + Jev)

Bu depo, **Vaka 11: Mobil Bildirimler** akışını Altshuller'in TRIZ ilkeleri (**#19 Periyodik Eylem**, **#23 Geri Besleme**, **Zamanda/Koşulda Ayırma**) ve System 1 karar modeli (Jev / OpenRouter) ile yöneten Ruby 3.4 CLI uygulamasıdır (`ruby uygulama.rb`).

## 1. Çalışma Zamanı ve Standart Kütüphane Kuralı

- **Ruby Sürümü:** Ruby `3.4` (`.ruby-version`).
- **Yalnızca Standart Kütüphane:** Sadece Ruby 3.4 standart kütüphanesi (`net/http`, `uri`, `json`, `yaml`, `minitest`, `stringio`) kullanılır.
- **Harici Gem Yasaktır:** `Gemfile`, Bundler veya harici gem kesinlikle eklenmez.

## 2. Kesin Ruby 3.4 & Cookbook Standartları

- **Frozen String Literal:** Tüm `.rb` dosyalarının **ilk satırı** `# frozen_string_literal: true` olmalıdır.
- **Kesin Yasaklar:**
  - Monkey patch (çekirdek/stdlib sınıflarını açıp değiştirme) yasaktır.
  - `method_missing` ve `respond_to_missing?` yasaktır.
  - `OpenStruct` yasaktır (yerine **`Data.define`** kullanılır).
  - `YAML.load` yasaktır (yerine **`YAML.safe_load_file(..., symbolize_names: true)`** kullanılır).
  - Süre ölçümünde `Time.now` farkı yasaktır (yerine **`Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)`** kullanılır).
  - Kullanıcı girdisinde `.to_i` yasaktır (yerine **`Integer(satir.strip, 10, exception: false)`** kullanılır).
  - İlk eşleşmede `select.first` yasaktır (yerine **`detect`** kullanılır).
  - `rand` veya sahte rastgele karar üretimi yasaktır.
- **Sessiz `nil` Koruması ve Anahtar Disiplini:**
  - Hash erişimlerinde `fetch`, iç içe yapılarda `dig`, bilinçli `nil` olabilen çağrılarda `&.` kullanılır.
  - `Symbol` ve `String` anahtar ayrımı açık ve tutarlı tutulur.
- **İdiomatik Ruby 3.4 Yapıları:**
  - Değer nesneleri: `Data.define`
  - JSON yanıt ayrıştırma ve fail-closed: `case/in` pattern matching
  - Ağ hataları: `AgHatasi < JevHatasi` + `retry` + `cause`
  - Karne ve ölçüm: `yield` ile `olc`, `case/when` + `Range`, `sort_by` + `with_index(1)`, `sum`, `tally`, `minmax_by`, `format` + `<<~`

## 3. Güvenlik ve Gizli Bilgiler

- API anahtarları hiçbir dosyaya, `.env` içine veya git geçmişine yazılmaz.
- Anahtarlar yalnızca `ENV.fetch("DECISION_API_KEY")` veya `ENV.fetch("JEV_API_KEY")` ile okunur; eksikse `abort` ile açık hata verilir.
- `.env`, `*.log`, `.DS_Store` dosyaları `.gitignore` içindedir.

## 4. Dokümantasyon Bağlantısı

- `CLAUDE.md`, Git'te mode `120000` symlink olarak `AGENTS.md` dosyasına bağlıdır ve korunur. Kurallar yalnızca `AGENTS.md` üzerinden güncellenir.

## 5. Çalıştırma ve Test Komutları

- **Canlı Etkileşimli Demo:**
  ```bash
  ruby uygulama.rb
  ```
- **5 Koşuluk Ölçüm (Benchmark) Modu:**
  ```bash
  ruby uygulama.rb --benchmark
  ```
- **Ağ Bağlantısız Minitest Paketi:**
  ```bash
  ruby -Ilib:test test/all_tests.rb
  ```
