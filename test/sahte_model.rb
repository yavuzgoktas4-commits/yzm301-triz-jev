# frozen_string_literal: true

require_relative "../lib/bildirim/tipler"

module Bildirim
  # Ağ bağlantısı olmadan Minitest ve simülasyon testleri için deterministik sahte model.
  # Rastgelelik kullanmaz; olay niteliklerine göre sabit kalibreli olasılık dağılımı üretir.
  class SahteModel
    HICBIRI_KODU = "hicbiri"

    attr_reader :saglayici, :model

    def initialize(sabit_sure_ms: nil)
      @saglayici = "sahte_model"
      @model = "deterministik-simulasyon"
      @sabit_sure_ms = sabit_sure_ms
    end

    def karar_ver(olay:, soru:, secenekler:, fail_closed_esigi: 0.45)
      baslangic_ms = Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)
      olasiliklar = dagilim_hesapla(olay)
      sirali = olasiliklar.sort_by { |kod, olasilik| [-olasilik, kod] }
      birinci = sirali.fetch(0)
      secim = birinci.fetch(0)
      en_yuksek = birinci.fetch(1)
      olcullen_ms = (Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond) - baslangic_ms).to_f
      sure_ms = @sabit_sure_ms.nil? ? olcullen_ms : @sabit_sure_ms.to_f

      fail_closed = (secim == HICBIRI_KODU) || (en_yuksek < fail_closed_esigi)
      neden = if secim == HICBIRI_KODU
                "'hicbiri' en yüksek olasılıklı aday seçildi (%#{format('%.0f', en_yuksek * 100.0)})."
              elsif en_yuksek < fail_closed_esigi
                "En yüksek güven eşik altında kaldı (%#{format('%.0f', en_yuksek * 100.0)} < %#{format('%.0f', fail_closed_esigi * 100.0)})."
              end

      KararSonucu.new(
        secim: secim,
        olasiliklar: olasiliklar.freeze,
        ilk_iki: sirali.first(2).map(&:freeze).freeze,
        sure_ms: sure_ms.round(1),
        fail_closed: fail_closed,
        neden: neden
      )
    end

    private

    def dagilim_hesapla(olay)
      if olay.kategori == "belirsiz" || olay.oncelik == "belirsiz"
        {
          "simdi_gonder" => 0.12,
          "gunluk_ozete_ekle" => 0.16,
          "gonderme" => 0.10,
          "hicbiri" => 0.62
        }
      elsif olay.oncelik == "kritik"
        {
          "simdi_gonder" => 0.86,
          "gunluk_ozete_ekle" => 0.08,
          "gonderme" => 0.04,
          "hicbiri" => 0.02
        }
      elsif (olay.sessiz_saat || olay.yorgunluk_skoru >= 0.75) && olay.oncelik == "dusuk"
        {
          "simdi_gonder" => 0.03,
          "gunluk_ozete_ekle" => 0.14,
          "gonderme" => 0.81,
          "hicbiri" => 0.02
        }
      else
        {
          "simdi_gonder" => 0.07,
          "gunluk_ozete_ekle" => 0.78,
          "gonderme" => 0.12,
          "hicbiri" => 0.03
        }
      end
    end
  end
end
