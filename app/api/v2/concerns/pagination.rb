# frozen_string_literal: true

module V2
  module Concerns
    module Pagination
      extend ActiveSupport::Concern

      included do
        include Grape::Kaminari

        helpers do
          params :pagination_params do
            use :pagination, max_per_page: 100
          end
        end
      end
    end
  end
end
