# frozen_string_literal: true

require "net/http"
require "uri"
require "json"

module Triz
  # Decision API client for closed-set calibrated probabilistic classification.
  #
  # Default provider: OpenRouter-compatible endpoint
  #   (https://openrouter.ai/api/v1/chat/completions, model: openrouter/free).
  # Optional provider: TypeSafe Jev / MixRoute System 1 API
  #   (DECISION_PROVIDER=mixroute or systemone, or DECISION_API_URL=.../systemone).
  #
  # Key conventions:
  # - Returned decision Hash uses Symbol keys (:choice, :probabilities, :top_two,
  #   :latency_ms, :fail_closed).
  # - Option IDs inside :probabilities and :top_two are canonical String keys.
  class DecisionClient
    class Error < StandardError; end
    class ConfigurationError < Error; end
    class ApiError < Error; end
    class ResponseError < Error; end

    DEFAULT_PROVIDER = "openrouter"
    SUPPORTED_PROVIDERS = %w[openrouter mixroute systemone].freeze

    DEFAULT_OPENROUTER_URL = "https://openrouter.ai/api/v1/chat/completions"
    DEFAULT_OPENROUTER_MODEL = "openrouter/free"

    DEFAULT_SYSTEMONE_URL = "https://api.mixroute.ai/v1/systemone"
    DEFAULT_SYSTEMONE_MODEL = "jev-latest"

    OTHER_OPTION_ID = "other"
    FAIL_CLOSED_THRESHOLD = 0.45
    PROBABILITY_SUM_TOLERANCE = 0.05

    DEFAULT_OPEN_TIMEOUT = 10
    DEFAULT_READ_TIMEOUT = 30

    STAGE_INSTRUCTIONS = {
      "improving" => "Kullanıcının yazılım mühendisliği probleminde iyileştirmek istediği ana parametreyi kapalı seçenek kümesinden seç. Uygun aday yoksa 'other' seç.",
      "worsening" => "İyileştirme yapılırken bozulan veya yan etki oluşturan çelişki parametresini kapalı seçenek kümesinden seç. Uygun aday yoksa 'other' seç.",
      "principle" => "Belirlenen çelişki için en uygun TRIZ yazılım çözüm ilkesini kapalı seçenek kümesinden seç. Uygun çözüm yoksa 'other' seç.",
      "solution" => "Belirlenen çelişki için en uygun TRIZ yazılım çözüm ilkesini kapalı seçenek kümesinden seç. Uygun çözüm yoksa 'other' seç."
    }.freeze

    attr_reader :provider, :api_url, :model

    def initialize(
      api_key: nil,
      provider: nil,
      api_url: nil,
      model: nil,
      http_requester: nil,
      open_timeout: DEFAULT_OPEN_TIMEOUT,
      read_timeout: DEFAULT_READ_TIMEOUT
    )
      @api_key = resolve_api_key(api_key)
      @provider = resolve_provider(provider, api_url)
      @api_url = resolve_api_url(api_url, @provider)
      @uri = parse_and_validate_uri(@api_url)
      @model = resolve_model(model, @provider)
      @http_requester = http_requester || method(:perform_http_post)
      @open_timeout = open_timeout
      @read_timeout = read_timeout
    end

    # Evaluates `intent` for `stage` over a closed set of `options`.
    #
    # Returns a frozen Hash:
    #   {
    #     choice: String,
    #     probabilities: { String => Float },
    #     top_two: [[String, Float], [String, Float]],
    #     latency_ms: Float,
    #     fail_closed: Boolean
    #   }
    def decide(intent:, stage:, options:)
      normalized_intent = validate_non_empty_string!(intent, "intent")
      stage_key = validate_stage!(stage)
      criteria_map = normalize_options(options)

      request_payload = build_request_payload(
        intent: normalized_intent,
        stage_key: stage_key,
        criteria_map: criteria_map
      )
      headers = build_headers

      started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      raw_response = @http_requester.call(uri: @uri, headers: headers, body: request_payload)
      elapsed_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000.0).round(1)

      parsed_response = ensure_parsed_hash(raw_response)
      raw_probabilities = extract_raw_probabilities(parsed_response, stage_key: stage_key)
      probabilities = validate_and_normalize_probabilities(raw_probabilities, criteria_map.keys)

      ranked = probabilities.sort_by { |option_id, prob| [-prob, option_id] }
      top_entry = ranked.fetch(0)
      choice = top_entry.fetch(0)
      top_probability = top_entry.fetch(1)
      top_two = ranked.first(2).map(&:freeze).freeze
      fail_closed = (choice == OTHER_OPTION_ID) || (top_probability < FAIL_CLOSED_THRESHOLD)

      {
        choice: choice,
        probabilities: probabilities.freeze,
        top_two: top_two,
        latency_ms: elapsed_ms,
        fail_closed: fail_closed
      }.freeze
    end

    private

    def resolve_api_key(override_key)
      key = override_key.nil? ? ENV.fetch("DECISION_API_KEY") : override_key
      cleaned = key.is_a?(String) ? key.strip : ""
      if cleaned.empty?
        raise ConfigurationError,
              "DECISION_API_KEY boş olamaz. Lütfen geçerli bir API anahtarı tanımlayın."
      end

      cleaned
    rescue KeyError
      raise ConfigurationError,
            "DECISION_API_KEY ortam değişkeni tanımlı değil. " \
            "Lütfen OpenRouter veya MixRoute System 1 API anahtarınızı DECISION_API_KEY olarak ayarlayın."
    end

    def resolve_provider(override_provider, override_url)
      raw = if !override_provider.nil?
              override_provider
            elsif ENV.key?("DECISION_PROVIDER")
              ENV.fetch("DECISION_PROVIDER")
            else
              inferred_url = override_url || ENV.fetch("DECISION_API_URL", "")
              systemone_url?(inferred_url) ? "systemone" : DEFAULT_PROVIDER
            end

      normalized = raw.to_s.strip.downcase
      unless SUPPORTED_PROVIDERS.include?(normalized)
        raise ConfigurationError,
              "Desteklenmeyen DECISION_PROVIDER değeri: #{normalized.inspect}. " \
              "Desteklenenler: #{SUPPORTED_PROVIDERS.join(', ')}."
      end

      normalized
    end

    def resolve_api_url(override_url, provider_name)
      return override_url.to_s.strip unless override_url.nil?

      default_url = openrouter?(provider_name) ? DEFAULT_OPENROUTER_URL : DEFAULT_SYSTEMONE_URL
      ENV.fetch("DECISION_API_URL", default_url).strip
    end

    def resolve_model(override_model, provider_name)
      return override_model.to_s.strip unless override_model.nil?

      default_model = openrouter?(provider_name) ? DEFAULT_OPENROUTER_MODEL : DEFAULT_SYSTEMONE_MODEL
      ENV.fetch("DECISION_MODEL", default_model).strip
    end

    def systemone_url?(url)
      url.to_s.downcase.include?("/systemone")
    end

    def openrouter?(provider_name = @provider)
      provider_name == "openrouter"
    end

    def parse_and_validate_uri(url)
      uri = URI.parse(url)
      unless uri.is_a?(URI::HTTP) && !uri.host&.empty?
        raise ConfigurationError, "Geçersiz DECISION_API_URL değeri: #{url.inspect}."
      end

      uri
    rescue URI::InvalidURIError => e
      raise ConfigurationError, "Geçersiz DECISION_API_URL biçimi (#{url.inspect}): #{e.message}"
    end

    def validate_non_empty_string!(value, field_name)
      unless value.is_a?(String) && !value.strip.empty?
        raise ArgumentError, "#{field_name} boş olmayan bir String olmalıdır."
      end

      value.strip
    end

    def validate_stage!(stage)
      stage_str = case stage
                  when String then stage.strip
                  when Symbol then stage.to_s.strip
                  else ""
                  end

      raise ArgumentError, "stage boş olmayan bir String veya Symbol olmalıdır." if stage_str.empty?

      stage_str
    end

    def normalize_options(options)
      criteria = case options
                 when Hash
                   normalize_hash_options(options)
                 when Array
                   normalize_array_options(options)
                 else
                   raise ArgumentError, "options bir Hash veya Array olmalıdır."
                 end

      raise ArgumentError, "options en az bir geçerli aday içermelidir." if criteria.empty?

      criteria
    end

    def normalize_hash_options(options_hash)
      options_hash.each_with_object({}) do |(option_id, metadata), acc|
        unless option_id.is_a?(String) && !option_id.strip.empty?
          raise ArgumentError, "Seçenek anahtarları boş olmayan String olmalıdır (gelen: #{option_id.inspect})."
        end

        acc[option_id] = format_option_criteria(option_id, metadata)
      end
    end

    def normalize_array_options(options_array)
      options_array.each_with_object({}) do |entry, acc|
        case entry
        when String
          raise ArgumentError, "Seçenek ID boş olamaz." if entry.strip.empty?

          acc[entry] = entry
        when Hash
          option_id = read_hash_field(entry, :id, "id")
          unless option_id.is_a?(String) && !option_id.strip.empty?
            raise ArgumentError, "Her seçenek Hash öğesi geçerli bir String id içermelidir."
          end

          acc[option_id] = format_option_criteria(option_id, entry)
        else
          raise ArgumentError, "options dizisi yalnızca String veya Hash öğeler içerebilir."
        end
      end
    end

    def format_option_criteria(option_id, metadata)
      case metadata
      when String
        cleaned = metadata.strip
        cleaned.empty? ? option_id : cleaned
      when Hash
        name = read_hash_field(metadata, :name, "name")
        triz_ref = read_hash_field(metadata, :triz_reference, "triz_reference")
        description = read_hash_field(metadata, :description, "description")
        parts = [name, triz_ref, description].compact.map { |part| part.to_s.strip }.reject(&:empty?)
        parts.empty? ? option_id : parts.join(" — ")
      else
        raise ArgumentError, "Seçenek açıklaması String veya Hash olmalıdır (#{option_id})."
      end
    end

    def read_hash_field(hash, sym_key, str_key)
      return hash.fetch(sym_key) if hash.key?(sym_key)
      return hash.fetch(str_key) if hash.key?(str_key)

      nil
    end

    def build_headers
      headers = {
        "Authorization" => "Bearer #{@api_key}",
        "Content-Type" => "application/json",
        "Accept" => "application/json"
      }
      headers["X-Title"] = "TRIZ Yenilik Algoritmasi" if openrouter?
      headers
    end

    def build_request_payload(intent:, stage_key:, criteria_map:)
      if openrouter?
        build_openrouter_payload(intent: intent, stage_key: stage_key, criteria_map: criteria_map)
      else
        build_systemone_payload(intent: intent, stage_key: stage_key, criteria_map: criteria_map)
      end
    end

    def build_systemone_payload(intent:, stage_key:, criteria_map:)
      {
        "model" => @model,
        "state" => intent,
        "questions" => {
          stage_key => {
            "type" => "choice",
            "instructions" => stage_instructions(stage_key),
            "criteria" => criteria_map
          }
        }
      }
    end

    def build_openrouter_payload(intent:, stage_key:, criteria_map:)
      option_lines = criteria_map.map { |id, desc| "- #{id}: #{desc}" }.join("\n")
      expected_keys = criteria_map.keys.map(&:inspect).join(", ")

      system_prompt = <<~PROMPT.strip
        You are a calibrated closed-set classifier for software engineering TRIZ contradiction analysis.
        Stage: #{stage_key}
        Instructions: #{stage_instructions(stage_key)}

        Rules:
        1. Evaluate ONLY the closed set of option IDs below.
        2. Return ONLY a valid JSON object matching:
           {"probabilities": {<option_id>: <float between 0.0 and 1.0>, ...}}
        3. Include EVERY option ID exactly once: [#{expected_keys}].
        4. All probabilities must be non-negative floats summing to exactly 1.0.
        5. If no concrete option reliably matches, assign the highest probability to "other".
        6. Do not include markdown fences, explanations, or extra keys.
      PROMPT

      user_prompt = <<~PROMPT.strip
        Problem / Intent:
        #{intent}

        Closed Option Set:
        #{option_lines}
      PROMPT

      {
        "model" => @model,
        "temperature" => 0.0,
        "response_format" => { "type" => "json_object" },
        "messages" => [
          { "role" => "system", "content" => system_prompt },
          { "role" => "user", "content" => user_prompt }
        ]
      }
    end

    def stage_instructions(stage_key)
      STAGE_INSTRUCTIONS.fetch(
        stage_key,
        "Verilen yazılım mühendisliği girdisi için kapalı seçenek kümesindeki en uygun adayı olasılık dağılımıyla seç."
      )
    end

    def perform_http_post(uri:, headers:, body:)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = (uri.scheme == "https")
      http.open_timeout = @open_timeout
      http.read_timeout = @read_timeout

      request = Net::HTTP::Post.new(uri.request_uri)
      headers.each { |key, value| request[key] = value }
      request.body = JSON.generate(body)

      response = http.request(request)
      unless response.is_a?(Net::HTTPSuccess)
        snippet = response.body.to_s.strip.slice(0, 300)
        raise ApiError, "Karar API isteği başarısız oldu (HTTP #{response.code}): #{snippet}"
      end

      parse_json_object(response.body.to_s, context: "HTTP yanıtı")
    rescue Net::OpenTimeout, Net::ReadTimeout => e
      raise ApiError, "Karar API zaman aşımına uğradı: #{e.message}"
    rescue SocketError, IOError, SystemCallError, Net::HTTPError => e
      raise ApiError, "Karar API ağ hatası: #{e.message}"
    end

    def ensure_parsed_hash(raw_response)
      case raw_response
      when Hash
        raw_response
      when String
        parse_json_object(raw_response, context: "Karar API yanıtı")
      else
        raise ResponseError, "Beklenmeyen API yanıt tipi: #{raw_response.class}."
      end
    end

    def parse_json_object(text, context:)
      cleaned = strip_markdown_json_fence(text)
      parsed = JSON.parse(cleaned)
      unless parsed.is_a?(Hash)
        raise ResponseError, "#{context} geçerli bir JSON nesnesi değil."
      end

      parsed
    rescue JSON::ParserError => e
      raise ResponseError, "#{context} JSON olarak ayrıştırılamadı: #{e.message}"
    end

    def strip_markdown_json_fence(text)
      stripped = text.to_s.strip
      match = stripped.match(/\A```(?:json)?\s*(.*?)\s*```\z/m)
      match ? match.captures.fetch(0).strip : stripped
    end

    def extract_raw_probabilities(parsed_response, stage_key:)
      if openrouter?
        extract_openrouter_probabilities(parsed_response)
      else
        extract_systemone_probabilities(parsed_response, stage_key: stage_key)
      end
    end

    def extract_systemone_probabilities(parsed_response, stage_key:)
      answer_probs = parsed_response.dig("answers", stage_key, "probabilities")
      return answer_probs if answer_probs.is_a?(Hash)

      direct_probs = parsed_response.dig("probabilities")
      return direct_probs if direct_probs.is_a?(Hash)

      raise ResponseError,
            "System 1 API yanıtında '#{stage_key}' için 'probabilities' alanı bulunamadı."
    end

    def extract_openrouter_probabilities(parsed_response)
      content = parsed_response.dig("choices", 0, "message", "content")
      unless content.is_a?(String) && !content.strip.empty?
        raise ResponseError, "OpenRouter yanıtında geçerli 'choices[0].message.content' bulunamadı."
      end

      payload = parse_json_object(content, context: "OpenRouter içerik JSON'u")
      probs = payload.dig("probabilities")
      return probs if probs.is_a?(Hash)

      raise ResponseError, "OpenRouter JSON içeriğinde 'probabilities' nesnesi bulunamadı."
    end

    def validate_and_normalize_probabilities(raw_probabilities, allowed_option_ids)
      unknown_keys = raw_probabilities.keys.reject { |key| allowed_option_ids.include?(key) }
      unless unknown_keys.empty?
        raise ResponseError,
              "API kapalı seçenek kümesi dışında anahtarlar döndürdü: #{unknown_keys.join(', ')}."
      end

      extracted = {}
      allowed_option_ids.each do |option_id|
        raw_value = raw_probabilities.fetch(option_id, 0.0)
        unless raw_value.is_a?(Numeric)
          raise ResponseError,
                "'#{option_id}' için sayısal olmayan olasılık değeri alındı: #{raw_value.inspect}."
        end

        prob = raw_value.to_f
        unless prob.finite? && prob >= 0.0 && prob <= 1.0
          raise ResponseError,
                "'#{option_id}' için geçersiz olasılık değeri [0.0..1.0] dışında: #{prob}."
        end

        extracted[option_id] = prob
      end

      total = extracted.values.sum
      if total <= 0.0 || (total - 1.0).abs > PROBABILITY_SUM_TOLERANCE
        raise ResponseError,
              "Olasılık dağılımı toplamı geçersiz (#{total.round(6)}); toplam 1.0 olmalıdır."
      end

      extracted.transform_values { |prob| prob / total }
    end
  end
end
