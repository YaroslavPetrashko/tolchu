require "rails_helper"

RSpec.describe Markets::Draft do
  let(:frames) { [ { at: 1.2, image: "aGVsbG8=" } ] }
  let(:draft) { { "freeze_at" => 100, "question" => "  What happens?  ", "outcomes" => [ " Yes ", "", "No", "Yes" ], "answer" => 3 } }

  it "normalizes draft labels and remaps the answer after deduplication" do
    allow_any_instance_of(described_class).to receive(:ask).and_return(draft)

    expect(described_class.call(frames:, duration: 8)).to eq(question: "What happens?", freeze_at: 8, outcomes: [ "Yes", "No" ], answer: 0)
  end

  it "rejects unusable AI answers and outcome sets" do
    [ draft.merge("answer" => 9), draft.merge("outcomes" => [ "Yes", "Yes" ]) ].each do |result|
      allow_any_instance_of(described_class).to receive(:ask).and_return(result)
      expect { described_class.call(frames:, duration: 8) }.to raise_error(described_class::Unavailable)
    end
  end

  it "never moves a reviewed freeze point later than the selected point" do
    allow_any_instance_of(described_class).to receive(:ask).and_return("answer_visible" => true, "safe_freeze_at" => 20)
    expect(described_class.review(frames:, duration: 8, freeze_at: 3, outcomes: [ "Yes", "No" ], answer: "Yes")).to eq(freeze_at: 3)

    allow_any_instance_of(described_class).to receive(:ask).and_return("answer_visible" => true, "safe_freeze_at" => -1)
    expect(described_class.review(frames:, duration: 8, freeze_at: 3, outcomes: [ "Yes", "No" ], answer: "Yes")).to eq(freeze_at: 0)
  end

  it "fails gracefully before requesting anything when no API key is configured" do
    allow(described_class).to receive(:available?).and_return(false)
    expect(Net::HTTP).not_to receive(:start)
    expect { described_class.call(frames:, duration: 8) }.to raise_error(described_class::Unavailable)
  end

  it "bounds frame count and filters oversized or malformed frames" do
    service = described_class.new
    blocks = service.send(:frame_blocks, [ { at: 0, image: "a" * (described_class::MAX_FRAME_BYTES + 1) },
                                           { at: 1, image: "data:image/jpeg;base64,aGVsbG8=" } ] + frames * 20)
    expect(blocks.count { |block| block[:type] == "image" }).to eq(described_class::MAX_FRAMES - 2)
  end

  it "turns API errors and malformed responses into an unavailable result" do
    allow(described_class).to receive(:available?).and_return(true)
    allow(ENV).to receive(:fetch).with("ANTHROPIC_API_KEY").and_return("test-key")
    http = double("HTTP")
    allow(Net::HTTP).to receive(:start).and_yield(http)
    response = Net::HTTPOK.new("1.1", "200", "OK")
    allow(response).to receive(:body).and_return("not JSON")
    allow(http).to receive(:request).and_return(response)

    expect { described_class.call(frames:, duration: 8) }.to raise_error(described_class::Unavailable)
    allow(http).to receive(:request).and_raise(Net::ReadTimeout)
    expect { described_class.call(frames:, duration: 8) }.to raise_error(described_class::Unavailable)
  end

  it "uses structured output and sends only the selected frames to Claude" do
    allow(described_class).to receive(:available?).and_return(true)
    allow(ENV).to receive(:fetch).with("ANTHROPIC_API_KEY").and_return("test-key")
    http = double("HTTP")
    allow(Net::HTTP).to receive(:start).and_yield(http)
    response = Net::HTTPOK.new("1.1", "200", "OK")
    allow(response).to receive(:body).and_return({ stop_reason: "end_turn", content: [ { type: "text", text: draft.to_json } ] }.to_json)
    expect(http).to receive(:request) do |request|
      expect(request["x-api-key"]).to eq("test-key")
      body = JSON.parse(request.body)
      expect(body.dig("output_config", "format", "type")).to eq("json_schema")
      expect(body.dig("messages", 0, "content", 1, "source", "data")).to eq("aGVsbG8=")
      response
    end

    expect(described_class.call(frames:, duration: 8)).to include(answer: 0)
  end
end
