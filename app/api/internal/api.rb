# frozen_string_literal: true

module Internal
  class API < Grape::API
    format :json
    prefix "api"

    namespace :internal do
      mount UpdateJobs
    end
  end
end
