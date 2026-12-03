# frozen_string_literal: true

require "minitest/autorun"
require "triz/matrix"

class MatrixTest < Minitest::Test
  def test_catalog_sizes_and_other_option_presence
    assert_equal 6, Triz::Matrix::IMPROVING_PARAMETERS.size
    assert_equal 6, Triz::Matrix::WORSENING_PARAMETERS.size
    assert_equal 6, Triz::Matrix::SOLUTION_PRINCIPLES.size
    assert_equal 3, Triz::Matrix::EXAMPLE_SCENARIOS.size

    assert Triz::Matrix.valid_improving_id?("other")
    assert Triz::Matrix.valid_worsening_id?("other")
    assert Triz::Matrix.valid_principle_id?("other")
    assert Triz::Matrix.fail_closed_id?("other")
  end

  def test_expected_parameter_and_principle_ids_exist
    expected_improving = %w[
      latency_speed
      code_review_throughput
      code_reuse_modularity
      memory_resource_efficiency
      system_reliability
      other
    ]
    expected_worsening = %w[
      technical_mastery_review_bottleneck
      external_dependency_risk
      memory_overhead_stale_cache
      architectural_complexity
      deployment_latency
      other
    ]
    expected_principles = %w[
      caching_memoization
      staged_ai_human_gates
      adapter_dependency_inversion
      async_event_partitioning
      parallel_sharding
      other
    ]

    assert_equal expected_improving, Triz::Matrix.improving_ids
    assert_equal expected_worsening, Triz::Matrix.worsening_ids
    assert_equal expected_principles, Triz::Matrix.principle_ids
  end

  def test_example_scenarios_match_matrix_best_principle
    Triz::Matrix::EXAMPLE_SCENARIOS.each do |scenario|
      best = Triz::Matrix.best_principle(
        improving: scenario.fetch(:expected_improving),
        worsening: scenario.fetch(:expected_worsening)
      )

      assert_equal scenario.fetch(:expected_principle), best.fetch(:principle_id)
      refute best.fetch(:fail_closed)
      assert_operator best.fetch(:weight), :>=, 90
    end
  end

  def test_all_five_by_five_concrete_contradiction_pairs_have_recommendations
    concrete_improving = Triz::Matrix.improving_ids.reject { |id| Triz::Matrix.fail_closed_id?(id) }
    concrete_worsening = Triz::Matrix.worsening_ids.reject { |id| Triz::Matrix.fail_closed_id?(id) }

    concrete_improving.each do |improving_id|
      concrete_worsening.each do |worsening_id|
        recommendations = Triz::Matrix.recommend_principles(
          improving: improving_id,
          worsening: worsening_id
        )
        best = Triz::Matrix.best_principle(
          improving: improving_id,
          worsening: worsening_id
        )

        refute_empty recommendations
        refute recommendations.fetch(0).fetch(:fail_closed)
        assert_equal recommendations.fetch(0).fetch(:principle_id), best.fetch(:principle_id)

        weights = recommendations.map { |rec| rec.fetch(:weight) }
        assert_equal weights.sort.reverse, weights
      end
    end
  end

  def test_other_or_unknown_parameters_fail_closed
    other_improving = Triz::Matrix.best_principle(
      improving: "other",
      worsening: "external_dependency_risk"
    )
    other_worsening = Triz::Matrix.best_principle(
      improving: "latency_speed",
      worsening: "other"
    )
    unknown_pair = Triz::Matrix.recommend_principles(
      improving: "unknown_metric",
      worsening: "deployment_latency"
    )
    symbol_key_pair = Triz::Matrix.best_principle(
      improving: :latency_speed,
      worsening: :architectural_complexity
    )

    assert other_improving.fetch(:fail_closed)
    assert_equal "other", other_improving.fetch(:principle_id)

    assert other_worsening.fetch(:fail_closed)
    assert_equal "other", other_worsening.fetch(:principle_id)

    assert_equal 1, unknown_pair.size
    assert unknown_pair.fetch(0).fetch(:fail_closed)
    assert_equal "other", unknown_pair.fetch(0).fetch(:principle_id)

    assert symbol_key_pair.fetch(:fail_closed)
    assert_equal "other", symbol_key_pair.fetch(:principle_id)
  end

  def test_find_scenario_and_rules_for_principle
    scenario = Triz::Matrix.find_scenario(1)
    assert_equal "ai_code_review_bottleneck", scenario.fetch(:id)
    assert_equal scenario, Triz::Matrix.find_scenario("ai_code_review_bottleneck")
    assert_nil Triz::Matrix.find_scenario(99)

    rules = Triz::Matrix.rules_for_principle("adapter_dependency_inversion")
    refute_empty rules
    assert rules.all? { |rule| rule.fetch(:principle) == "adapter_dependency_inversion" }
    assert_empty Triz::Matrix.rules_for_principle("other")
  end

  def test_constants_are_deeply_frozen
    assert Triz::Matrix::IMPROVING_PARAMETERS.frozen?
    assert Triz::Matrix::IMPROVING_PARAMETERS.fetch("latency_speed").frozen?
    assert Triz::Matrix::WORSENING_PARAMETERS.frozen?
    assert Triz::Matrix::SOLUTION_PRINCIPLES.frozen?
    assert Triz::Matrix::SOLUTION_PRINCIPLES.fetch("caching_memoization").fetch(:tactics).frozen?
    assert Triz::Matrix::CONTRADICTION_RULES.frozen?
  end
end
