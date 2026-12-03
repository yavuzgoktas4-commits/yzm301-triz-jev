# frozen_string_literal: true

require_relative "matrix"

module Triz
  # Gamified TRIZ evaluation scorecard and System 1 vs. System 2 latency analyzer.
  #
  # Key conventions:
  # - Structured evaluation Hashes use Symbol keys (:label, :stage, :penalty, :xp, etc.).
  # - Catalog option IDs remain canonical String keys.
  class Scorecard
    SYSTEM2_BASELINE_MS = 7500.0
    MIN_EFFECTIVE_LATENCY_MS = 0.1

    XP_FIRST_MATCH = 30
    XP_SECOND_MATCH = 15
    XP_OTHER_MATCH = 5

    PENALTY_FIRST_MATCH = 0
    PENALTY_SECOND_MATCH = 1
    PENALTY_OTHER_MATCH = 2

    FAIL_CLOSED_MESSAGE =
      "FAIL-CLOSED UYARISI: Sabit seçenek kümesi bu problemi tam karşılamıyor; karar insana devredildi."

    ANSI = {
      reset: "\e[0m",
      bold: "\e[1m",
      dim: "\e[2m",
      red: "\e[31m",
      green: "\e[32m",
      yellow: "\e[33m",
      blue: "\e[34m",
      magenta: "\e[35m",
      cyan: "\e[36m",
      white: "\e[37m"
    }.freeze

    BADGES = [
      {
        max_penalty: 1,
        title: "Altshuller Başmimarı",
        color: :green,
        description: "TRIZ çelişkilerini ve yazılım ilkelerini yüksek isabetle teşhis ettin."
      }.freeze,
      {
        max_penalty: 3,
        title: "TRIZ Çelişki Stratejisti",
        color: :yellow,
        description: "Güçlü mühendislik sezgisi; alternatif ilkeleri de dengeli okuyorsun."
      }.freeze,
      {
        max_penalty: Float::INFINITY,
        title: "Yenilik Çırağı",
        color: :cyan,
        description: "Çelişki matrisi pratiğiyle reflekslerin hızla keskinleşecek."
      }.freeze
    ].freeze

    ANSI_ESCAPE_REGEX = /\e\[[0-9;]*m/

    attr_reader :intent, :evaluated_steps, :color

    def self.evaluate_step(label:, stage:, user_choice:, decision:, catalog:)
      top_two = decision.fetch(:top_two)
      first_entry = top_two.fetch(0)
      second_entry = top_two.fetch(1, nil)

      model_choice = first_entry.fetch(0)
      model_probability = first_entry.fetch(1).to_f
      second_choice = second_entry&.fetch(0, nil)
      second_probability = second_entry&.fetch(1, nil)&.to_f

      penalty, xp, match_rank = score_choice(
        user_choice: user_choice,
        first_choice: model_choice,
        second_choice: second_choice
      )

      {
        label: label,
        stage: stage,
        user_choice: user_choice,
        user_choice_name: display_name(catalog, user_choice),
        model_choice: model_choice,
        model_choice_name: display_name(catalog, model_choice),
        model_probability: model_probability,
        second_choice: second_choice,
        second_choice_name: second_choice.nil? ? nil : display_name(catalog, second_choice),
        second_probability: second_probability,
        probabilities: decision.fetch(:probabilities),
        latency_ms: decision.fetch(:latency_ms).to_f,
        fail_closed: decision.fetch(:fail_closed) == true,
        penalty: penalty,
        xp: xp,
        match_rank: match_rank
      }.freeze
    end

    def self.score_choice(user_choice:, first_choice:, second_choice:)
      if user_choice == first_choice
        [PENALTY_FIRST_MATCH, XP_FIRST_MATCH, :first]
      elsif !second_choice.nil? && user_choice == second_choice
        [PENALTY_SECOND_MATCH, XP_SECOND_MATCH, :second]
      else
        [PENALTY_OTHER_MATCH, XP_OTHER_MATCH, :other]
      end
    end

    def self.badge_for(total_penalty)
      BADGES.find { |badge| total_penalty <= badge.fetch(:max_penalty) } || BADGES.fetch(-1)
    end

    def self.format_comparison_line(step)
      model_pct = (step.fetch(:model_probability) * 100.0).round
      second_name = step.fetch(:second_choice_name)
      second_prob = step.fetch(:second_probability)

      second_segment = if !second_name.nil? && !second_prob.nil?
                         second_pct = (second_prob * 100.0).round
                         " (2. güçlü: %#{second_pct} #{second_name})"
                       else
                         ""
                       end

      "#{step.fetch(:label)}: Model %#{model_pct} #{step.fetch(:model_choice_name)} dedi" \
        "#{second_segment}. Sen #{step.fetch(:user_choice_name)} dedin → " \
        "#{step.fetch(:penalty)} ceza puanı."
    end

    def self.speed_analysis(step_results, baseline_ms: SYSTEM2_BASELINE_MS)
      count = step_results.size
      total_ms = step_results.sum { |step| step.fetch(:latency_ms).to_f }.round(1)
      average_ms = count.positive? ? (total_ms / count).round(1) : 0.0
      effective_avg_ms = [average_ms, MIN_EFFECTIVE_LATENCY_MS].max
      speedup_factor = (baseline_ms.to_f / effective_avg_ms).round

      {
        step_count: count,
        total_latency_ms: total_ms,
        average_latency_ms: average_ms,
        baseline_ms: baseline_ms.to_f,
        speedup_factor: speedup_factor
      }.freeze
    end

    def self.display_name(catalog, option_id)
      catalog.dig(option_id, :name) || option_id.to_s
    end

    def initialize(intent:, steps:, color: true)
      @intent = intent.to_s
      @evaluated_steps = steps.map { |step| ensure_evaluated_step(step) }.freeze
      @color = color
    end

    def summary
      total_penalty = @evaluated_steps.sum { |step| step.fetch(:penalty) }
      total_xp = @evaluated_steps.sum { |step| step.fetch(:xp) }
      max_xp = @evaluated_steps.size * XP_FIRST_MATCH
      fail_closed_steps = @evaluated_steps.select { |step| step.fetch(:fail_closed) }
      speed = self.class.speed_analysis(@evaluated_steps)
      badge = self.class.badge_for(total_penalty)
      matrix_rec = resolve_matrix_recommendation

      {
        intent: @intent,
        steps: @evaluated_steps,
        total_penalty: total_penalty,
        total_xp: total_xp,
        max_xp: max_xp,
        badge: badge,
        fail_closed: !fail_closed_steps.empty?,
        fail_closed_steps: fail_closed_steps.freeze,
        speed: speed,
        matrix_recommendation: matrix_rec
      }.freeze
    end

    def render
      data = summary
      lines = []

      lines << render_banner
      lines << "#{style('Problem:', :bold, :cyan)} #{@intent}"
      lines << ""
      lines << render_table(data.fetch(:steps))
      lines << ""
      lines << style("Adım Adım Karşılaştırma", :bold, :cyan)
      lines << render_comparison_lines(data.fetch(:steps))

      if data.fetch(:fail_closed)
        lines << ""
        lines << render_fail_closed_box(data.fetch(:fail_closed_steps))
      end

      matrix_rec = data.fetch(:matrix_recommendation)
      unless matrix_rec.nil?
        lines << ""
        lines << render_matrix_insight(matrix_rec)
      end

      lines << ""
      lines << render_speed_section(data.fetch(:speed))
      lines << ""
      lines << render_badge_section(data)

      lines.join("\n")
    end

    private

    def ensure_evaluated_step(step)
      return step if step.key?(:penalty) && step.key?(:xp)

      self.class.evaluate_step(
        label: step.fetch(:label),
        stage: step.fetch(:stage),
        user_choice: step.fetch(:user_choice),
        decision: step.fetch(:decision),
        catalog: step.fetch(:catalog)
      )
    end

    def resolve_matrix_recommendation
      improving_step = @evaluated_steps.find { |step| step.fetch(:stage) == "improving" }
      worsening_step = @evaluated_steps.find { |step| step.fetch(:stage) == "worsening" }
      return nil if improving_step.nil? || worsening_step.nil?

      Triz::Matrix.best_principle(
        improving: improving_step.fetch(:model_choice),
        worsening: worsening_step.fetch(:model_choice)
      )
    end

    def render_banner
      title = "TRIZ YENİLİK ALGORİTMASI — TUR KARNESİ"
      border = "═" * 78
      [
        style("╔#{border}╗", :bold, :cyan),
        style("║#{center_text(title, 78)}║", :bold, :cyan),
        style("╚#{border}╝", :bold, :cyan)
      ].join("\n")
    end

    def render_table(steps)
      widths = [18, 22, 22, 7, 10, 6, 7].freeze
      headers = ["Adım", "Senin Seçimin", "Model (1. Aday)", "Güven", "Süre", "Ceza", "XP"].freeze

      top = "┌#{widths.map { |w| '─' * (w + 2) }.join('┬')}┐"
      mid = "├#{widths.map { |w| '─' * (w + 2) }.join('┼')}┤"
      bot = "└#{widths.map { |w| '─' * (w + 2) }.join('┴')}┘"

      rows = [style(top, :dim)]
      rows << format_row(headers, widths, bold_cells: true)
      rows << style(mid, :dim)

      steps.each do |step|
        pct_str = "%#{(step.fetch(:model_probability) * 100.0).round}"
        latency_str = "#{format('%.1f', step.fetch(:latency_ms))} ms"
        penalty = step.fetch(:penalty)
        xp_str = "+#{step.fetch(:xp)} XP"

        penalty_color = case penalty
                        when 0 then :green
                        when 1 then :yellow
                        else :red
                        end

        cells = [
          truncate_text(step.fetch(:label), widths.fetch(0)),
          truncate_text(step.fetch(:user_choice_name), widths.fetch(1)),
          truncate_text(step.fetch(:model_choice_name), widths.fetch(2)),
          pct_str,
          latency_str,
          style(penalty.to_s, :bold, penalty_color),
          style(xp_str, :bold, :cyan)
        ]
        rows << format_row(cells, widths)
      end

      rows << style(bot, :dim)
      rows.join("\n")
    end

    def format_row(cells, widths, bold_cells: false)
      formatted = cells.each_with_index.map do |cell, idx|
        padded = pad_right(cell, widths.fetch(idx))
        bold_cells ? style(padded, :bold) : padded
      end
      "#{style('│', :dim)} #{formatted.join(" #{style('│', :dim)} ")} #{style('│', :dim)}"
    end

    def render_comparison_lines(steps)
      steps.map do |step|
        line = self.class.format_comparison_line(step)
        badge_color = case step.fetch(:penalty)
                      when 0 then :green
                      when 1 then :yellow
                      else :red
                      end
        "#{style('•', :bold, badge_color)} #{line}"
      end.join("\n")
    end

    def render_fail_closed_box(fail_closed_steps)
      step_details = fail_closed_steps.map do |step|
        pct = (step.fetch(:model_probability) * 100.0).round
        reason = if step.fetch(:model_choice) == Triz::Matrix::OTHER_ID
                   "'other' en yüksek aday çıktı (%#{pct})"
                 else
                   "en yüksek güven eşik altında kaldı (%#{pct} < %45)"
                 end
        "  - #{step.fetch(:label)}: #{reason}"
      end

      content_lines = [FAIL_CLOSED_MESSAGE] + step_details
      inner_width = [content_lines.map(&:length).max || 0, 74].max
      border = "─" * (inner_width + 2)

      box = [style("┌#{border}┐", :bold, :yellow)]
      content_lines.each_with_index do |line, idx|
        padded = pad_right(line, inner_width)
        colored = idx.zero? ? style(padded, :bold, :red) : style(padded, :yellow)
        box << "#{style('│', :bold, :yellow)} #{colored} #{style('│', :bold, :yellow)}"
      end
      box << style("└#{border}┘", :bold, :yellow)
      box.join("\n")
    end

    def render_matrix_insight(recommendation)
      principle = recommendation.fetch(:principle)
      header = style("Altshuller TRIZ Çelişki Matrisi Referansı", :bold, :magenta)
      name_line = "  Önerilen İlke: #{style(principle.fetch(:name), :bold)} (#{principle.fetch(:triz_reference)})"
      rationale_line = "  Gerekçe      : #{recommendation.fetch(:rationale)}"
      tactics = principle.fetch(:tactics, []).first(2).map { |tactic| "    - #{tactic}" }
      ([header, name_line, rationale_line] + tactics).join("\n")
    end

    def render_speed_section(speed)
      avg_ms = speed.fetch(:average_latency_ms)
      total_ms = speed.fetch(:total_latency_ms)
      baseline_ms = speed.fetch(:baseline_ms).round
      speedup = speed.fetch(:speedup_factor)
      avg_display = avg_ms.round == avg_ms ? avg_ms.round.to_s : format("%.1f", avg_ms)

      headline = "System 1 refleks hızı: #{avg_display} ms — Generative LLM'e göre ~#{speedup}x daha hızlı"
      [
        style("Refleks Hızı Kıyaslaması (System 1 vs. System 2 LLM)", :bold, :cyan),
        "  #{style(headline, :bold, :green)}",
        "  Ortalama adım süresi : #{format('%.1f', avg_ms)} ms  |  " \
        "Toplam (#{speed.fetch(:step_count)} adım): #{format('%.1f', total_ms)} ms  |  " \
        "Generative LLM referansı: #{format_thousands(baseline_ms)} ms"
      ].join("\n")
    end

    def render_badge_section(data)
      badge = data.fetch(:badge)
      total_penalty = data.fetch(:total_penalty)
      total_xp = data.fetch(:total_xp)
      max_xp = data.fetch(:max_xp)
      badge_color = badge.fetch(:color)

      border = "─" * 78
      [
        style(border, :dim),
        "#{style('Toplam Ceza Puanı:', :bold)} #{style(total_penalty.to_s, :bold, badge_color)}   |   " \
        "#{style('Kazanılan XP:', :bold)} #{style("#{total_xp} / #{max_xp} XP", :bold, :cyan)}",
        "#{style('Rozet:', :bold)} #{style(badge.fetch(:title), :bold, badge_color)} — #{badge.fetch(:description)}",
        style(border, :dim)
      ].join("\n")
    end

    def style(text, *codes)
      return text.to_s unless @color

      prefix = codes.map { |code| ANSI.fetch(code) }.join
      "#{prefix}#{text}#{ANSI.fetch(:reset)}"
    end

    def visible_length(text)
      text.to_s.gsub(ANSI_ESCAPE_REGEX, "").length
    end

    def pad_right(text, width)
      padding = [width - visible_length(text), 0].max
      "#{text}#{' ' * padding}"
    end

    def center_text(text, width)
      gap = [width - visible_length(text), 0].max
      left = gap / 2
      right = gap - left
      "#{' ' * left}#{text}#{' ' * right}"
    end

    def truncate_text(text, max_length)
      str = text.to_s
      return str if str.length <= max_length
      return str.slice(0, max_length) if max_length <= 1

      "#{str.slice(0, max_length - 1)}…"
    end

    def format_thousands(integer_value)
      integer_value.to_s.reverse.gsub(/(\d{3})(?=\d)/, '\\1.').reverse
    end
  end
end
