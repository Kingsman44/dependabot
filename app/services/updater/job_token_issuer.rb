# frozen_string_literal: true

module Updater
  # Mint and persist a per-run callback authentication token
  class JobTokenIssuer < ApplicationService
    # @param [Updater::RunStore] run_store
    # @param [Update::Run] run
    def initialize(run_store:, run:)
      @run_store = run_store
      @run = run
    end

    # @return [String] minted token
    def call
      SecureRandom.urlsafe_base64(48).tap { |token| run_store.set_token!(run, token) }
    end

    private

    attr_reader :run_store, :run
  end
end
