module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    def connect
      set_current_user || public_market_guest? || reject_unauthorized_connection
    end

    def handle_channel_command(payload)
      if request.params["public_markets"] == "1" || current_user.nil?
        raw = payload["identifier"] if payload.is_a?(Hash)
        identifier = JSON.parse(raw) if raw.is_a?(String)
        unless identifier.is_a?(Hash) && identifier["channel"] == "MarketUpdatesChannel"
          close(reason: "unauthorized", reconnect: false)
          return
        end
      end
      super
    rescue JSON::ParserError
      close(reason: "unauthorized", reconnect: false)
    end

    private
      def public_market_guest?
        request.params["public_markets"] == "1" && cookies.signed[:session_id].nil?
      end

      def set_current_user
        if session = Session.find_by(id: cookies.signed[:session_id])
          self.current_user = session.user
        end
      end
  end
end
