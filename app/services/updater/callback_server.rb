# frozen_string_literal: true

require "puma"

module Updater
  # Local Puma server exposing internal updater callbacks for standalone runs.
  class CallbackServer
    HOST = "127.0.0.1"

    class << self
      # @return [String, nil]
      attr_reader :current_url

      # @param run_store [Updater::RunStore]
      # @return [Updater::CallbackServer]
      def start(run_store:)
        new(run_store: run_store).tap(&:start)
      end

      # @return [void]
      def clear_current_url!
        @current_url = nil
      end

      private

      # @param url [String]
      # @return [String]
      def current_url!(url)
        @current_url = url
      end
    end

    # @param run_store [Updater::RunStore]
    def initialize(run_store:)
      @run_store = run_store
      @server = nil
    end

    # @return [void]
    def start
      @server = Puma::Server.new(app)
      server.add_tcp_listener(HOST, 0)
      server.run
      self.class.send(:current_url!, url)
    end

    # @return [String]
    def url
      "http://#{HOST}:#{port}/api/internal"
    end

    # @return [void]
    def stop
      server&.halt(true)
      self.class.clear_current_url!
    end

    private

    attr_reader :run_store, :server

    # @return [Integer]
    def port
      server.connected_ports.first
    end

    # @return [#call]
    def app
      Updater::RunStore::Middleware.new(Internal::API, run_store)
    end
  end
end
