module Markets
  class Draft
    class Unavailable < StandardError; end

    MODEL = :"claude-opus-5-5"
    MAX_FRAMES = 10
    MAX_FRAME_BYTES = 400_000

    DRAFT_SYSTEM = <<~PROMPT
      You write prediction markets for Tolchu. Viewers watch a short clip that freezes right before the decisive
      moment, then bet on what happens next. The creator filmed the clip and knows the ending. You get frames from
      the whole clip, each labeled with its timestamp in seconds.

      Return:
      - freeze_at: the last moment before the outcome can be seen or reliably guessed. Viewers should see the setup
        and the build-up, never the result.
      - question: what happens next, as a plain question of at most 60 characters. Name the subject concretely
        (the skater, #23, the dog). No hashtags, no emoji.
      - outcomes: 2 to 4 short answers, each at most 24 characters. They must not overlap, together they must cover
        what could plausibly happen, and exactly one must match what happens in the clip. Use 2 unless the clip has
        a genuine third or fourth ending.
    PROMPT

    REVIEW_SYSTEM = <<~PROMPT
      You check prediction markets for Tolchu before they go live. Viewers watch a clip that freezes at a set time,
      then bet on what happens next. You get frames from the whole clip, each labeled with its timestamp in seconds,
      plus the freeze time, the options, and the creator's answer. Decide whether a viewer could already see or
      reliably tell the answer at or before the freeze time. If they could, give the latest earlier time at which
      the answer is still hidden. If they could not, return the freeze time unchanged.
    PROMPT

    DRAFT_SCHEMA = {
      type: "object",
      additionalProperties: false,
      required: %w[freeze_at question outcomes],
      properties: {
        freeze_at: { type: "number" },
        question: { type: "string" },
        outcomes: { type: "array", items: { type: "string" } }
      }
    }.freeze

    REVIEW_SCHEMA = {
      type: "object",
      additionalProperties: false,
      required: %w[answer_visible safe_freeze_at],
      properties: {
        answer_visible: { type: "boolean" },
        safe_freeze_at: { type: "number" }
      }
    }.freeze

    def self.available?
      ENV["ANTHROPIC_API_KEY"].present?
    end

    def self.call(frames:, duration:, part: "all", question: "", outcomes: [])
      notes = [ "The clip is #{duration.round(1)} seconds long." ]
      unless part == "all"
        notes << "The creator already has question: #{question.inspect}, options: #{outcomes.compact_blank.inspect}."
        notes << "Write a fresh #{part == "pause" ? "freeze_at" : part}, different from what they have."
      end
      result = new.ask(DRAFT_SYSTEM, DRAFT_SCHEMA, frames, notes.join("\n"))
      {
        freeze_at: result["freeze_at"].to_f.clamp(0, duration),
        question: result["question"].to_s.strip.first(140),
        outcomes: Array(result["outcomes"]).map { it.to_s.strip.first(40) }.compact_blank.uniq.first(Market::MAX_OUTCOMES)
      }
    end

    def self.review(frames:, duration:, freeze_at:, outcomes:, answer:)
      notes = <<~TEXT
        The clip is #{duration.round(1)} seconds long and freezes at #{freeze_at.round(1)} seconds.
        Options: #{outcomes.compact_blank.inspect}. The creator's answer: #{answer.inspect}.
      TEXT
      result = new.ask(REVIEW_SYSTEM, REVIEW_SCHEMA, frames, notes)
      safe = result["answer_visible"] ? result["safe_freeze_at"].to_f.clamp(0, freeze_at) : freeze_at
      { freeze_at: safe }
    end

    def ask(system, schema, frames, notes)
      raise Unavailable unless self.class.available?

      message = client.messages.create(
        model: MODEL,
        max_tokens: 16_000,
        output_config: { effort: "low", format: { type: "json_schema", schema: } },
        system_: system,
        messages: [ { role: "user", content: frame_blocks(frames) + [ { type: "text", text: notes } ] } ]
      )
      raise Unavailable unless message.stop_reason == :end_turn

      text = message.content.find { it.type == :text }&.text
      JSON.parse(text.to_s)
    rescue Anthropic::Errors::APIError, JSON::ParserError => error
      Rails.logger.warn("Markets::Draft failed: #{error.class}: #{error.message}")
      raise Unavailable
    end

    private
      def client
        @client ||= Anthropic::Client.new(timeout: 30, max_retries: 1)
      end

      def frame_blocks(frames)
        frames.select { it[:image].bytesize <= MAX_FRAME_BYTES }.flat_map do |frame|
          [
            { type: "text", text: "Frame at #{frame[:at].round(1)}s" },
            { type: "image", source: { type: "base64", media_type: "image/jpeg", data: frame[:image] } }
          ]
        end
      end
  end
end
