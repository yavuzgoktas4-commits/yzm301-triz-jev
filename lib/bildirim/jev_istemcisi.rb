# frozen_string_literal: true

require "net/http"
require "uri"
require "json"
require_relative "tipler"

module Bildirim
  class JevHatasi < StandardError; end
  class YapilandirmaHatasi < JevHatasi; end
  class AgHatasi < JevHatasi; end
  class YanitHatasi < JevHatasi; end

  # Mobil bildirim olayları için kapalı küme karar istemcisi.
  # Varsayılan olarak OpenRouter (openrouter/free), isteğe bağlı olarak
  # TypeSafe Jev / MixRoute System 1 (/v1/systemone) uç noktasını destekler.
  class JevIstemcisi
    VARSAYILAN_SAGLAYICI = "openrouter"
    DESTEKLENEN_SAGLAYICILAR = %w[openrouter mixroute systemone].freeze

    VARSAYILAN_OPENROUTER_URL = "https://openrouter.ai/api/v1/chat/completions"
    VARSAYILAN_OPENROUTER_MODEL = "openrouter/free"

    VARSAYILAN_SYSTEMONE_URL = "https://api.mixroute.ai/v1/systemone"
    VARSAYILAN_SYSTEMONE_MODEL = "jev-latest"

    HICBIRI_KODU = "hicbiri"
    FAIL_CLOSED_ESIGI = 0.45
    OLASILIK_TOPLAM_TOLERANSI = 0.05

    VARSAYILAN_ACILIS_ZAMAN_ASIMI = 10
    VARSAYILAN_OKUMA_ZAMAN_ASIMI = 30
    VARSAYILAN_YENIDEN_DENEME = 2
    VARSAYILAN_YANIT_YENIDEN_DENEME = 1
    VARSAYILAN_BEKLEME_SN = 0.25

    attr_reader :saglayici, :api_url, :model

    def self.ortamdan_olustur!
      anahtar = ENV.fetch("DECISION_API_KEY") { ENV.fetch("JEV_API_KEY", "") }.strip
      if anahtar.empty?
        abort(
          "HATA: DECISION_API_KEY veya JEV_API_KEY ortam değişkeni tanımlı değil.\n" \
          "Örnek (PowerShell): $env:DECISION_API_KEY = \"...\"\n" \
          "Örnek (Bash/Zsh)  : export DECISION_API_KEY=\"...\""
        )
      end

      new(api_key: anahtar)
    rescue YapilandirmaHatasi => e
      abort("HATA: #{e.message}")
    end

    def initialize(
      api_key: nil,
      saglayici: nil,
      api_url: nil,
      model: nil,
      http_istekci: nil,
      http_olusturucu: nil,
      acilis_zaman_asimi: VARSAYILAN_ACILIS_ZAMAN_ASIMI,
      okuma_zaman_asimi: VARSAYILAN_OKUMA_ZAMAN_ASIMI,
      azami_yeniden_deneme: VARSAYILAN_YENIDEN_DENEME,
      azami_yanit_yeniden_deneme: VARSAYILAN_YANIT_YENIDEN_DENEME,
      yeniden_deneme_bekleme_sn: VARSAYILAN_BEKLEME_SN
    )
      @api_key = anahtar_coz(api_key)
      @saglayici = saglayici_coz(saglayici, api_url)
      @api_url = api_url_coz(api_url, @saglayici)
      @uri = uri_dogrula(@api_url)
      @model = model_coz(model, @saglayici)
      @http_olusturucu = http_olusturucu || ->(host, port) { Net::HTTP.new(host, port) }
      @http_istekci = http_istekci || method(:http_gonder)
      @acilis_zaman_asimi = acilis_zaman_asimi
      @okuma_zaman_asimi = okuma_zaman_asimi
      @azami_yeniden_deneme = azami_yeniden_deneme
      @azami_yanit_yeniden_deneme = azami_yanit_yeniden_deneme
      @yeniden_deneme_bekleme_sn = yeniden_deneme_bekleme_sn
    end

    def karar_ver(olay:, soru:, secenekler:, fail_closed_esigi: FAIL_CLOSED_ESIGI)
      kriter_haritasi = kriter_haritasi_olustur(secenekler)
      izinli_kodlar = kriter_haritasi.keys
      govde = istek_govdesi_olustur(olay: olay, soru: soru, kriter_haritasi: kriter_haritasi)
      basliklar = istek_basliklari

      yanit_denemesi = 0
      begin
        yanit_denemesi += 1
        baslangic_ms = Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)
        ham_yanit = @http_istekci.call(uri: @uri, basliklar: basliklar, govde: govde)
        sure_ms = gecen_ms(baslangic_ms)

        ayristir(
          ham_yanit,
          izinli_kodlar: izinli_kodlar,
          sure_ms: sure_ms,
          esik: fail_closed_esigi
        )
      rescue YanitHatasi => e
        retry if yanit_denemesi <= @azami_yanit_yeniden_deneme

        fail_closed_karar_olustur(
          izinli_kodlar: izinli_kodlar,
          sure_ms: gecen_ms(baslangic_ms),
          deneme_sayisi: yanit_denemesi,
          hata: e
        )
      end
    end

    # Pattern matching (case/in) ile System 1 veya OpenRouter yanıtını ayrıştırır ve fail-closed uygular.
    def ayristir(ham_yanit, izinli_kodlar:, sure_ms: 0.0, esik: FAIL_CLOSED_ESIGI)
      yanit_nesnesi = ham_yanit.is_a?(String) ? json_ayristir(ham_yanit) : ham_yanit
      zarf = sembol_anahtarli_zarf(yanit_nesnesi)

      ham_olasiliklar = case zarf
                        in { answers: { bildirim_karari: { probabilities: Hash => olasiliklar } } }
                          olasiliklar
                        in { answers: Hash => cevaplar }
                          ilk_cevap = cevaplar.values.detect do |deger|
                            deger.is_a?(Hash) && deger.fetch(:probabilities, nil).is_a?(Hash)
                          end
                          raise YanitHatasi, "System 1 yanıtında 'probabilities' alanı bulunamadı." if ilk_cevap.nil?

                          ilk_cevap.fetch(:probabilities)
                        in { choices: [{ message: { content: String => icerik } }, *] }
                          ic_nesne = sembol_anahtarli_zarf(json_ayristir(icerik))
                          case ic_nesne
                          in { probabilities: Hash => olasiliklar }
                            olasiliklar
                          else
                            raise YanitHatasi, "OpenRouter JSON içeriğinde 'probabilities' nesnesi bulunamadı."
                          end
                        in { probabilities: Hash => olasiliklar }
                          olasiliklar
                        else
                          raise YanitHatasi, "Karar API yanıtı beklenen JSON yapısında değil."
                        end

      olasiliklar = olasiliklari_dogrula_ve_normalize_et(ham_olasiliklar.transform_keys(&:to_s), izinli_kodlar)
      sirali = olasiliklar.sort_by { |kod, olasilik| [-olasilik, kod] }
      birinci = sirali.fetch(0)
      secim = birinci.fetch(0)
      en_yuksek = birinci.fetch(1)
      ilk_iki = sirali.first(2).map(&:freeze).freeze

      fail_closed, neden = fail_closed_degerlendir(secim: secim, en_yuksek: en_yuksek, esik: esik)

      KararSonucu.new(
        secim: secim,
        olasiliklar: olasiliklar.freeze,
        ilk_iki: ilk_iki,
        sure_ms: sure_ms.to_f.round(1),
        fail_closed: fail_closed,
        neden: neden
      )
    end

    private

    def anahtar_coz(dis_anahtar)
      ham = if dis_anahtar.nil?
              ENV.fetch("DECISION_API_KEY") { ENV.fetch("JEV_API_KEY") }
            else
              dis_anahtar
            end

      temiz = ham.is_a?(String) ? ham.strip : ""
      raise YapilandirmaHatasi, "DECISION_API_KEY veya JEV_API_KEY boş olamaz." if temiz.empty?

      temiz
    rescue KeyError
      raise YapilandirmaHatasi, "DECISION_API_KEY veya JEV_API_KEY ortam değişkeni tanımlı değil."
    end

    def saglayici_coz(dis_saglayici, dis_url)
      ham = if !dis_saglayici.nil?
              dis_saglayici
            elsif ENV.key?("DECISION_PROVIDER")
              ENV.fetch("DECISION_PROVIDER")
            else
              hedef_url = dis_url || ENV.fetch("DECISION_API_URL", "")
              hedef_url.to_s.downcase.include?("/systemone") ? "systemone" : VARSAYILAN_SAGLAYICI
            end

      temiz = ham.to_s.strip.downcase
      unless DESTEKLENEN_SAGLAYICILAR.include?(temiz)
        raise YapilandirmaHatasi,
              "Desteklenmeyen DECISION_PROVIDER: #{temiz.inspect}. Desteklenenler: #{DESTEKLENEN_SAGLAYICILAR.join(', ')}."
      end

      temiz
    end

    def api_url_coz(dis_url, saglayici_adi)
      return dis_url.to_s.strip unless dis_url.nil?

      varsayilan = openrouter?(saglayici_adi) ? VARSAYILAN_OPENROUTER_URL : VARSAYILAN_SYSTEMONE_URL
      ENV.fetch("DECISION_API_URL", varsayilan).strip
    end

    def model_coz(dis_model, saglayici_adi)
      return dis_model.to_s.strip unless dis_model.nil?

      varsayilan = openrouter?(saglayici_adi) ? VARSAYILAN_OPENROUTER_MODEL : VARSAYILAN_SYSTEMONE_MODEL
      ENV.fetch("DECISION_MODEL", varsayilan).strip
    end

    def openrouter?(saglayici_adi = @saglayici)
      saglayici_adi == "openrouter"
    end

    def uri_dogrula(url)
      uri = URI.parse(url)
      unless uri.is_a?(URI::HTTP) && !uri.host&.empty?
        raise YapilandirmaHatasi, "Geçersiz DECISION_API_URL değeri: #{url.inspect}."
      end

      uri
    rescue URI::InvalidURIError => e
      raise YapilandirmaHatasi, "Geçersiz DECISION_API_URL biçimi (#{url.inspect}): #{e.message}"
    end

    def kriter_haritasi_olustur(secenekler)
      harita = secenekler.each_with_object({}) do |secenek, birikim|
        birikim[secenek.kod] = "#{secenek.etiket} — #{secenek.triz_ilkesi}: #{secenek.aciklama}"
      end
      raise ArgumentError, "secenekler en az bir aday içermelidir." if harita.empty?

      harita
    end

    def olay_metni(olay)
      <<~METIN.strip
        Olay ID: #{olay.id}
        Başlık: #{olay.baslik}
        Mesaj: #{olay.mesaj}
        Kategori: #{olay.kategori}
        Öncelik: #{olay.oncelik}
        Saat: #{format('%02d:00', olay.saat)}
        Sessiz Saat: #{olay.sessiz_saat ? 'evet' : 'hayır'}
        Kullanıcı Yorgunluk Skoru: #{format('%.2f', olay.yorgunluk_skoru)}
      METIN
    end

    def istek_basliklari
      basliklar = {
        "Authorization" => "Bearer #{@api_key}",
        "Content-Type" => "application/json",
        "Accept" => "application/json"
      }
      basliklar["X-Title"] = "Vaka 11 Mobil Bildirimler TRIZ + Jev" if openrouter?
      basliklar
    end

    def istek_govdesi_olustur(olay:, soru:, kriter_haritasi:)
      durum = olay_metni(olay)
      if openrouter?
        openrouter_govdesi(durum: durum, soru: soru, kriter_haritasi: kriter_haritasi)
      else
        systemone_govdesi(durum: durum, soru: soru, kriter_haritasi: kriter_haritasi)
      end
    end

    def systemone_govdesi(durum:, soru:, kriter_haritasi:)
      {
        "model" => @model,
        "state" => durum,
        "questions" => {
          "bildirim_karari" => {
            "type" => "choice",
            "instructions" => soru,
            "criteria" => kriter_haritasi
          }
        }
      }
    end

    def openrouter_govdesi(durum:, soru:, kriter_haritasi:)
      secenek_satirlari = kriter_haritasi.map { |kod, aciklama| "- #{kod}: #{aciklama}" }.join("\n")
      kod_listesi = kriter_haritasi.keys.map(&:inspect).join(", ")

      sistem_mesaji = <<~SISTEM.strip
        You are a calibrated System 1 decision classifier for mobile push notifications using TRIZ #19 (Periodic Action) and TRIZ #23 (Feedback).
        Question: #{soru}

        Rules:
        1. Return ONLY a valid JSON object matching:
           {"probabilities": {<option_code>: <float 0.0..1.0>, ...}}
        2. Include EVERY option code exactly once: [#{kod_listesi}].
        3. All probabilities must be non-negative floats summing to 1.0.
        4. If the event is ambiguous, malformed, or out of policy, assign the highest probability to "hicbiri".
        5. Never include explanations, prose, or extra keys.
      SISTEM

      kullanici_mesaji = <<~KULLANICI.strip
        Mobile Notification Event:
        #{durum}

        Closed Option Set:
        #{secenek_satirlari}
      KULLANICI

      {
        "model" => @model,
        "temperature" => 0.0,
        "response_format" => { "type" => "json_object" },
        "messages" => [
          { "role" => "system", "content" => sistem_mesaji },
          { "role" => "user", "content" => kullanici_mesaji }
        ]
      }
    end

    def http_gonder(uri:, basliklar:, govde:)
      deneme = 0
      begin
        deneme += 1
        http = @http_olusturucu.call(uri.host, uri.port)
        http.use_ssl = (uri.scheme == "https")
        http.open_timeout = @acilis_zaman_asimi
        http.read_timeout = @okuma_zaman_asimi

        istek = Net::HTTP::Post.new(uri.request_uri)
        basliklar.each { |anahtar, deger| istek[anahtar] = deger }
        istek.body = JSON.generate(govde)

        yanit = http.request(istek)
        unless yanit.is_a?(Net::HTTPSuccess)
          ozet = yanit.body.to_s.strip.slice(0, 240)
          raise AgHatasi, "Karar API HTTP #{yanit.code} hatası: #{ozet}"
        end

        json_ayristir(yanit.body.to_s)
      rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, IOError, SystemCallError, Net::HTTPError => e
        if deneme <= @azami_yeniden_deneme
          sleep(@yeniden_deneme_bekleme_sn * deneme) if @yeniden_deneme_bekleme_sn.positive?
          retry
        end

        raise AgHatasi, "Karar API ağ hatası (#{deneme} deneme sonrası): #{e.message}"
      end
    end

    def json_ayristir(metin)
      temiz = markdown_kod_blogunu_soy(metin)
      nesne = JSON.parse(temiz)
      raise YanitHatasi, "Yanıt geçerli bir JSON nesnesi değil." unless nesne.is_a?(Hash)

      nesne
    rescue JSON::ParserError => e
      raise YanitHatasi, "JSON ayrıştırma hatası: #{e.message}"
    end

    def markdown_kod_blogunu_soy(metin)
      kirpilmis = metin.to_s.strip
      eslesme = kirpilmis.match(/\A```(?:json)?\s*(.*?)\s*```\z/m)
      eslesme ? eslesme.captures.fetch(0).strip : kirpilmis
    end

    def sembol_anahtarli_zarf(deger)
      case deger
      when Hash
        deger.each_with_object({}) { |(k, v), birikim| birikim[k.to_sym] = sembol_anahtarli_zarf(v) }
      when Array
        deger.map { |oge| sembol_anahtarli_zarf(oge) }
      else
        deger
      end
    end

    def olasiliklari_dogrula_ve_normalize_et(ham_olasiliklar, izinli_kodlar)
      bilinmeyenler = ham_olasiliklar.keys.reject { |kod| izinli_kodlar.include?(kod) }
      unless bilinmeyenler.empty?
        raise YanitHatasi, "Kapalı seçenek kümesi dışında anahtar döndü: #{bilinmeyenler.join(', ')}."
      end

      cikarilan = {}
      izinli_kodlar.each do |kod|
        ham_deger = ham_olasiliklar.fetch(kod, 0.0)
        unless ham_deger.is_a?(Numeric)
          raise YanitHatasi, "'#{kod}' için sayısal olmayan olasılık alındı: #{ham_deger.inspect}."
        end

        olasilik = ham_deger.to_f
        unless olasilik.finite? && olasilik >= 0.0 && olasilik <= 1.0
          raise YanitHatasi, "'#{kod}' olasılığı [0.0..1.0] aralığı dışında: #{olasilik}."
        end

        cikarilan[kod] = olasilik
      end

      toplam = cikarilan.values.sum
      if toplam <= 0.0 || (toplam - 1.0).abs > OLASILIK_TOPLAM_TOLERANSI
        raise YanitHatasi, "Olasılık dağılımı toplamı geçersiz (#{toplam.round(6)}); 1.0 olmalıdır."
      end

      cikarilan.transform_values { |deger| deger / toplam }
    end

    def fail_closed_degerlendir(secim:, en_yuksek:, esik:)
      case [secim, en_yuksek < esik]
      in [HICBIRI_KODU, _]
        [true, "'hicbiri' en yüksek olasılıklı aday seçildi (%#{format('%.0f', en_yuksek * 100.0)})."]
      in [_, true]
        [true, "En yüksek güven eşik altında kaldı (%#{format('%.0f', en_yuksek * 100.0)} < %#{format('%.0f', esik * 100.0)})."]
      else
        [false, nil]
      end
    end

    def gecen_ms(baslangic_ms)
      (Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond) - baslangic_ms).to_f
    end

    def fail_closed_karar_olustur(izinli_kodlar:, sure_ms:, deneme_sayisi:, hata:)
      olasiliklar = izinli_kodlar.each_with_object({}) { |kod, birikim| birikim[kod] = 0.0 }
      olasiliklar[HICBIRI_KODU] = 1.0
      sirali = olasiliklar.sort_by { |kod, olasilik| [-olasilik, kod] }
      ilk_iki = sirali.first(2).map(&:freeze).freeze

      KararSonucu.new(
        secim: HICBIRI_KODU,
        olasiliklar: olasiliklar.freeze,
        ilk_iki: ilk_iki,
        sure_ms: sure_ms.to_f.round(1),
        fail_closed: true,
        neden: "Geçersiz model yanıtı (#{deneme_sayisi} deneme sonrası fail-closed): #{hata.message}"
      )
    end
  end
end
