#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative "lib/triz/matrix"
require_relative "lib/triz/decision_client"
require_relative "lib/triz/scorecard"

module Triz
  # Interactive CLI application for "Yazılım Mühendisliği için TRIZ Yenilik Algoritması".
  class Cli
    ANSI = Triz::Scorecard::ANSI

    def initialize(input: $stdin, output: $stdout, decision_client: nil, color: nil)
      @input = input
      @output = output
      @decision_client = decision_client
      @color = color.nil? ? output_tty?(output) : color
    end

    def run
      client = @decision_client || Triz::DecisionClient.new
      print_welcome(client)

      loop do
        completed = play_round(client)
        break unless completed
        break unless ask_play_again?
      end

      @output.puts ""
      @output.puts style("TRIZ Yenilik Algoritması oturumu sonlandırıldı. İyi mühendislikler!", :cyan)
      0
    rescue Triz::DecisionClient::ConfigurationError => e
      print_error("Yapılandırma Hatası", e.message, show_env_help: true)
      1
    rescue Triz::DecisionClient::Error => e
      print_error("Karar API Hatası", e.message)
      1
    rescue Interrupt
      @output.puts ""
      @output.puts style("Oturum kullanıcı tarafından sonlandırıldı.", :yellow)
      130
    end

    def play_round(client)
      intent = prompt_intent
      return false if intent.nil?

      improving_choice, improving_decision = run_parallel_step(
        client: client,
        title: "ADIM 2 — İyileştirilecek Problem Parametresi",
        question: "Bu problemde öncelikle hangi yazılım mühendisliği parametresini iyileştirmek istiyorsun?",
        stage: "improving",
        decision_intent: intent,
        catalog: Triz::Matrix::IMPROVING_PARAMETERS
      )
      return false if improving_choice.nil?

      worsening_choice, worsening_decision = run_parallel_step(
        client: client,
        title: "ADIM 3a — Çelişki / Bozulan Parametre",
        question: "Bu problemi çözerken en çok ne bozulur / negatif etkilenir?",
        stage: "worsening",
        decision_intent: build_stage_intent(intent, "Bu problemi çözerken en çok ne bozulur veya negatif etkilenir?"),
        catalog: Triz::Matrix::WORSENING_PARAMETERS
      )
      return false if worsening_choice.nil?

      solution_choice, solution_decision = run_parallel_step(
        client: client,
        title: "ADIM 3b — TRIZ Çözüm İlkesi",
        question: "Bu teknik çelişkiyi kırmak için hangi TRIZ çözüm ilkesini uygularsın?",
        stage: "solution",
        decision_intent: build_stage_intent(intent, "Bu yazılım mühendisliği çelişkisini çözmek için en uygun TRIZ ilkesi hangisidir?"),
        catalog: Triz::Matrix::SOLUTION_PRINCIPLES
      )
      return false if solution_choice.nil?

      @output.puts ""
      scorecard = Triz::Scorecard.new(
        intent: intent,
        color: @color,
        steps: [
          {
            label: "Adım 1 (Problem)",
            stage: "improving",
            user_choice: improving_choice,
            decision: improving_decision,
            catalog: Triz::Matrix::IMPROVING_PARAMETERS
          },
          {
            label: "Adım 2 (Çelişki)",
            stage: "worsening",
            user_choice: worsening_choice,
            decision: worsening_decision,
            catalog: Triz::Matrix::WORSENING_PARAMETERS
          },
          {
            label: "Adım 3 (Çözüm)",
            stage: "solution",
            user_choice: solution_choice,
            decision: solution_decision,
            catalog: Triz::Matrix::SOLUTION_PRINCIPLES
          }
        ]
      )

      @output.puts scorecard.render
      true
    end

    private

    def print_welcome(client)
      border = "═" * 78
      @output.puts style("╔#{border}╗", :bold, :cyan)
      @output.puts style("║#{'YAZILIM MÜHENDİSLİĞİ İÇİN TRIZ YENİLİK ALGORİTMASI'.center(78)}║", :bold, :cyan)
      @output.puts style("╚#{border}╝", :bold, :cyan)
      @output.puts style(
        "Sağlayıcı: #{client.provider}  |  Model: #{client.model}  |  System 1 Refleks Modu",
        :dim
      )
      @output.puts ""
    end

    def prompt_intent
      @output.puts style("ADIM 1 — Niyet / Problem Girişi", :bold, :cyan)
      @output.puts "Hazır yazılım mühendisliği senaryolarından birini seç veya kendi problemini yaz:"
      @output.puts ""

      Triz::Matrix::EXAMPLE_SCENARIOS.each do |scenario|
        number = scenario.fetch(:number)
        title = scenario.fetch(:title)
        problem = scenario.fetch(:problem)
        @output.puts "  #{style("[#{number}]", :bold, :yellow)} #{style(title, :bold)}"
        @output.puts "      \"#{problem}\""
      end

      custom_index = Triz::Matrix::EXAMPLE_SCENARIOS.size + 1
      @output.puts "  #{style("[#{custom_index}]", :bold, :yellow)} #{style('Kendi problemimi serbest metin olarak yaz', :bold)}"
      @output.puts ""

      selection = prompt_number(1..custom_index, prompt_label: "Seçiminiz (1-#{custom_index})")
      return nil if selection.nil?

      if selection == custom_index
        prompt_free_text_problem
      else
        scenario = Triz::Matrix.find_scenario(selection)
        problem = scenario.fetch(:problem)
        @output.puts style("Seçilen senaryo: \"#{problem}\"", :green)
        problem
      end
    end

    def prompt_free_text_problem
      loop do
        @output.print style("Yazılım mühendisliği problemini yaz: ", :bold)
        raw = read_line
        return nil if raw.nil?

        cleaned = raw.strip
        return cleaned unless cleaned.empty?

        @output.puts style("Lütfen boş olmayan bir problem açıklaması gir.", :yellow)
      end
    end

    # Displays options to the user while querying DecisionClient concurrently in a Thread.
    # The model's prediction is kept hidden until the final scorecard step.
    def run_parallel_step(client:, title:, question:, stage:, decision_intent:, catalog:)
      @output.puts ""
      @output.puts style(title, :bold, :cyan)
      @output.puts question
      @output.puts ""

      option_ids = catalog.keys
      option_ids.each_with_index do |option_id, index|
        entry = catalog.fetch(option_id)
        name = entry.fetch(:name)
        triz_ref = entry.fetch(:triz_reference, nil)
        suffix = triz_ref.nil? ? "" : " (#{triz_ref})"
        @output.puts "  #{style("[#{index + 1}]", :bold, :yellow)} #{name}#{style(suffix, :dim)}"
      end
      @output.puts ""

      decision_thread = Thread.new do
        client.decide(intent: decision_intent, stage: stage, options: catalog)
      end
      decision_thread.report_on_exception = false

      selected_index = prompt_number(1..option_ids.size, prompt_label: "Seçiminiz (1-#{option_ids.size})")
      if selected_index.nil?
        decision_thread.kill
        return [nil, nil]
      end

      user_choice = option_ids.fetch(selected_index - 1)
      decision_result = decision_thread.value
      @output.puts style("Seçimin kaydedildi; model tahmini karne aşamasında açıklanacak.", :dim)

      [user_choice, decision_result]
    end

    def prompt_number(valid_range, prompt_label:)
      loop do
        @output.print style("#{prompt_label}: ", :bold)
        raw = read_line
        return nil if raw.nil?

        cleaned = raw.strip
        if cleaned.match?(/\A\d+\z/)
          number = cleaned.to_i
          return number if valid_range.cover?(number)
        end

        @output.puts style(
          "Geçersiz seçim. Lütfen #{valid_range.begin} ile #{valid_range.end} arasında bir sayı gir.",
          :yellow
        )
      end
    end

    def ask_play_again?
      loop do
        @output.puts ""
        @output.print style("Yeni bir tur oynamak ister misin? [E/h]: ", :bold)
        raw = read_line
        return false if raw.nil?

        answer = raw.strip.downcase
        return true if ["", "e", "evet", "y", "yes"].include?(answer)
        return false if ["h", "hayır", "hayir", "n", "no", "q"].include?(answer)

        @output.puts style("Lütfen 'E' (Evet) veya 'H' (Hayır) gir.", :yellow)
      end
    end

    def read_line
      raw = @input.gets
      return nil if raw.nil?
      return raw if raw.encoding == Encoding::UTF_8

      raw.encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
    end

    def build_stage_intent(problem_intent, stage_prompt)
      "Problem: #{problem_intent}\nSoru: #{stage_prompt}"
    end

    def print_error(title, message, show_env_help: false)
      @output.puts ""
      @output.puts style("[HATA] #{title}: #{message}", :bold, :red)
      return unless show_env_help

      @output.puts style("Örnek ortam değişkeni ayarı:", :yellow)
      @output.puts "  PowerShell : $env:DECISION_API_KEY = \"...\""
      @output.puts "  Bash/Zsh   : export DECISION_API_KEY=\"...\""
      @output.puts "  Varsayılan : OpenRouter (openrouter/free) | System 1 için DECISION_PROVIDER=mixroute"
    end

    def style(text, *codes)
      return text.to_s unless @color

      prefix = codes.map { |code| ANSI.fetch(code) }.join
      "#{prefix}#{text}#{ANSI.fetch(:reset)}"
    end

    def output_tty?(io)
      io.respond_to?(:tty?) && io.tty?
    end
  end
end

if $PROGRAM_NAME == __FILE__
  $stdout.sync = true
  exit(Triz::Cli.new.run)
end
