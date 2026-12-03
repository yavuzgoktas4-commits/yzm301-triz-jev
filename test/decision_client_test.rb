# frozen_string_literal: true

require "minitest/autorun"
require "triz/matrix"
require "triz/decision_client"

class DecisionClientTest < Minitest::Test
  ENV_KEYS = %w[
    DECISION_API_KEY
    DECISION_PROVIDER
    DECISION_API_URL
    DECISION_MODEL
  ].freeze

  def setup
    @saved_env = ENV_KEYS.each_with_object({}) do |key, acc|
      acc[key] = ENV.key?(key) ? ENV.fetch(key) : nil
    end
    ENV_KEYS.each { |key| ENV.delete(key) }
  end

  def teardown
    @saved_env.each do |key, value|
      if value.nil?
        ENV.delete(key)
      else
        ENV[key] = value
      end
    end
  end

  def test_missing_or_blank_api_key_raises_configuration_error
    error = assert_raises(Triz::DecisionClient::ConfigurationError) do
      Triz::DecisionClient.new
    end
    assert_includes error.message, "DECISION_API_KEY"

    ENV["DECISION_API_KEY"] = "   "
    blank_error = assert_raises(Triz::DecisionClient::ConfigurationError) do
      Triz::DecisionClient.new
    end
    assert_includes blank_error.message, "DECISION_API_KEY"
  end

  def test_default_openrouter_provider_parses_calibrated_json_and_measures_latency
    ENV["DECISION_API_KEY"] = "or-test-key"
    captured_request = nil

    fake_http = lambda do |uri:, headers:, body:|
      captured_request = { uri: uri.to_s, headers: headers, body: body }
      sleep(0.015)
      {
        "choices" => [
          {
            "message" => {
              "content" => <<~JSON
                ```json
                {
                  "probabilities": {
                    "caching_memoization": 0.80,
                    "staged_ai_human_gates": 0.02,
                    "adapter_dependency_inversion": 0.02,
                    "async_event_partitioning": 0.01,
                    "parallel_sharding": 0.15,
                    "other": 0.00
                  }
                }
                ```
              JSON
            }
          }
        ]
      }
    end

    client = Triz::DecisionClient.new(http_requester: fake_http)
    assert_equal "openrouter", client.provider
    assert_equal "https://openrouter.ai/api/v1/chat/completions", client.api_url
    assert_equal "openrouter/free", client.model

    result = client.decide(
      intent: "Uygulamam çok yavaş, API yanıtları gecikiyor",
      stage: "solution",
      options: Triz::Matrix::SOLUTION_PRINCIPLES
    )

    assert_equal "https://openrouter.ai/api/v1/chat/completions", captured_request.fetch(:uri)
    assert_equal "Bearer or-test-key", captured_request.dig(:headers, "Authorization")
    assert_equal "openrouter/free", captured_request.dig(:body, "model")
    assert_equal "json_object", captured_request.dig(:body, "response_format", "type")

    assert_equal "caching_memoization", result.fetch(:choice)
    assert_equal false, result.fetch(:fail_closed)
    assert_kind_of Float, result.fetch(:latency_ms)
    assert_operator result.fetch(:latency_ms), :>=, 5.0

    top_two = result.fetch(:top_two)
    assert_equal 2, top_two.size
    assert_equal "caching_memoization", top_two.fetch(0).fetch(0)
    assert_in_delta 0.80, top_two.fetch(0).fetch(1), 1e-6
    assert_equal "parallel_sharding", top_two.fetch(1).fetch(0)
    assert_in_delta 0.15, top_two.fetch(1).fetch(1), 1e-6

    assert_in_delta 1.0, result.fetch(:probabilities).values.sum, 1e-9
  end

  def test_systemone_endpoint_adapter_parses_mixroute_jev_response
    ENV["DECISION_API_KEY"] = "jev-test-key"
    ENV["DECISION_API_URL"] = "https://api.mixroute.ai/v1/systemone"
    captured_request = nil

    fake_http = lambda do |uri:, headers:, body:|
      captured_request = { uri: uri.to_s, headers: headers, body: body }
      {
        "model" => "jev-1.14.0",
        "answers" => {
          "improving" => {
            "type" => "choice",
            "choice" => "code_review_throughput",
            "probabilities" => {
              "latency_speed" => 0.06,
              "code_review_throughput" => 0.78,
              "code_reuse_modularity" => 0.05,
              "memory_resource_efficiency" => 0.04,
              "system_reliability" => 0.05,
              "other" => 0.02
            }
          }
        }
      }
    end

    client = Triz::DecisionClient.new(http_requester: fake_http)
    assert_equal "systemone", client.provider
    assert_equal "https://api.mixroute.ai/v1/systemone", client.api_url
    assert_equal "jev-latest", client.model

    result = client.decide(
      intent: "AI ile günde 10.000 satır kod üretiyoruz, code review darboğaz oldu",
      stage: "improving",
      options: Triz::Matrix::IMPROVING_PARAMETERS
    )

    assert_equal "jev-latest", captured_request.dig(:body, "model")
    assert_equal "code_review_throughput", result.fetch(:choice)
    assert_equal false, result.fetch(:fail_closed)
    assert_equal %w[code_review_throughput latency_speed], result.fetch(:top_two).map(&:first)
  end

  def test_fail_closed_true_when_other_is_highest
    ENV["DECISION_API_KEY"] = "test-api-key"

    fake_http = lambda do |**|
      {
        "choices" => [
          {
            "message" => {
              "content" => JSON.generate(
                "probabilities" => {
                  "latency_speed" => 0.05,
                  "code_review_throughput" => 0.05,
                  "code_reuse_modularity" => 0.05,
                  "memory_resource_efficiency" => 0.05,
                  "system_reliability" => 0.05,
                  "other" => 0.75
                }
              )
            }
          }
        ]
      }
    end

    client = Triz::DecisionClient.new(http_requester: fake_http)
    result = client.decide(
      intent: "Ofisteki klima çok ses yapıyor",
      stage: "improving",
      options: Triz::Matrix::IMPROVING_PARAMETERS
    )

    assert_equal "other", result.fetch(:choice)
    assert_equal true, result.fetch(:fail_closed)
  end

  def test_fail_closed_true_when_top_probability_below_threshold
    ENV["DECISION_API_KEY"] = "test-api-key"

    fake_http = lambda do |**|
      {
        "choices" => [
          {
            "message" => {
              "content" => JSON.generate(
                "probabilities" => {
                  "technical_mastery_review_bottleneck" => 0.05,
                  "external_dependency_risk" => 0.05,
                  "memory_overhead_stale_cache" => 0.35,
                  "architectural_complexity" => 0.44,
                  "deployment_latency" => 0.06,
                  "other" => 0.05
                }
              )
            }
          }
        ]
      }
    end

    client = Triz::DecisionClient.new(http_requester: fake_http)
    result = client.decide(
      intent: "Belirsiz mimari risk",
      stage: "worsening",
      options: Triz::Matrix::WORSENING_PARAMETERS
    )

    assert_equal "architectural_complexity", result.fetch(:choice)
    assert_equal true, result.fetch(:fail_closed)
  end

  def test_rejects_unknown_option_keys_or_invalid_probability_sum
    ENV["DECISION_API_KEY"] = "test-api-key"

    unknown_key_http = lambda do |**|
      {
        "choices" => [
          {
            "message" => {
              "content" => JSON.generate(
                "probabilities" => {
                  "hallucinated_option" => 0.90,
                  "other" => 0.10
                }
              )
            }
          }
        ]
      }
    end

    client = Triz::DecisionClient.new(http_requester: unknown_key_http)
    assert_raises(Triz::DecisionClient::ResponseError) do
      client.decide(
        intent: "Test",
        stage: "improving",
        options: Triz::Matrix::IMPROVING_PARAMETERS
      )
    end

    bad_sum_http = lambda do |**|
      {
        "choices" => [
          {
            "message" => {
              "content" => JSON.generate(
                "probabilities" => {
                  "latency_speed" => 0.20,
                  "other" => 0.10
                }
              )
            }
          }
        ]
      }
    end

    client2 = Triz::DecisionClient.new(http_requester: bad_sum_http)
    assert_raises(Triz::DecisionClient::ResponseError) do
      client2.decide(
        intent: "Test",
        stage: "improving",
        options: Triz::Matrix::IMPROVING_PARAMETERS
      )
    end
  end
end
