# frozen_string_literal: true

require_relative "lib/bildirim/tipler"
require_relative "lib/bildirim/veri_yukleyici"
require_relative "lib/bildirim/jev_istemcisi"
require_relative "lib/bildirim/triz_motoru"
require_relative "lib/bildirim/karne"

module Bildirim
  # Vaka 11: Yavuz Göktaş — Mobil Bildirimler CLI uygulaması.
  # - `ruby uygulama.rb`             : Etkileşimli canlı demo (Thread.new ile paralel Jev)
  # - `ruby uygulama.rb --benchmark` : 5 koşuluk öncesi/sonrası ölçüm tablosu
  class Uygulama
    ANSI = Karne::ANSI

    def initialize(
      girdi: $stdin,
      cikti: $stdout,
      karar_verici: nil,
      secenek_verisi: nil,
      kosular: nil,
      renkli: nil
    )
      @girdi = girdi
      @cikti = cikti
      @karar_verici = karar_verici
      @secenek_verisi = secenek_verisi || VeriYukleyici.secenekleri_yukle
      @kosular = kosular || VeriYukleyici.kosulari_yukle
      @renkli = renkli.nil? ? tty_mi?(cikti) : renkli
    end

    def calistir(argumanlar = ARGV)
      istemci = @karar_verici || JevIstemcisi.ortamdan_olustur!

      if argumanlar.include?("--benchmark")
        benchmark_calistir(istemci)
      else
        etkilesimli_calistir(istemci)
      end
    rescue JevHatasi => e
      @cikti.puts ""
      @cikti.puts renklendir("[HATA] Karar API Hatası: #{e.message}", :bold, :red)
      1
    rescue Interrupt
      @cikti.puts ""
      @cikti.puts renklendir("Oturum kullanıcı tarafından sonlandırıldı.", :yellow)
      130
    end

    def benchmark_calistir(istemci)
      toplam_olay = @kosular.sum { |kosu| kosu.olaylar.size }
      @cikti.puts renklendir(
        "Benchmark çalışıyor (#{@kosular.size} koşu, #{toplam_olay} olay | " \
        "Sağlayıcı: #{istemci.saglayici} | Model: #{istemci.model})...",
        :dim
      )
      ciktiyi_bosalt

      rapor, toplam_blok_ms = Karne.olc do
        TrizMotoru.tum_kosulari_olcumle(
          kosular: @kosular,
          karar_verici: istemci,
          soru: @secenek_verisi.fetch(:soru),
          secenekler: @secenek_verisi.fetch(:secenekler),
          fail_closed_esigi: @secenek_verisi.fetch(:fail_closed_esigi)
        ) do |kosu:, olay:, islenen_olay:, karar:, **|
          benchmark_ilerleme_yazdir(
            kosu: kosu,
            olay: olay,
            islenen_olay: islenen_olay,
            toplam_olay: toplam_olay,
            karar: karar
          )
        end
      end

      @cikti.puts ""
      @cikti.puts benchmark_tablosu(rapor, toplam_blok_ms: toplam_blok_ms, istemci: istemci)
      ciktiyi_bosalt
      0
    end

    def etkilesimli_calistir(istemci)
      hosgeldin_yazdir(istemci)

      loop do
        kosu = kosu_sec
        break if kosu.nil?

        tamamlandi = kosu_oyna(kosu: kosu, istemci: istemci)
        break unless tamamlandi
        break unless tekrar_oyna_mi?
      end

      @cikti.puts ""
      @cikti.puts renklendir("Vaka 11 (Mobil Bildirimler) oturumu tamamlandı.", :cyan)
      0
    end

    private

    def hosgeldin_yazdir(istemci)
      kenar = "═" * 78
      @cikti.puts renklendir("╔#{kenar}╗", :bold, :cyan)
      @cikti.puts renklendir("║#{'VAKA 11: MOBİL BİLDİRİMLER — TRIZ #19/#23 + JEV'.center(78)}║", :bold, :cyan)
      @cikti.puts renklendir("╚#{kenar}╝", :bold, :cyan)
      @cikti.puts renklendir(
        "↑ İyileşen: Etkileşim (%)  |  ↓ Bozulan: Rahatsızlık / Silme Riski (%)  |  Model: #{istemci.model}",
        :dim
      )
      @cikti.puts ""
    end

    def kosu_sec
      @cikti.puts renklendir("Bildirim Akışı Koşusu Seçin", :bold, :cyan)
      @kosular.each.with_index(1) do |kosu, sira|
        @cikti.puts "  #{renklendir("[#{sira}]", :bold, :yellow)} #{renklendir(kosu.ad, :bold)} (#{kosu.olaylar.size} olay)"
        @cikti.puts "      #{kosu.aciklama}"
      end
      @cikti.puts ""

      secim = sayi_sor(1..@kosular.size, etiket: "Koşu numarası (1-#{@kosular.size})")
      return nil if secim.nil?

      @kosular.fetch(secim - 1)
    end

    def kosu_oyna(kosu:, istemci:)
      secenekler = @secenek_verisi.fetch(:secenekler)
      soru = @secenek_verisi.fetch(:soru)
      esik = @secenek_verisi.fetch(:fail_closed_esigi)

      adimlar = []
      karar_haritasi = {}

      kosu.olaylar.each.with_index(1) do |olay, sira|
        olayi_yazdir(olay: olay, sira: sira, toplam: kosu.olaylar.size, soru: soru, secenekler: secenekler)

        # Kullanıcı düşünürken Jev arka planda paralel karar verir.
        karar_is_parcasi = Thread.new do
          istemci.karar_ver(
            olay: olay,
            soru: soru,
            secenekler: secenekler,
            fail_closed_esigi: esik
          )
        end
        karar_is_parcasi.report_on_exception = false

        secilen_no = sayi_sor(1..secenekler.size, etiket: "Kararın (1-#{secenekler.size})")
        if secilen_no.nil?
          karar_is_parcasi.kill
          return false
        end

        kullanici_kodu = secenekler.fetch(secilen_no - 1).kod
        karar = karar_is_parcasi.value
        karar_haritasi[olay.id] = karar

        @cikti.puts renklendir(
          format("  → Seçimin kaydedildi | Jev canlı yanıt süresi: %.1f ms (karar karne aşamasında açıklanacak)", karar.sure_ms),
          :dim
        )

        adimlar << Karne.adim_degerlendir(
          etiket: "Olay #{sira} (#{olay.baslik})",
          olay: olay,
          kullanici_secimi: kullanici_kodu,
          karar: karar,
          secenekler: secenekler
        )
      end

      tekrarlayici = KayitliKararSaglayici.new(karar_haritasi)
      olcum = TrizMotoru.kosuyu_olcumle(
        kosu: kosu,
        karar_verici: tekrarlayici,
        soru: soru,
        secenekler: secenekler,
        fail_closed_esigi: esik
      )

      @cikti.puts ""
      karne = Karne.new(kosu_adi: kosu.ad, adimlar: adimlar, olcum: olcum, renkli: @renkli)
      @cikti.puts karne.yazdir_metni
      true
    end

    def olayi_yazdir(olay:, sira:, toplam:, soru:, secenekler:)
      @cikti.puts ""
      @cikti.puts renklendir("OLAY #{sira}/#{toplam} — #{olay.baslik}", :bold, :cyan)
      @cikti.puts "  Mesaj     : \"#{olay.mesaj}\""
      @cikti.puts format(
        "  Bağlam    : Kategori=%s | Öncelik=%s | Saat=%02d:00 | Sessiz Saat=%s | Yorgunluk=%.2f",
        olay.kategori,
        olay.oncelik,
        olay.saat,
        olay.sessiz_saat ? "EVET" : "hayır",
        olay.yorgunluk_skoru
      )
      @cikti.puts "  Soru      : #{soru}"
      @cikti.puts ""

      secenekler.each.with_index(1) do |secenek, indeks|
        @cikti.puts "    #{renklendir("[#{indeks}]", :bold, :yellow)} #{secenek.etiket} #{renklendir("(#{secenek.triz_ilkesi})", :dim)}"
      end
      @cikti.puts ""
    end

    def sayi_sor(gecerli_aralik, etiket:)
      loop do
        @cikti.print renklendir("#{etiket}: ", :bold)
        satir = satir_oku
        return nil if satir.nil?

        sayi = Integer(satir.strip, 10, exception: false)
        return sayi if !sayi.nil? && gecerli_aralik.cover?(sayi)

        @cikti.puts renklendir(
          "Geçersiz giriş. Lütfen #{gecerli_aralik.begin} ile #{gecerli_aralik.end} arasında bir tam sayı girin.",
          :yellow
        )
      end
    end

    def tekrar_oyna_mi?
      loop do
        @cikti.puts ""
        @cikti.print renklendir("Başka bir bildirim koşusu denemek ister misin? [E/h]: ", :bold)
        satir = satir_oku
        return false if satir.nil?

        cevap = satir.strip.downcase
        return true if ["", "e", "evet", "y", "yes"].include?(cevap)
        return false if ["h", "hayır", "hayir", "n", "no", "q"].include?(cevap)

        @cikti.puts renklendir("Lütfen 'E' veya 'H' girin.", :yellow)
      end
    end

    def satir_oku
      ham = @girdi.gets
      return nil if ham.nil?
      return ham if ham.encoding == Encoding::UTF_8

      ham.encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
    end

    def benchmark_tablosu(rapor, toplam_blok_ms:, istemci:)
      ozet = rapor.fetch(:ozet)
      satirlar = []
      kenar = "═" * 102

      satirlar << renklendir("╔#{kenar}╗", :bold, :cyan)
      satirlar << renklendir("║#{'VAKA 11: MOBİL BİLDİRİMLER — 5 KOŞULUK ÖNCESİ / SONRASI BENCHMARK'.center(102)}║", :bold, :cyan)
      satirlar << renklendir("╚#{kenar}╝", :bold, :cyan)
      satirlar << renklendir("Sağlayıcı: #{istemci.saglayici} | Model: #{istemci.model} | Toplam Çalışma: #{format('%.1f', toplam_blok_ms)} ms", :dim)
      satirlar << ""

      baslik = format(
        "%-30s | %4s | %11s | %11s | %11s | %11s | %9s | %2s",
        "Koşu",
        "Olay",
        "Önc. Etk(%)",
        "Son. Etk(%)",
        "Önc. Rah(%)",
        "Son. Rah(%)",
        "Ort. (ms)",
        "FC"
      )
      ayrac = "-" * baslik.length
      satirlar << renklendir(baslik, :bold)
      satirlar << ayrac

      rapor.fetch(:kosular).each do |sonuc|
        satirlar << format(
          "%-30s | %4d | %10.1f%% | %10.1f%% | %10.1f%% | %10.1f%% | %9.1f | %2d",
          sonuc.kosu_adi.slice(0, 30),
          sonuc.olay_sayisi,
          sonuc.oncesi_etkilesim_yuzde,
          sonuc.sonrasi_etkilesim_yuzde,
          sonuc.oncesi_rahatsizlik_yuzde,
          sonuc.sonrasi_rahatsizlik_yuzde,
          sonuc.ortalama_karar_ms,
          sonuc.fail_closed_sayisi
        )
      end

      satirlar << ayrac
      satirlar << renklendir(
        format(
          "%-30s | %4d | %10.1f%% | %10.1f%% | %10.1f%% | %10.1f%% | %9.1f | %2d",
          "5 KOŞU ORTALAMASI",
          ozet.fetch(:toplam_olay),
          ozet.fetch(:oncesi_etkilesim_yuzde),
          ozet.fetch(:sonrasi_etkilesim_yuzde),
          ozet.fetch(:oncesi_rahatsizlik_yuzde),
          ozet.fetch(:sonrasi_rahatsizlik_yuzde),
          ozet.fetch(:ortalama_karar_ms),
          ozet.fetch(:toplam_fail_closed)
        ),
        :bold,
        :green
      )
      satirlar << ""
      satirlar << format(
        "Net Değişim (TRIZ #19 + #23 + Jev): Etkileşim %+.1f puan | Rahatsızlık %+.1f puan | Toplam Fail-Closed: %d",
        ozet.fetch(:etkilesim_farki),
        ozet.fetch(:rahatsizlik_farki),
        ozet.fetch(:toplam_fail_closed)
      )

      satirlar.join("\n")
    end

    def benchmark_ilerleme_yazdir(kosu:, olay:, islenen_olay:, toplam_olay:, karar:)
      genislik = toplam_olay.to_s.length
      durum = karar.fail_closed ? " [FAIL-CLOSED]" : ""
      satir = format(
        "  [%#{genislik}d/%d] . %s — %s → %s%s (%.1f ms)",
        islenen_olay,
        toplam_olay,
        kosu.ad,
        olay.baslik,
        karar.secim,
        durum,
        karar.sure_ms
      )
      @cikti.puts renklendir(satir, karar.fail_closed ? :yellow : :dim)
      ciktiyi_bosalt
    end

    def ciktiyi_bosalt
      @cikti.flush if @cikti.respond_to?(:flush)
    end

    def renklendir(metin, *kodlar)
      return metin.to_s unless @renkli

      on_ek = kodlar.map { |kod| ANSI.fetch(kod) }.join
      "#{on_ek}#{metin}#{ANSI.fetch(:reset)}"
    end

    def tty_mi?(io)
      io.respond_to?(:tty?) && io.tty?
    end

    # Etkileşimli turda toplanan Jev kararlarını ikinci bir API çağrısı yapmadan TRIZ ölçümüne aktarır.
    class KayitliKararSaglayici
      def initialize(karar_haritasi)
        @karar_haritasi = karar_haritasi
      end

      def karar_ver(olay:, **)
        @karar_haritasi.fetch(olay.id)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  $stdout.sync = true
  exit(Bildirim::Uygulama.new.calistir(ARGV))
end
