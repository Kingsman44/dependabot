# frozen_string_literal: true

# :reek:InstanceVariableAssumption

class GrapeLogging < Grape::Middleware::Base
  class << self
    def logger
      @logger ||= CustomLogger.logger(source: "api")
    end
  end

  def before
    @start_time = Time.zone.now
  end

  def after
    attributes = {
      method: env["REQUEST_METHOD"],
      path: env["REQUEST_PATH"],
      format: env["api.format"],
      status: context.status,
      duration: (Time.zone.now - @start_time) * 1000
    }

    self.class.logger.info(::Lograge.formatter.call(attributes)) && nil
  end
end
