# frozen_string_literal: true

class BaseFinder
  include ApplicationHelper

  def self.find(...)
    new(...).find
  end
end
