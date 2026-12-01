require "net/http"

module Markets
  class Draft
    class Unavailable < StandardError; end

    MODEL = "claude-opus-5-5"
    MAX_FRAMES = 10
    MAX_FRAME_BYTES = 400_000

    DRAFT_SYSTEM = <<~PROMPT
      Write a prediction market for Tolchu from timestamped frames of a short clip.
      Viewers see the setup, frozen before the decisive moment, and predict the ending.
      Choose freeze_at: the last time before the result can be seen or reliably guessed.
      Write a concrete plain question (at most 60 characters), without hashtags or emoji.
      Give 2 to 4 distinct, exhaustive short outcomes (at most 24 characters each), preferring 2.
      Exactly one must match the clip. Return its zero-based index as answer.
    PROMPT

    REVIEW_SYSTEM = <<~PROMPT
      Review a Tolchu prediction market from timestamped frames of the whole clip.
      Viewers see only the clip up to freeze_at, then predict its ending.
      Decide whether the creator's answer is visible or reliably identifiable at or before freeze_at.
      If so, return answer_visible true and the latest earlier safe_freeze_at hiding the result.
      Otherwise return answer_visible false and the unchanged freeze time.
    PROMPT

    DRAFT_SCHEMA = {
      type: "object", additionalProperties: false, required: %w[freeze_at question outcomes answer],
      properties: { freeze_at: { type: "number" }, question: { type: "string" },
                    outcomes: { type: "array", items: { type: "string" } }, answer: { type: "integer" } }
    }.freeze
    REVIEW_SCHEMA = {
      type: "object", additionalProperties: false, required: %w[answer_visible safe_freeze_at],
      properties: { answer_visible: { type: "boolean" }, safe_freeze_at: { type: "number" } }
    }.freeze

    def self.available?
      ENV["ANTHROPIC_API_KEY"].present?
    end

    def self.call(frames:, duration:)
      duration = clip_duration(duration)
      result = new.ask(DRAFT_SYSTEM, DRAFT_SCHEMA, frames, "Clip duration: #{duration.round(1)} seconds.")
      raw = Array(result["outcomes"]).map { |label| label.to_s.strip.first(40) }
      outcomes = raw.compact_blank.uniq.first(Market::MAX_OUTCOMES)
      index = result["answer"]
      answer = outcomes.index(raw[index]) if index.is_a?(Integer) && index.between?(0, raw.size - 1)
      raise Unavailable unless outcomes.size >= Market::MIN_OUTCOMES && answer.is_a?(Integer)

      { freeze_at: result["freeze_at"].to_f.clamp(0, duration), question: result["question"].to_s.strip.first(140), outcomes:, answer: }
    end

    def self.review(frames:, duration:, freeze_at:, outcomes:, answer:)
      duration = clip_duration(duration)
      freeze_at = freeze_at.to_f.clamp(0, duration)
      notes = "Duration: #{duration.round(1)} seconds. Freeze: #{freeze_at.round(1)} seconds. Options: #{outcomes.inspect}. Creator's answer: #{answer.inspect}."
      result = new.ask(REVIEW_SYSTEM, REVIEW_SCHEMA, frames, notes)
      safe = result["answer_visible"] == true ? result["safe_freeze_at"].to_f.clamp(0, freeze_at) : freeze_at
      { freeze_at: safe }
    end

    def self.clip_duration(duration)
      value = duration.to_f
      raise Unavailable unless value.finite? && value.positive?

      value.clamp(0, 599.9)
    end
    private_class_method :clip_duration

    def ask(system, schema, frames, notes)
      raise Unavailable unless self.class.available?

      blocks = frame_blocks(frames)
      raise Unavailable if blocks.empty?

      uri = URI("https://api.anthropic.com/v1/messages")
      request = Net::HTTP::Post.new(uri, { "content-type" => "application/json", "anthropic-version" => "2023-06-01", "x-api-key" => ENV.fetch("ANTHROPIC_API_KEY") })
      request.body = JSON.generate(model: MODEL, max_tokens: 2_000, system:,
                                   output_config: { format: { type: "json_schema", schema: } },
                                   messages: [ { role: "user", content: blocks + [ { type: "text", text: notes } ] } ])
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 30, write_timeout: 10) { |http| http.request(request) }
      raise Unavailable unless response.is_a?(Net::HTTPSuccess)

      message = JSON.parse(response.body)
      raise Unavailable unless message.is_a?(Hash) && message["stop_reason"] == "end_turn"

      text = Array(message["content"]).find { |block| block.is_a?(Hash) && block["type"] == "text" }&.fetch("text", nil)
      result = JSON.parse(text.to_s)
      raise Unavailable unless result.is_a?(Hash)

      result
    rescue JSON::ParserError, IOError, SystemCallError, Timeout::Error, SocketError, OpenSSL::SSL::SSLError, Net::HTTPBadResponse
      raise Unavailable
    end

    private
      def frame_blocks(frames)
        frames.first(MAX_FRAMES).select do |frame|
          image = frame[:image].to_s
          image.present? && image.bytesize <= MAX_FRAME_BYTES && image.match?(/\A[A-Za-z0-9+\/=]+\z/) && frame[:at].to_f.finite?
        end.flat_map do |frame|
          [ { type: "text", text: "Frame at #{frame[:at].to_f.round(1)}s" },
            { type: "image", source: { type: "base64", media_type: "image/jpeg", data: frame[:image] } } ]
        end
      end
  end
end
