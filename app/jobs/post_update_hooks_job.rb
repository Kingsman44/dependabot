# frozen_string_literal: true

class PostUpdateHooksJob < ApplicationJob
  queue_as :default

  def perform(_run_id); end
end
