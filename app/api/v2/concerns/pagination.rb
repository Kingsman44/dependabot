# frozen_string_literal: true

module V2
  module Concerns
    module Pagination
      extend ActiveSupport::Concern

      included do
        helpers do
          include Pagy::Method

          params :pagination_params do
            optional :page, type: Integer, default: 1, desc: "Page number"
            optional :per_page, type: Integer, default: 25, values: 1..100, desc: "Items per page"
          end

          # Paginate a collection and set kaminari-compatible response headers.
          #
          # @param collection [ActiveRecord::Relation]
          # @return [ActiveRecord::Relation] paginated records
          def paginate(collection)
            pagy_instance, records = pagy(:countish, collection, ttl: 300, limit: params[:per_page])

            header "x-total", pagy_instance.count.to_s
            header "x-total-pages", pagy_instance.pages.to_s
            header "x-per-page", pagy_instance.limit.to_s
            header "x-page", pagy_instance.page.to_s
            header "x-offset", pagy_instance.offset.to_s

            records
          end
        end
      end
    end
  end
end
