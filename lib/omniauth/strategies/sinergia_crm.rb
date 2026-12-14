# frozen_string_literal: true

require "omniauth-oauth2"

module OmniAuth
  module Strategies
    # OAuth2 strategy for the SinergiaCRM Portal (authorization code flow).
    class SinergiaCrm < OmniAuth::Strategies::OAuth2
      option :name, "sinergia_crm"
      # SinergiaCRM expects the client credentials in the POST body of the token request.
      option :client_options, { auth_scheme: :request_body }
      option :authorize_options, [:scope]

      # Contact and account UUIDs can overlap, so include the portal type.
      uid { "#{raw_info["portal_type"]}:#{raw_info["portal_id"]}" }

      # Only the email is returned: the name is left for the registration form and the nickname is prefilled
      info do
        email = raw_info.dig("user", "email")

        {
          email:,
          name: "",
          nickname: email.to_s.split("@").first
        }.compact
      end

      extra do
        { raw_info: }
      end

      # SinergiaCRM requires the registered redirect URI exactly, without the query string OmniAuth appends
      def callback_url
        super.split("?", 2).first
      end

      # The token response already carries the portal identity, there is no user info endpoint.
      def raw_info
        @raw_info ||= access_token.params
      end
    end
  end
end
