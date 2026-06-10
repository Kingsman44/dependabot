# frozen_string_literal: true

class API < Grape::API
  format :json

  rescue_from :grape_exceptions do |error|
    error!(error.message, 400)
  end
  rescue_from ActiveRecord::RecordNotFound do |e|
    error!(e.message.split(" with").first, 404)
  end
  rescue_from :all do |error|
    ApplicationHelper.log_error(error)
    error!(error, 500)
  end

  use GrapeLogging

  mount V2::API unless Rails.env.standalone?
  mount Internal::API
end
