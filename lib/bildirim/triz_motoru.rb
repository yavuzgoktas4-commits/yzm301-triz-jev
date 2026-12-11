# frozen_string_literal: true

require_relative "tipler"

module Bildirim
  # Vaka 11 (Mobil Bildirimler) için TRIZ öncesi (naif anlık push) ile
  # TRIZ sonrası (#19 Periyodik Eylem + #23 Geri Besleme + Zamanda/Koşulda Ayırma + Jev)
  # etkileşim ve rahatsızlık ölçüm simülasyonu.
  module TrizMotoru
    OZET_ACMA_ARTISI = 0.24
    OZET_AZAMI_ACMA = 0.72
    OZET_RAHATSIZLIK_CARPANI = 0.18
    YORGUNLUK_GERI_BESLEME_ESIGI = 0.70

    module_function

    # TRIZ #19 ve #23 politikalarına göre kararın etkili uygulama sonucunu hesaplar.
    def kosuyu_olcumle(kosu:, karar_verici:, soru:, secenekler:, fail_closed_esigi: 0.45)
      olaylar = kosu.olaylar
      raise ArgumentError, "Koşuda en az bir bildirim olayı olmalıdır." if olaylar.empty?

      oncesi_acma_toplam = 0.0
      oncesi_rahatsizlik_toplam = 0.0

      sonrasi_teslim_acmalar = []
      sonrasi_rahatsizlik_toplam = 0.0
      karar_sureleri = []

      anlik_sayisi = 0
      ozet_sayisi = 0
      bastirilan_sayisi = 0
      fail_closed_sayisi = 0

      olaylar.each.with_index(1) do |olay, olay_sira|
        # --- Öncesi: Naif Anlık Push (TRIZ yok) ---
        oncesi_acma_toplam += [olay.acma_olasiligi_anlik * (1.0 - (olay.yorgunluk_skoru * 0.25)), 0.02].max
        sessiz_ceza = olay.sessiz_saat ? 0.12 : 0.0
        oncesi_rahatsizlik_toplam += [
          olay.rahatsizlik_anlik + sessiz_ceza + (olay.yorgunluk_skoru * 0.15),
          0.95
        ].min

        # --- Sonrası: Jev Kararı + TRIZ #19 Periyodik Eylem + #23 Geri Besleme ---
        karar = karar_verici.karar_ver(
          olay: olay,
          soru: soru,
          secenekler: secenekler,
          fail_closed_esigi: fail_closed_esigi
        )
        karar_sureleri << karar.sure_ms.to_f
        yield(olay: olay, karar: karar, olay_sira: olay_sira, kosu_olay_sayisi: olaylar.size) if block_given?

        if karar.fail_closed
          fail_closed_sayisi += 1
          next
        end

        uygulanan = geri_besleme_kapisi(olay: olay, karar_kodu: karar.secim)

        case uygulanan
        when "simdi_gonder"
          anlik_sayisi += 1
          sonrasi_teslim_acmalar << [olay.acma_olasiligi_anlik * (1.0 - (olay.yorgunluk_skoru * 0.08)), 0.05].max
          sonrasi_rahatsizlik_toplam += olay.rahatsizlik_anlik
        when "gunluk_ozete_ekle"
          ozet_sayisi += 1
          sonrasi_teslim_acmalar << [olay.acma_olasiligi_anlik + OZET_ACMA_ARTISI, OZET_AZAMI_ACMA].min
          sonrasi_rahatsizlik_toplam += olay.rahatsizlik_anlik * OZET_RAHATSIZLIK_CARPANI
        when "gonderme"
          bastirilan_sayisi += 1
        else
          fail_closed_sayisi += 1
        end
      end

      olay_sayisi = olaylar.size
      oncesi_etkilesim = (oncesi_acma_toplam / olay_sayisi * 100.0).round(1)
      oncesi_rahatsizlik = (oncesi_rahatsizlik_toplam / olay_sayisi * 100.0).round(1)

      sonrasi_etkilesim = if sonrasi_teslim_acmalar.empty?
                            0.0
                          else
                            (sonrasi_teslim_acmalar.sum / sonrasi_teslim_acmalar.size * 100.0).round(1)
                          end
      sonrasi_rahatsizlik = (sonrasi_rahatsizlik_toplam / olay_sayisi * 100.0).round(1)

      toplam_ms = karar_sureleri.sum.round(1)
      ortalama_ms = (toplam_ms / olay_sayisi).round(1)

      OlcumSonucu.new(
        kosu_kodu: kosu.kod,
        kosu_adi: kosu.ad,
        olay_sayisi: olay_sayisi,
        oncesi_etkilesim_yuzde: oncesi_etkilesim,
        sonrasi_etkilesim_yuzde: sonrasi_etkilesim,
        oncesi_rahatsizlik_yuzde: oncesi_rahatsizlik,
        sonrasi_rahatsizlik_yuzde: sonrasi_rahatsizlik,
        ortalama_karar_ms: ortalama_ms,
        toplam_karar_ms: toplam_ms,
        anlik_sayisi: anlik_sayisi,
        ozet_sayisi: ozet_sayisi,
        bastirilan_sayisi: bastirilan_sayisi,
        fail_closed_sayisi: fail_closed_sayisi
      )
    end

    # TRIZ #23 Geri Besleme güvenlik katmanı:
    # Kritik olmayan bir bildirim sessiz saatte veya yüksek yorgunlukta anlık gönderilmek istenirse bastırır/özetler.
    def geri_besleme_kapisi(olay:, karar_kodu:)
      return karar_kodu unless karar_kodu == "simdi_gonder"
      return karar_kodu if olay.oncelik == "kritik"

      if olay.sessiz_saat || olay.yorgunluk_skoru >= YORGUNLUK_GERI_BESLEME_ESIGI
        "gonderme"
      else
        "gunluk_ozete_ekle"
      end
    end

    def tum_kosulari_olcumle(kosular:, karar_verici:, soru:, secenekler:, fail_closed_esigi: 0.45)
      toplam_olay = kosular.sum { |kosu| kosu.olaylar.size }
      islenen_olay = 0

      sonuclar = kosular.map.with_index(1) do |kosu, kosu_sira|
        kosuyu_olcumle(
          kosu: kosu,
          karar_verici: karar_verici,
          soru: soru,
          secenekler: secenekler,
          fail_closed_esigi: fail_closed_esigi
        ) do |olay:, karar:, olay_sira:, kosu_olay_sayisi:|
          islenen_olay += 1
          next unless block_given?

          yield(
            kosu: kosu,
            kosu_sira: kosu_sira,
            toplam_kosu: kosular.size,
            olay: olay,
            olay_sira: olay_sira,
            kosu_olay_sayisi: kosu_olay_sayisi,
            islenen_olay: islenen_olay,
            toplam_olay: toplam_olay,
            karar: karar
          )
        end
      end.freeze

      adet = sonuclar.size
      ort_oncesi_etkilesim = (sonuclar.sum(&:oncesi_etkilesim_yuzde) / adet).round(1)
      ort_sonrasi_etkilesim = (sonuclar.sum(&:sonrasi_etkilesim_yuzde) / adet).round(1)
      ort_oncesi_rahatsizlik = (sonuclar.sum(&:oncesi_rahatsizlik_yuzde) / adet).round(1)
      ort_sonrasi_rahatsizlik = (sonuclar.sum(&:sonrasi_rahatsizlik_yuzde) / adet).round(1)
      toplam_karar_ms = sonuclar.sum(&:toplam_karar_ms).round(1)
      toplam_olay = sonuclar.sum(&:olay_sayisi)
      ort_karar_ms = (toplam_karar_ms / toplam_olay).round(1)
      en_hizli, en_yavas = sonuclar.minmax_by(&:ortalama_karar_ms)

      {
        kosular: sonuclar,
        ozet: {
          kosu_sayisi: adet,
          toplam_olay: toplam_olay,
          oncesi_etkilesim_yuzde: ort_oncesi_etkilesim,
          sonrasi_etkilesim_yuzde: ort_sonrasi_etkilesim,
          etkilesim_farki: (ort_sonrasi_etkilesim - ort_oncesi_etkilesim).round(1),
          oncesi_rahatsizlik_yuzde: ort_oncesi_rahatsizlik,
          sonrasi_rahatsizlik_yuzde: ort_sonrasi_rahatsizlik,
          rahatsizlik_farki: (ort_sonrasi_rahatsizlik - ort_oncesi_rahatsizlik).round(1),
          ortalama_karar_ms: ort_karar_ms,
          toplam_karar_ms: toplam_karar_ms,
          en_hizli_kosu: en_hizli,
          en_yavas_kosu: en_yavas,
          toplam_fail_closed: sonuclar.sum(&:fail_closed_sayisi)
        }.freeze
      }.freeze
    end
  end
end
