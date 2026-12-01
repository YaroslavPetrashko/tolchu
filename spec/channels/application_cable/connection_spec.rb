require "rails_helper"

RSpec.describe ApplicationCable::Connection, type: :channel do
  it "identifies the signed-in user from the session cookie" do
    user = create(:user)
    cookies.signed[:session_id] = user.sessions.create!.id

    connect "/cable"

    expect(connection.current_user).to eq(user)
  end

  it "rejects a visitor with no session cookie" do
    expect { connect "/cable" }.to have_rejected_connection
  end

  it "rejects a cookie that points at a session that was signed out" do
    session = create(:user).sessions.create!
    cookies.signed[:session_id] = session.id
    session.destroy

    expect { connect "/cable" }.to have_rejected_connection
  end

  it "accepts an explicit public-market guest connection" do
    connect "/cable?public_markets=1"

    expect(connection.current_user).to be_nil
  end

  it "still rejects a stale session cookie on the public-market connection" do
    cookies.signed[:session_id] = 0

    expect { connect "/cable?public_markets=1" }.to have_rejected_connection
  end

  [ "Turbo::StreamsChannel", "PrivateAccountChannel" ].each do |channel|
    it "blocks guests from using #{channel} through the public connection" do
      connect "/cable?public_markets=1"
      allow(connection).to receive(:close)
      subscriptions = instance_double(ActionCable::Connection::Subscriptions)
      allow(connection).to receive(:subscriptions).and_return(subscriptions)
      expect(subscriptions).not_to receive(:execute_command)

      connection.handle_channel_command("command" => "subscribe", "identifier" => { channel: }.to_json)

      expect(connection).to have_received(:close).with(reason: "unauthorized", reconnect: false)
    end
  end

  [ nil, 1, "null", "[]", "1", "{" ].each do |identifier|
    it "closes malformed guest command #{identifier.inspect} cleanly" do
      connect "/cable?public_markets=1"
      allow(connection).to receive(:close)
      subscriptions = instance_double(ActionCable::Connection::Subscriptions)
      allow(connection).to receive(:subscriptions).and_return(subscriptions)
      expect(subscriptions).not_to receive(:execute_command)

      connection.handle_channel_command("command" => "subscribe", "identifier" => identifier)

      expect(connection).to have_received(:close).with(reason: "unauthorized", reconnect: false)
    end
  end

  it "also restricts signed-in public connections to the market channel" do
    cookies.signed[:session_id] = create(:user).sessions.create!.id
    connect "/cable?public_markets=1"
    allow(connection).to receive(:close)

    connection.handle_channel_command("command" => "subscribe", "identifier" => { channel: "Turbo::StreamsChannel" }.to_json)

    expect(connection).to have_received(:close).with(reason: "unauthorized", reconnect: false)
  end
end
