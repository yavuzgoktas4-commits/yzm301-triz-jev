# frozen_string_literal: true

require_relative "veri_yukleyici"

module Bildirim
  # Oyunlaştırılmış TRIZ + Jev karar karnesi, süre ölçümü ve hız kıyaslama biçimlendiricisi.
  class Karne
    SYSTEM2_REFERANS_MS = 7500.0
    EN_KUCUK_ETKIN_MS = 0.1

    FAIL_CLOSED_UYARISI =
      "FAIL-CLOSED UYARISI: Sabit seçenek kümesi bu olayı güvenle sınıflandıramadı; karar insana devredildi."

    ANSI = {
      reset: "\e[0m",
      bold: "\e[1m",
      dim: "\e[2m",
      red: "\e[31m",
      green: "\e[32m",
      yellow: "\e[33m",
      blue: "\e[34m",
      magenta: "\e[35m",
      cyan: "\e[36m"
    }.freeze

    ANSI_KACIS_DESENI = /\e\[[0-9;]*m/

    attr_reader :kosu_adi, :adimlar, :renkli

    # Verilen bloğu CLOCK_MONOTONIC ile ölçer ve [sonuc, sure_ms] döndürür.
    def self.olc
      raise ArgumentError, "olc metodu bir blok gerektirir." unless block_given?

      baslangic_ms = Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)
      sonuc = yield
      sure_ms = (Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond) - baslangic_ms).to_f.round(1)
      [sonuc, sure_ms]
    end

    def self.sirali_adaylar(olasiliklar)
      olasiliklar
        .sort_by { |kod, olasilik| [-olasilik, kod] }
        .each
        .with_index(1)
        .map { |(kod, olasilik), sira| { sira: sira, kod: kod, olasilik: olasilik }.freeze }
    end

    def self.ceza_ve_xp(sira)
      case sira
      when 1..1
        [0, 30]
      when 2..2
        [1, 15]
      when 3..Float::INFINITY
        [2, 5]
      else
        [2, 5]
      end
    end

    def self.rozet_belirle(toplam_ceza)
      case toplam_ceza
      when 0..1
        {
          baslik: "Altshuller Başmimarı",
          renk: :green,
          aciklama: "TRIZ #19 Periyodik Eylem ve #23 Geri Besleme kararlarında yüksek isabet."
        }.freeze
      when 2..4
        {
          baslik: "TRIZ Bildirim Stratejisti",
          renk: :yellow,
          aciklama: "Etkileşim ile kullanıcı yorgunluğu arasındaki çelişkiyi dengeli yönetiyorsun."
        }.freeze
      else
        {
          baslik: "Yenilik Çırağı",
          renk: :cyan,
          aciklama: "Bildirim yorgunluğu ve sessiz saat sinyallerini okuyarak hızla gelişeceksin."
        }.freeze
      end
    end

    def self.adim_degerlendir(etiket:, olay:, kullanici_secimi:, karar:, secenekler:)
      sirali = sirali_adaylar(karar.olasiliklar)
      birinci = sirali.fetch(0)
      ikinci = sirali.fetch(1, nil)
      kullanici_adayi = sirali.detect { |aday| aday.fetch(:kod) == kullanici_secimi }
      kullanici_sirasi = kullanici_adayi&.fetch(:sira)
      ceza, xp = ceza_ve_xp(kullanici_sirasi)

      model_kodu = birinci.fetch(:kod)
      ikinci_kodu = ikinci&.fetch(:kod)

      {
        etiket: etiket,
        olay_basligi: olay.baslik,
        kullanici_secimi: kullanici_secimi,
        kullanici_etiketi: secenek_etiketi(secenekler, kullanici_secimi),
        model_secimi: model_kodu,
        model_etiketi: secenek_etiketi(secenekler, model_kodu),
        model_olasiligi: birinci.fetch(:olasilik),
        ikinci_secim: ikinci_kodu,
        ikinci_etiket: ikinci_kodu.nil? ? nil : secenek_etiketi(secenekler, ikinci_kodu),
        ikinci_olasilik: ikinci&.fetch(:olasilik),
        kullanici_sirasi: kullanici_sirasi,
        sure_ms: karar.sure_ms.to_f,
        fail_closed: karar.fail_closed,
        fail_closed_nedeni: karar.neden,
        ceza: ceza,
        xp: xp
      }.freeze
    end

    def self.karsilastirma_satiri(adim)
      birinci_yuzde = format("%.0f", adim.fetch(:model_olasiligi) * 100.0)
      ikinci_bolum = if adim.fetch(:ikinci_etiket) && adim.fetch(:ikinci_olasilik)
                       ikinci_yuzde = format("%.0f", adim.fetch(:ikinci_olasilik) * 100.0)
                       format(" (2. güçlü: %%%s %s)", ikinci_yuzde, adim.fetch(:ikinci_etiket))
                     else
                       ""
                     end

      <<~SATIR.chomp
        #{adim.fetch(:etiket)}: Model %#{birinci_yuzde} #{adim.fetch(:model_etiketi)} dedi#{ikinci_bolum}. Sen #{adim.fetch(:kullanici_etiketi)} dedin → #{adim.fetch(:ceza)} ceza puanı.
      SATIR
    end

    def self.hiz_analizi(adimlar, referans_ms: SYSTEM2_REFERANS_MS)
      adet = adimlar.size
      toplam_ms = adimlar.sum { |adim| adim.fetch(:sure_ms).to_f }.round(1)
      ortalama_ms = adet.positive? ? (toplam_ms / adet).round(1) : 0.0
      en_hizli, en_yavas = adimlar.minmax_by { |adim| adim.fetch(:sure_ms).to_f }
      etkin_ms = [ortalama_ms, EN_KUCUK_ETKIN_MS].max
      carpan = (referans_ms.to_f / etkin_ms).round

      {
        adim_sayisi: adet,
        toplam_ms: toplam_ms,
        ortalama_ms: ortalama_ms,
        en_hizli_ms: en_hizli&.fetch(:sure_ms),
        en_yavas_ms: en_yavas&.fetch(:sure_ms),
        referans_ms: referans_ms.to_f,
        hiz_carpani: carpan
      }.freeze
    end

    def self.secenek_etiketi(secenekler, kod)
      VeriYukleyici.secenek_bul(secenekler, kod)&.etiket || kod.to_s
    end

    def initialize(kosu_adi:, adimlar:, olcum: nil, renkli: true)
      @kosu_adi = kosu_adi.to_s
      @adimlar = adimlar.freeze
      @olcum = olcum
      @renkli = renkli
    end

    def ozet
      toplam_ceza = @adimlar.sum { |adim| adim.fetch(:ceza) }
      toplam_xp = @adimlar.sum { |adim| adim.fetch(:xp) }
      azami_xp = @adimlar.size * 30
      fail_closed_adimlari = @adimlar.select { |adim| adim.fetch(:fail_closed) }
      model_dagilimi = @adimlar.map { |adim| adim.fetch(:model_secimi) }.tally
      hiz = self.class.hiz_analizi(@adimlar)
      rozet = self.class.rozet_belirle(toplam_ceza)

      {
        kosu_adi: @kosu_adi,
        toplam_ceza: toplam_ceza,
        toplam_xp: toplam_xp,
        azami_xp: azami_xp,
        fail_closed: !fail_closed_adimlari.empty?,
        fail_closed_adimlari: fail_closed_adimlari.freeze,
        model_dagilimi: model_dagilimi.freeze,
        hiz: hiz,
        rozet: rozet,
        olcum: @olcum
      }.freeze
    end

    def yazdir_metni
      veri = ozet
      satirlar = []

      satirlar << baslik_cercevesi
      satirlar << "#{renklendir('Koşu:', :bold, :cyan)} #{@kosu_adi}"
      satirlar << ""
      satirlar << tablo_olustur
      satirlar << ""
      satirlar << renklendir("Adım Adım Karşılaştırma", :bold, :cyan)
      satirlar << karsilastirma_bolumu
      satirlar << ""
      satirlar << dagilim_satiri(veri.fetch(:model_dagilimi))

      if veri.fetch(:fail_closed)
        satirlar << ""
        satirlar << fail_closed_kutusu(veri.fetch(:fail_closed_adimlari))
      end

      unless @olcum.nil?
        satirlar << ""
        satirlar << olcum_ozeti_satiri(@olcum)
      end

      satirlar << ""
      satirlar << hiz_bolumu(veri.fetch(:hiz))
      satirlar << ""
      satirlar << rozet_bolumu(veri)

      satirlar.join("\n")
    end

    private

    def baslik_cercevesi
      baslik = "VAKA 11: MOBİL BİLDİRİMLER (TRIZ #19/#23 + JEV) — TUR KARNESİ"
      kenar = "═" * 78
      [
        renklendir("╔#{kenar}╗", :bold, :cyan),
        renklendir("║#{ortala(baslik, 78)}║", :bold, :cyan),
        renklendir("╚#{kenar}╝", :bold, :cyan)
      ].join("\n")
    end

    def tablo_olustur
      genislikler = [22, 18, 18, 7, 10, 6, 7].freeze
      basliklar = ["Olay", "Senin Seçimin", "Model (1. Aday)", "Güven", "Süre", "Ceza", "XP"].freeze

      ust = "┌#{genislikler.map { |g| '─' * (g + 2) }.join('┬')}┐"
      orta = "├#{genislikler.map { |g| '─' * (g + 2) }.join('┼')}┤"
      alt = "└#{genislikler.map { |g| '─' * (g + 2) }.join('┴')}┘"

      satirlar = [renklendir(ust, :dim)]
      satirlar << tablo_satiri(basliklar, genislikler, kalin: true)
      satirlar << renklendir(orta, :dim)

      @adimlar.each do |adim|
        ceza = adim.fetch(:ceza)
        ceza_rengi = case ceza
                     when 0 then :green
                     when 1 then :yellow
                     else :red
                     end

        hucreler = [
          kisalt(adim.fetch(:olay_basligi), genislikler.fetch(0)),
          kisalt(adim.fetch(:kullanici_etiketi), genislikler.fetch(1)),
          kisalt(adim.fetch(:model_etiketi), genislikler.fetch(2)),
          format("%%%.0f", adim.fetch(:model_olasiligi) * 100.0),
          format("%.1f ms", adim.fetch(:sure_ms)),
          renklendir(ceza.to_s, :bold, ceza_rengi),
          renklendir("+#{adim.fetch(:xp)} XP", :bold, :cyan)
        ]
        satirlar << tablo_satiri(hucreler, genislikler)
      end

      satirlar << renklendir(alt, :dim)
      satirlar.join("\n")
    end

    def tablo_satiri(hucreler, genislikler, kalin: false)
      bicimli = hucreler.each_with_index.map do |hucre, indeks|
        doldurulmus = saga_doldur(hucre, genislikler.fetch(indeks))
        kalin ? renklendir(doldurulmus, :bold) : doldurulmus
      end
      "#{renklendir('│', :dim)} #{bicimli.join(" #{renklendir('│', :dim)} ")} #{renklendir('│', :dim)}"
    end

    def karsilastirma_bolumu
      @adimlar.map do |adim|
        renk = case adim.fetch(:ceza)
               when 0 then :green
               when 1 then :yellow
               else :red
               end
        "#{renklendir('•', :bold, renk)} #{self.class.karsilastirma_satiri(adim)}"
      end.join("\n")
    end

    def dagilim_satiri(dagilim)
      parcalar = dagilim.map { |kod, adet| "#{kod}=#{adet}" }.join(", ")
      "#{renklendir('Model Karar Dağılımı (tally):', :bold, :magenta)} #{parcalar}"
    end

    def fail_closed_kutusu(adimlar)
      detaylar = adimlar.map do |adim|
        "  - #{adim.fetch(:etiket)}: #{adim.fetch(:fail_closed_nedeni)}"
      end
      icerik = [FAIL_CLOSED_UYARISI] + detaylar
      ic_genislik = [icerik.map(&:length).max || 0, 76].max
      cizgi = "─" * (ic_genislik + 2)

      kutu = [renklendir("┌#{cizgi}┐", :bold, :yellow)]
      icerik.each_with_index do |satir, indeks|
        doldurulmus = saga_doldur(satir, ic_genislik)
        boyali = indeks.zero? ? renklendir(doldurulmus, :bold, :red) : renklendir(doldurulmus, :yellow)
        kutu << "#{renklendir('│', :bold, :yellow)} #{boyali} #{renklendir('│', :bold, :yellow)}"
      end
      kutu << renklendir("└#{cizgi}┘", :bold, :yellow)
      kutu.join("\n")
    end

    def olcum_ozeti_satiri(olcum)
      <<~OZET.chomp
        #{renklendir('TRIZ #19 + #23 Koşu Etkisi (Öncesi → Sonrası)', :bold, :magenta)}
          ↑ Etkileşim / Açma Oranı : %#{format('%.1f', olcum.oncesi_etkilesim_yuzde)} → %#{format('%.1f', olcum.sonrasi_etkilesim_yuzde)}
          ↓ Rahatsızlık / Silme    : %#{format('%.1f', olcum.oncesi_rahatsizlik_yuzde)} → %#{format('%.1f', olcum.sonrasi_rahatsizlik_yuzde)}
          Kanal Dağılımı           : Anlık=#{olcum.anlik_sayisi}, Günlük Özet=#{olcum.ozet_sayisi}, Bastırılan=#{olcum.bastirilan_sayisi}, Fail-Closed=#{olcum.fail_closed_sayisi}
      OZET
    end

    def hiz_bolumu(hiz)
      ort_ms = hiz.fetch(:ortalama_ms)
      toplam_ms = hiz.fetch(:toplam_ms)
      en_hizli = hiz.fetch(:en_hizli_ms)
      en_yavas = hiz.fetch(:en_yavas_ms)
      carpan = hiz.fetch(:hiz_carpani)
      ref_str = binlik_ayir(hiz.fetch(:referans_ms).round)

      baslik = format(
        "System 1 refleks hızı: %.1f ms — Generative LLM'e göre ~%dx daha hızlı",
        ort_ms,
        carpan
      )

      <<~HIZ.chomp
        #{renklendir('Refleks Hızı Kıyaslaması (System 1 vs. System 2 LLM)', :bold, :cyan)}
          #{renklendir(baslik, :bold, :green)}
          Toplam: #{format('%.1f', toplam_ms)} ms  |  En hızlı: #{format('%.1f', en_hizli || 0.0)} ms  |  En yavaş: #{format('%.1f', en_yavas || 0.0)} ms  |  LLM referansı: #{ref_str} ms
      HIZ
    end

    def rozet_bolumu(veri)
      rozet = veri.fetch(:rozet)
      renk = rozet.fetch(:renk)
      cizgi = "─" * 78
      [
        renklendir(cizgi, :dim),
        "#{renklendir('Toplam Ceza Puanı:', :bold)} #{renklendir(veri.fetch(:toplam_ceza).to_s, :bold, renk)}   |   " \
        "#{renklendir('Kazanılan XP:', :bold)} #{renklendir("#{veri.fetch(:toplam_xp)} / #{veri.fetch(:azami_xp)} XP", :bold, :cyan)}",
        "#{renklendir('Rozet:', :bold)} #{renklendir(rozet.fetch(:baslik), :bold, renk)} — #{rozet.fetch(:aciklama)}",
        renklendir(cizgi, :dim)
      ].join("\n")
    end

    def renklendir(metin, *kodlar)
      return metin.to_s unless @renkli

      on_ek = kodlar.map { |kod| ANSI.fetch(kod) }.join
      "#{on_ek}#{metin}#{ANSI.fetch(:reset)}"
    end

    def gorunen_uzunluk(metin)
      metin.to_s.gsub(ANSI_KACIS_DESENI, "").length
    end

    def saga_doldur(metin, genislik)
      bosluk = [genislik - gorunen_uzunluk(metin), 0].max
      "#{metin}#{' ' * bosluk}"
    end

    def ortala(metin, genislik)
      fark = [genislik - gorunen_uzunluk(metin), 0].max
      sol = fark / 2
      sag = fark - sol
      "#{' ' * sol}#{metin}#{' ' * sag}"
    end

    def kisalt(metin, azami)
      str = metin.to_s
      return str if str.length <= azami
      return str.slice(0, azami) if azami <= 1

      "#{str.slice(0, azami - 1)}…"
    end

    def binlik_ayir(tamsayi)
      tamsayi.to_s.reverse.gsub(/(\d{3})(?=\d)/, '\\1.').reverse
    end
  end
end
