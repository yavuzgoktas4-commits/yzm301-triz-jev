# frozen_string_literal: true

require "yaml"
require_relative "tipler"

module Bildirim
  # YAML veri dosyalarını güvenli biçimde yükler ve Data.define tiplerine dönüştürür.
  module VeriYukleyici
    VERI_DIZINI = File.expand_path("../../data", __dir__).freeze
    VARSAYILAN_SECENEKLER_YOLU = File.join(VERI_DIZINI, "secenekler.yml").freeze
    VARSAYILAN_OLAYLAR_YOLU = File.join(VERI_DIZINI, "olaylar.yml").freeze

    module_function

    def secenekleri_yukle(dosya_yolu = VARSAYILAN_SECENEKLER_YOLU)
      veri = YAML.safe_load_file(dosya_yolu, symbolize_names: true)
      raise ArgumentError, "Geçersiz seçenekler YAML yapısı: #{dosya_yolu}" unless veri.is_a?(Hash)

      secenekler = veri.fetch(:secenekler).map do |kayit|
        Secenek.new(
          kod: kayit.fetch(:kod).to_s,
          etiket: kayit.fetch(:etiket).to_s,
          triz_ilkesi: kayit.fetch(:triz_ilkesi).to_s,
          aciklama: kayit.fetch(:aciklama).to_s
        )
      end.freeze

      {
        soru: veri.fetch(:soru).to_s,
        fail_closed_esigi: veri.fetch(:fail_closed_esigi).to_f,
        secenekler: secenekler
      }.freeze
    end

    def kosulari_yukle(dosya_yolu = VARSAYILAN_OLAYLAR_YOLU)
      veri = YAML.safe_load_file(dosya_yolu, symbolize_names: true)
      raise ArgumentError, "Geçersiz olaylar YAML yapısı: #{dosya_yolu}" unless veri.is_a?(Hash)

      veri.fetch(:kosular).map do |kosu_kaydi|
        olaylar = kosu_kaydi.fetch(:olaylar).map do |olay_kaydi|
          BildirimOlayi.new(
            id: olay_kaydi.fetch(:id).to_s,
            baslik: olay_kaydi.fetch(:baslik).to_s,
            mesaj: olay_kaydi.fetch(:mesaj).to_s,
            kategori: olay_kaydi.fetch(:kategori).to_s,
            oncelik: olay_kaydi.fetch(:oncelik).to_s,
            saat: Integer(olay_kaydi.fetch(:saat)),
            sessiz_saat: olay_kaydi.fetch(:sessiz_saat) == true,
            yorgunluk_skoru: olay_kaydi.fetch(:yorgunluk_skoru).to_f,
            beklenen_karar: olay_kaydi.fetch(:beklenen_karar).to_s,
            acma_olasiligi_anlik: olay_kaydi.fetch(:acma_olasiligi_anlik).to_f,
            rahatsizlik_anlik: olay_kaydi.fetch(:rahatsizlik_anlik).to_f
          )
        end.freeze

        KosuVerisi.new(
          kod: kosu_kaydi.fetch(:kod).to_s,
          ad: kosu_kaydi.fetch(:ad).to_s,
          aciklama: kosu_kaydi.fetch(:aciklama).to_s,
          olaylar: olaylar
        )
      end.freeze
    end

    def secenek_bul(secenekler, kod)
      secenekler.detect { |secenek| secenek.kod == kod }
    end

    def kosu_bul(kosular, kod)
      kosular.detect { |kosu| kosu.kod == kod }
    end
  end
end
