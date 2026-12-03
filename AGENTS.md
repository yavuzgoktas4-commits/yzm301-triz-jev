# AGENTS.md — Yazılım Mühendisliği için TRIZ Yenilik Algoritması

Bu depo, Altshuller'in TRIZ Çelişki Matrisi'ni yazılım mühendisliği problemlerine uyarlayan Ruby 3.4 tabanlı bir CLI uygulamasıdır (`ruby yenilik.rb`).

## 1. Çalışma Zamanı ve Bağımlılık Kuralları

- **Ruby Sürümü:** Ruby `3.4` hedeflenir (`.ruby-version`).
- **Yalnızca Standart Kütüphane:** Sadece Ruby 3.4 standart kütüphanesi (`net/http`, `uri`, `json`, `minitest`, `time`) kullanılır.
- **Harici Gem Yasaktır:** `Gemfile`, Bundler veya üçüncü parti gem bağımlılığı kesinlikle eklenmez.

## 2. Kodlama Standartları ve Yasaklar

- **Monkey Patch Yasaktır:** `Object`, `Hash`, `Array`, `String` veya standart kütüphane sınıflarını yeniden açıp değiştirmek kesinlikle yasaktır.
- **`method_missing` Yasaktır:** Dinamik metot yakalama (`method_missing`, `respond_to_missing?`) kesinlikle kullanılmaz; tüm davranışlar açık ve statik olarak okunabilir metotlarla yazılır.
- **Sessiz `nil` Hatalarına Karşı Koruma:**
  - Hash okumalarında `[]` yerine **`fetch`** kullanılır (bilinmeyen anahtarlarda sessiz `nil` yerine açık hata veya açık varsayılan değer).
  - İç içe Hash/Array erişimlerinde **`dig`** kullanılır.
  - Bilinçli olarak `nil` olabilen nesnelerde metot çağrıları **`&.`** (safe navigation) ile yapılır.
- **Hash Anahtarlarında `Symbol` / `String` Ayrımı:**
  - Her Hash yapısının anahtar tipi (`Symbol` veya `String`) açık ve tutarlı olmalıdır; iki tip aynı seviyede karıştırılmaz.
  - Dış sınır katmanlarından (`JSON.parse`, HTTP yanıtları, CLI girdisi) gelen `String` anahtarlar örtülü olarak `Symbol` varsayılmaz; açık anahtar erişimi veya açık normalizasyon yapılır.
- **Değişmezlik (Immutability):** Tüm Ruby dosyalarında `# frozen_string_literal: true` kullanılır; sabit kataloglar ve matris tabloları dondurulur (`.freeze`).
- **İdiomatik Koleksiyon İşlemleri:** Matris eşleştirme ve sıralama işlemleri `Enumerable` (`select`, `sort_by`, `max_by`, `map`, `find`) ile yazılır.

## 3. Güvenlik ve Gizli Bilgiler (0 Puan Riski)

- **Gizli Bilgi Gömülmez:** API anahtarları, token'lar veya kimlik bilgileri kaynak koda, testlere, `.env` dosyasına veya git geçmişine kesinlikle yazılmaz.
- **Yalnızca `ENV.fetch(...)`:** API anahtarları yalnızca `ENV.fetch("DECISION_API_KEY")` ile ortam değişkenlerinden okunur.
- **Sahte / Rastgele Model Yasaktır:** Anahtar eksikse uygulama açık ve anlamlı bir hata fırlatır; asla `rand` veya sahte olasılık üretmez.
- `.env` dosyası `.gitignore` içinde kalır ve asla commit edilmez.

## 4. Dokümantasyon Bağlantısı

- `CLAUDE.md`, bu `AGENTS.md` dosyasına bağlıdır (symlink / Git mode `120000`). Kurallar yalnızca `AGENTS.md` üzerinden güncellenir.

## 5. Çalıştırma ve Test Komutları

- **Uygulamayı Çalıştırma:**
  ```bash
  ruby yenilik.rb
  ```
- **Tüm Testleri Çalıştırma (Ağ Bağlantısız Minitest):**
  ```bash
  ruby -Ilib:test test/all_tests.rb
  ```
