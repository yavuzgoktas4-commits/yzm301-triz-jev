# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require_relative "../uygulama"
require_relative "sahte_model"

class BildirimTest < Minitest::Test
  ENV_ANAHTARLARI = %w[
    DECISION_API_KEY
    JEV_API_KEY
    DECISION_PROVIDER
    DECISION_API_URL
    DECISION_MODEL
  ].freeze

  def setup
    @kayitli_env = ENV_ANAHTARLARI.each_with_object({}) do |anahtar, birikim|
      birikim[anahtar] = ENV.key?(anahtar) ? ENV.fetch(anahtar) : nil
    end
    ENV_ANAHTARLARI.each { |anahtar| ENV.delete(anahtar) }

    @secenek_verisi = Bildirim::VeriYukleyici.secenekleri_yukle
    @secenekler = @secenek_verisi.fetch(:secenekler)
    @soru = @secenek_verisi.fetch(:soru)
    @kosular = Bildirim::VeriYukleyici.kosulari_yukle
  end

  def teardown
    @kayitli_env.each do |anahtar, deger|
      if deger.nil?
        ENV.delete(anahtar)
      else
        ENV[anahtar] = deger
      end
    end
  end

  def test_yaml_yukleyici_secenekler_ve_bes_kosuyu_yukler
    assert_equal 4, @secenekler.size
    assert_equal %w[simdi_gonder gunluk_ozete_ekle gonderme hicbiri], @secenekler.map(&:kod)
    assert_equal 5, @kosular.size
    assert_in_delta 0.45, @secenek_verisi.fetch(:fail_closed_esigi), 1e-6

    hicbiri = Bildirim::VeriYukleyici.secenek_bul(@secenekler, "hicbiri")
    refute_nil hicbiri
    assert_equal "Hiçbiri", hicbiri.etiket

    karma = Bildirim::VeriYukleyici.kosu_bul(@kosular, "karma_akis")
    refute_nil karma
    belirsiz_olay = karma.olaylar.detect { |olay| olay.beklenen_karar == "hicbiri" }
    refute_nil belirsiz_olay
  end

  def test_eksik_api_anahtari_yapilandirma_hatasi_firlatir
    hata = assert_raises(Bildirim::YapilandirmaHatasi) do
      Bildirim::JevIstemcisi.new
    end
    assert_includes hata.message, "DECISION_API_KEY"
  end

  def test_jev_istemcisi_pattern_matching_ve_hicbiri_fail_closed
    ENV["DECISION_API_KEY"] = "test-key"
    stub_http = lambda do |uri:, basliklar:, govde:|
      assert_equal "https://openrouter.ai/api/v1/chat/completions", uri.to_s
      assert_equal "Bearer test-key", basliklar.fetch("Authorization")
      assert_equal "openrouter/free", govde.fetch("model")
      sleep(0.01)
      {
        "choices" => [
          {
            "message" => {
              "content" => JSON.generate(
                "probabilities" => {
                  "simdi_gonder" => 0.10,
                  "gunluk_ozete_ekle" => 0.15,
                  "gonderme" => 0.10,
                  "hicbiri" => 0.65
                }
              )
            }
          }
        ]
      }
    end

    istemci = Bildirim::JevIstemcisi.new(http_istekci: stub_http)
    olay = @kosular.fetch(4).olaylar.fetch(3)
    karar = istemci.karar_ver(olay: olay, soru: @soru, secenekler: @secenekler)

    assert_kind_of Bildirim::KararSonucu, karar
    assert_equal "hicbiri", karar.secim
    assert_equal true, karar.fail_closed
    refute_nil karar.neden
    assert_kind_of Float, karar.sure_ms
    assert_operator karar.sure_ms, :>=, 1.0
  end

  def test_jev_istemcisi_dusuk_guvende_fail_closed_ve_systemone_ayristirma
    ENV["JEV_API_KEY"] = "jev-test-key"
    ENV["DECISION_PROVIDER"] = "mixroute"

    stub_http = lambda do |uri:, basliklar:, govde:|
      assert_equal "https://api.mixroute.ai/v1/systemone", uri.to_s
      assert_equal "jev-latest", govde.fetch("model")
      assert_equal "Bearer jev-test-key", basliklar.fetch("Authorization")
      {
        "answers" => {
          "bildirim_karari" => {
            "probabilities" => {
              "simdi_gonder" => 0.40,
              "gunluk_ozete_ekle" => 0.35,
              "gonderme" => 0.15,
              "hicbiri" => 0.10
            }
          }
        }
      }
    end

    istemci = Bildirim::JevIstemcisi.new(http_istekci: stub_http)
    karar = istemci.karar_ver(olay: @kosular.fetch(0).olaylar.fetch(0), soru: @soru, secenekler: @secenekler)

    assert_equal "simdi_gonder", karar.secim
    assert_equal true, karar.fail_closed
    assert_includes karar.neden, "eşik altında"
  end

  def test_ag_hatasi_retry_ve_cause_korunur
    ENV["DECISION_API_KEY"] = "test-key"
    deneme_sayisi = 0

    sahte_http_nesnesi = Class.new do
      attr_accessor :use_ssl, :open_timeout, :read_timeout

      def initialize(sayac_callback)
        @sayac_callback = sayac_callback
      end

      def request(_istek)
        @sayac_callback.call
        raise Net::ReadTimeout, "zaman asimi"
      end
    end

    istemci = Bildirim::JevIstemcisi.new(
      http_olusturucu: ->(_host, _port) { sahte_http_nesnesi.new(-> { deneme_sayisi += 1 }) },
      azami_yeniden_deneme: 2,
      yeniden_deneme_bekleme_sn: 0.0
    )

    hata = assert_raises(Bildirim::AgHatasi) do
      istemci.karar_ver(olay: @kosular.fetch(0).olaylar.fetch(0), soru: @soru, secenekler: @secenekler)
    end

    assert_kind_of Bildirim::JevHatasi, hata
    assert_equal 3, deneme_sayisi
    assert_kind_of Net::ReadTimeout, hata.cause
  end

  def test_bozuk_anahtar_once_retry_yapar_duzelirse_basarili_doner
    ENV["DECISION_API_KEY"] = "test-key"
    cagri_sayisi = 0

    stub_http = lambda do |uri:, basliklar:, govde:|
      _ = [uri, basliklar, govde]
      cagri_sayisi += 1
      olasiliklar = if cagri_sayisi == 1
                      {
                        "simdi_gonder" => 0.05,
                        "gunluk_ozete_ekle" => 0.10,
                        "gondarme" => 0.80,
                        "hicbiri" => 0.05
                      }
                    else
                      {
                        "simdi_gonder" => 0.05,
                        "gunluk_ozete_ekle" => 0.10,
                        "gonderme" => 0.80,
                        "hicbiri" => 0.05
                      }
                    end
      { "choices" => [{ "message" => { "content" => JSON.generate("probabilities" => olasiliklar) } }] }
    end

    istemci = Bildirim::JevIstemcisi.new(http_istekci: stub_http)
    karar = istemci.karar_ver(olay: @kosular.fetch(2).olaylar.fetch(1), soru: @soru, secenekler: @secenekler)

    assert_equal 2, cagri_sayisi
    assert_equal "gonderme", karar.secim
    assert_equal false, karar.fail_closed
    assert_nil karar.neden
  end

  def test_bozuk_anahtar_retry_sonrasi_fail_closed_hicbiri_doner_ve_ayristir_hata_verir
    ENV["DECISION_API_KEY"] = "test-key"
    cagri_sayisi = 0

    bozuk_yanit = {
      "choices" => [
        {
          "message" => {
            "content" => JSON.generate(
              "probabilities" => {
                "simdi_gonder" => 0.05,
                "gunluk_ozete_ekle" => 0.10,
                "gondarme" => 0.80,
                "hicbiri" => 0.05
              }
            )
          }
        }
      ]
    }

    stub_http = lambda do |uri:, basliklar:, govde:|
      _ = [uri, basliklar, govde]
      cagri_sayisi += 1
      bozuk_yanit
    end

    istemci = Bildirim::JevIstemcisi.new(http_istekci: stub_http)

    # Dogrudan ayristir cagrisi YanitHatasi firlatmaya devam eder.
    hata = assert_raises(Bildirim::YanitHatasi) do
      istemci.ayristir(bozuk_yanit, izinli_kodlar: @secenekler.map(&:kod))
    end
    assert_includes hata.message, "gondarme"

    # karar_ver 1 kez retry yapar, yine bozuk gelirse benchmark'i cokertmeden fail-closed doner.
    karar = istemci.karar_ver(olay: @kosular.fetch(2).olaylar.fetch(3), soru: @soru, secenekler: @secenekler)
    assert_equal 2, cagri_sayisi
    assert_equal "hicbiri", karar.secim
    assert_equal true, karar.fail_closed
    assert_in_delta 1.0, karar.olasiliklar.fetch("hicbiri"), 1e-6
    assert_equal 2, karar.ilk_iki.size
    assert_includes karar.neden, "gondarme"
    assert_includes karar.neden, "2 deneme"
  end

  def test_karne_ceza_kurallari_olc_tally_minmax_ve_format
    sonuc, sure_ms = Bildirim::Karne.olc { 21 * 2 }
    assert_equal 42, sonuc
    assert_kind_of Float, sure_ms

    olay = @kosular.fetch(0).olaylar.fetch(2)
    karar = Bildirim::KararSonucu.new(
      secim: "gunluk_ozete_ekle",
      olasiliklar: {
        "simdi_gonder" => 0.07,
        "gunluk_ozete_ekle" => 0.78,
        "gonderme" => 0.12,
        "hicbiri" => 0.03
      },
      ilk_iki: [["gunluk_ozete_ekle", 0.78], ["gonderme", 0.12]],
      sure_ms: 150.0,
      fail_closed: false,
      neden: nil
    )

    birinci = Bildirim::Karne.adim_degerlendir(
      etiket: "Olay 1",
      olay: olay,
      kullanici_secimi: "gunluk_ozete_ekle",
      karar: karar,
      secenekler: @secenekler
    )
    ikinci = Bildirim::Karne.adim_degerlendir(
      etiket: "Olay 2",
      olay: olay,
      kullanici_secimi: "gonderme",
      karar: karar,
      secenekler: @secenekler
    )
    diger = Bildirim::Karne.adim_degerlendir(
      etiket: "Olay 3",
      olay: olay,
      kullanici_secimi: "simdi_gonder",
      karar: karar,
      secenekler: @secenekler
    )

    assert_equal 0, birinci.fetch(:ceza)
    assert_equal 30, birinci.fetch(:xp)
    assert_equal 1, ikinci.fetch(:ceza)
    assert_equal 15, ikinci.fetch(:xp)
    assert_equal 2, diger.fetch(:ceza)
    assert_equal 5, diger.fetch(:xp)

    assert_equal "Altshuller Başmimarı", Bildirim::Karne.rozet_belirle(1).fetch(:baslik)
    assert_equal "TRIZ Bildirim Stratejisti", Bildirim::Karne.rozet_belirle(3).fetch(:baslik)
    assert_equal "Yenilik Çırağı", Bildirim::Karne.rozet_belirle(5).fetch(:baslik)

    satir = Bildirim::Karne.karsilastirma_satiri(ikinci)
    assert_equal(
      "Olay 2: Model %78 Günlük Özete Ekle dedi (2. güçlü: %12 Gönderme (Bastır)). " \
      "Sen Gönderme (Bastır) dedin → 1 ceza puanı.",
      satir
    )

    karne = Bildirim::Karne.new(kosu_adi: "Test Koşusu", adimlar: [birinci, ikinci, diger], renkli: false)
    ozet = karne.ozet
    assert_equal 3, ozet.fetch(:toplam_ceza)
    assert_equal 50, ozet.fetch(:toplam_xp)
    assert_equal({ "gunluk_ozete_ekle" => 3 }, ozet.fetch(:model_dagilimi))
    assert_equal 50, ozet.dig(:hiz, :hiz_carpani)
  end

  def test_bes_kosu_triz_simulasyonu_etkilesimi_artirir_rahatsizligi_dusurur
    model = Bildirim::SahteModel.new(sabit_sure_ms: 145.0)
    rapor = Bildirim::TrizMotoru.tum_kosulari_olcumle(
      kosular: @kosular,
      karar_verici: model,
      soru: @soru,
      secenekler: @secenekler,
      fail_closed_esigi: @secenek_verisi.fetch(:fail_closed_esigi)
    )

    assert_equal 5, rapor.fetch(:kosular).size
    ozet = rapor.fetch(:ozet)
    assert_equal 20, ozet.fetch(:toplam_olay)
    assert_operator ozet.fetch(:sonrasi_etkilesim_yuzde), :>, ozet.fetch(:oncesi_etkilesim_yuzde)
    assert_operator ozet.fetch(:sonrasi_rahatsizlik_yuzde), :<, ozet.fetch(:oncesi_rahatsizlik_yuzde)
    assert_equal 1, ozet.fetch(:toplam_fail_closed)
    assert_in_delta 32.4, ozet.fetch(:oncesi_etkilesim_yuzde), 0.1
    assert_in_delta 62.3, ozet.fetch(:sonrasi_etkilesim_yuzde), 0.1
    assert_in_delta 40.4, ozet.fetch(:oncesi_rahatsizlik_yuzde), 0.1
    assert_in_delta 3.0, ozet.fetch(:sonrasi_rahatsizlik_yuzde), 0.1
  end

  def test_uygulama_girdi_dongusu_ve_benchmark_modu
    model = Bildirim::SahteModel.new(sabit_sure_ms: 150.0)

    # Girdi doğrulama döngüsü: geçersiz "abc" ve "99" reddedilir, 5 (karma_akis) kabul edilir.
    girdi = StringIO.new("abc\n99\n5\n1\n2\n3\n4\nh\n")
    cikti = StringIO.new
    uygulama = Bildirim::Uygulama.new(girdi: girdi, cikti: cikti, karar_verici: model, renkli: false)
    kod = uygulama.calistir([])

    assert_equal 0, kod
    metin = cikti.string
    assert_includes metin, "Geçersiz giriş."
    assert_includes metin, "Jev canlı yanıt süresi: 150.0 ms"
    assert_includes metin, Bildirim::Karne::FAIL_CLOSED_UYARISI
    assert_includes metin, "Altshuller Başmimarı"

    # Benchmark modu kontrolü (anlık ilerleme + flush + özet tablo)
    flush_sayisi = 0
    bench_cikti = Class.new(StringIO) do
      define_method(:flush) do
        flush_sayisi += 1
        super()
      end
    end.new

    bench_uyg = Bildirim::Uygulama.new(girdi: StringIO.new, cikti: bench_cikti, karar_verici: model, renkli: false)
    assert_equal 0, bench_uyg.calistir(["--benchmark"])
    bench_metin = bench_cikti.string
    assert_includes bench_metin, "Benchmark çalışıyor (5 koşu, 20 olay"
    assert_includes bench_metin, "[ 1/20] ."
    assert_includes bench_metin, "[20/20] ."
    assert_includes bench_metin, "[FAIL-CLOSED]"
    assert_includes bench_metin, "5 KOŞU ORTALAMASI"
    assert_includes bench_metin, "Net Değişim (TRIZ #19 + #23 + Jev)"
    assert_operator bench_metin.index("[20/20] ."), :<, bench_metin.index("5 KOŞU ORTALAMASI")
    assert_operator flush_sayisi, :>=, 21
  end
end
