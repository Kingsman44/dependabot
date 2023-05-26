# frozen_string_literal: true

module Support
  module E2E
    module ApiClient
      attr_reader :response

      def get(uri)
        @response = parse_response(HTTParty.get("#{base_uri}/#{uri}"))
      end

      def post(uri, params:, headers:)
        @response = parse_response(HTTParty.post("#{base_uri}/#{uri}", body: params, headers: headers))
      end

      def put(uri, params:, headers:)
        @response = parse_response(HTTParty.put("#{base_uri}/#{uri}", body: params, headers: headers))
      end

      private

      def base_uri
        @base_uri ||= "http://#{ENV['APP_HOST'] || 'localhost'}:#{ENV['APP_PORT'] || 3000}/api"
      end

      def json_header
        @json_header ||= { "Content-Type" => "application/json" }
      end

      def parse_response(resp)
        Struct.new(:code, :body).new(resp.code, JSON.parse(resp.body, symbolize_names: true))
      end
    end
  end
end
