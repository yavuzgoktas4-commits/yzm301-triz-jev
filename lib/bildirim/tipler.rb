# frozen_string_literal: true

module Bildirim
  Secenek = Data.define(:kod, :etiket, :triz_ilkesi, :aciklama)

  BildirimOlayi = Data.define(
    :id,
    :baslik,
    :mesaj,
    :kategori,
    :oncelik,
    :saat,
    :sessiz_saat,
    :yorgunluk_skoru,
    :beklenen_karar,
    :acma_olasiligi_anlik,
    :rahatsizlik_anlik
  )

  KosuVerisi = Data.define(:kod, :ad, :aciklama, :olaylar)

  KararSonucu = Data.define(
    :secim,
    :olasiliklar,
    :ilk_iki,
    :sure_ms,
    :fail_closed,
    :neden
  )

  OlcumSonucu = Data.define(
    :kosu_kodu,
    :kosu_adi,
    :olay_sayisi,
    :oncesi_etkilesim_yuzde,
    :sonrasi_etkilesim_yuzde,
    :oncesi_rahatsizlik_yuzde,
    :sonrasi_rahatsizlik_yuzde,
    :ortalama_karar_ms,
    :toplam_karar_ms,
    :anlik_sayisi,
    :ozet_sayisi,
    :bastirilan_sayisi,
    :fail_closed_sayisi
  )
end
