# frozen_string_literal: true

module V2
  class API < Grape::API
    version "v2", using: :path

    mount Hooks::Project
    mount Hooks::System
    mount NotifyRelease
    mount Projects
  end
end
