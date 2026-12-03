# frozen_string_literal: true

require "minitest/autorun"
require "triz/matrix"
require "triz/scorecard"

class ScorecardTest < Minitest::Test
  def sample_decision(first_id:, first_prob:, second_id:, second_prob:, latency_ms: 162.0, fail_closed: false)
    {
      choice: first_id,
      probabilities: { first_id => first_prob, second_id => second_prob },
      top_two: [[first_id, first_prob], [second_id, second_prob]],
      latency_ms: latency_ms,
      fail_closed: fail_closed
    }
  end

  def test_penalty_and_xp_rules_for_first_second_and_other_matches
    decision = sample_decision(
      first_id: "caching_memoization",
      first_prob: 0.80,
      second_id: "parallel_sharding",
      second_prob: 0.15
    )

    first_match = Triz::Scorecard.evaluate_step(
      label: "Adım 3 (Çözüm)",
      stage: "solution",
      user_choice: "caching_memoization",
      decision: decision,
      catalog: Triz::Matrix::SOLUTION_PRINCIPLES
    )
    assert_equal 0, first_match.fetch(:penalty)
    assert_equal 30, first_match.fetch(:xp)
    assert_equal :first, first_match.fetch(:match_rank)

    second_match = Triz::Scorecard.evaluate_step(
      label: "Adım 3 (Çözüm)",
      stage: "solution",
      user_choice: "parallel_sharding",
      decision: decision,
      catalog: Triz::Matrix::SOLUTION_PRINCIPLES
    )
    assert_equal 1, second_match.fetch(:penalty)
    assert_equal 15, second_match.fetch(:xp)
    assert_equal :second, second_match.fetch(:match_rank)

    other_match = Triz::Scorecard.evaluate_step(
      label: "Adım 3 (Çözüm)",
      stage: "solution",
      user_choice: "adapter_dependency_inversion",
      decision: decision,
      catalog: Triz::Matrix::SOLUTION_PRINCIPLES
    )
    assert_equal 2, other_match.fetch(:penalty)
    assert_equal 5, other_match.fetch(:xp)
    assert_equal :other, other_match.fetch(:match_rank)
  end

  def test_comparison_line_format
    decision = sample_decision(
      first_id: "caching_memoization",
      first_prob: 0.80,
      second_id: "parallel_sharding",
      second_prob: 0.15
    )

    step = Triz::Scorecard.evaluate_step(
      label: "Adım 3 (Çözüm)",
      stage: "solution",
      user_choice: "parallel_sharding",
      decision: decision,
      catalog: Triz::Matrix::SOLUTION_PRINCIPLES
    )

    expected = "Adım 3 (Çözüm): Model %80 Önbellekleme ve Ön-Hesaplama dedi " \
               "(2. güçlü: %15 Paralelleştirme ve Yatay Bölümleme). " \
               "Sen Paralelleştirme ve Yatay Bölümleme dedin → 1 ceza puanı."
    assert_equal expected, Triz::Scorecard.format_comparison_line(step)
  end

  def test_badge_assignment_tiers
    assert_equal "Altshuller Başmimarı", Triz::Scorecard.badge_for(0).fetch(:title)
    assert_equal "Altshuller Başmimarı", Triz::Scorecard.badge_for(1).fetch(:title)
    assert_equal "TRIZ Çelişki Stratejisti", Triz::Scorecard.badge_for(2).fetch(:title)
    assert_equal "TRIZ Çelişki Stratejisti", Triz::Scorecard.badge_for(3).fetch(:title)
    assert_equal "Yenilik Çırağı", Triz::Scorecard.badge_for(4).fetch(:title)
    assert_equal "Yenilik Çırağı", Triz::Scorecard.badge_for(6).fetch(:title)
  end

  def test_speed_multiplier_calculation
    speed = Triz::Scorecard.speed_analysis([
      { latency_ms: 150.0 },
      { latency_ms: 162.0 },
      { latency_ms: 174.0 }
    ])

    assert_equal 3, speed.fetch(:step_count)
    assert_in_delta 486.0, speed.fetch(:total_latency_ms), 1e-6
    assert_in_delta 162.0, speed.fetch(:average_latency_ms), 1e-6
    assert_in_delta 7500.0, speed.fetch(:baseline_ms), 1e-6
    assert_equal 46, speed.fetch(:speedup_factor)
  end

  def test_rendered_scorecard_includes_speed_and_fail_closed_box
    scorecard = Triz::Scorecard.new(
      intent: "Uygulamam çok yavaş, API yanıtları gecikiyor",
      color: false,
      steps: [
        {
          label: "Adım 1 (Problem)",
          stage: "improving",
          user_choice: "latency_speed",
          decision: sample_decision(
            first_id: "latency_speed",
            first_prob: 0.85,
            second_id: "memory_resource_efficiency",
            second_prob: 0.10,
            latency_ms: 160.0,
            fail_closed: false
          ),
          catalog: Triz::Matrix::IMPROVING_PARAMETERS
        },
        {
          label: "Adım 2 (Çelişki)",
          stage: "worsening",
          user_choice: "memory_overhead_stale_cache",
          decision: sample_decision(
            first_id: "architectural_complexity",
            first_prob: 0.40,
            second_id: "memory_overhead_stale_cache",
            second_prob: 0.35,
            latency_ms: 164.0,
            fail_closed: true
          ),
          catalog: Triz::Matrix::WORSENING_PARAMETERS
        },
        {
          label: "Adım 3 (Çözüm)",
          stage: "solution",
          user_choice: "parallel_sharding",
          decision: sample_decision(
            first_id: "caching_memoization",
            first_prob: 0.80,
            second_id: "parallel_sharding",
            second_prob: 0.15,
            latency_ms: 162.0,
            fail_closed: false
          ),
          catalog: Triz::Matrix::SOLUTION_PRINCIPLES
        }
      ]
    )

    summary = scorecard.summary
    assert_equal 2, summary.fetch(:total_penalty)
    assert_equal 60, summary.fetch(:total_xp)
    assert_equal true, summary.fetch(:fail_closed)
    assert_equal "TRIZ Çelişki Stratejisti", summary.dig(:badge, :title)

    rendered = scorecard.render
    assert_includes rendered, Triz::Scorecard::FAIL_CLOSED_MESSAGE
    assert_includes rendered, "System 1 refleks hızı: 162 ms — Generative LLM'e göre ~46x daha hızlı"
    assert_includes rendered, "TRIZ Çelişki Stratejisti"
  end

  def test_rendered_scorecard_omits_fail_closed_box_when_all_steps_confident
    scorecard = Triz::Scorecard.new(
      intent: "Kod tekrarını azaltmak için dış kütüphane ekledik ama bağımlılık/güncelleme sorunu çıktı",
      color: true,
      steps: [
        {
          label: "Adım 1 (Problem)",
          stage: "improving",
          user_choice: "code_reuse_modularity",
          decision: sample_decision(
            first_id: "code_reuse_modularity",
            first_prob: 0.90,
            second_id: "system_reliability",
            second_prob: 0.06,
            latency_ms: 140.0
          ),
          catalog: Triz::Matrix::IMPROVING_PARAMETERS
        },
        {
          label: "Adım 2 (Çelişki)",
          stage: "worsening",
          user_choice: "external_dependency_risk",
          decision: sample_decision(
            first_id: "external_dependency_risk",
            first_prob: 0.92,
            second_id: "architectural_complexity",
            second_prob: 0.05,
            latency_ms: 150.0
          ),
          catalog: Triz::Matrix::WORSENING_PARAMETERS
        },
        {
          label: "Adım 3 (Çözüm)",
          stage: "solution",
          user_choice: "adapter_dependency_inversion",
          decision: sample_decision(
            first_id: "adapter_dependency_inversion",
            first_prob: 0.88,
            second_id: "staged_ai_human_gates",
            second_prob: 0.08,
            latency_ms: 160.0
          ),
          catalog: Triz::Matrix::SOLUTION_PRINCIPLES
        }
      ]
    )

    rendered = scorecard.render
    refute_includes rendered, Triz::Scorecard::FAIL_CLOSED_MESSAGE
    assert_includes rendered, "Altshuller Başmimarı"
    assert_includes rendered, "\e["
  end
end
