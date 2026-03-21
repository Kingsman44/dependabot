# frozen_string_literal: true

# Default page size for the web UI (projects list)
Pagy::OPTIONS[:limit] = 10

# Default page size for the API endpoints (matches former grape-kaminari default)
# Individual Grape endpoints override this via the :limit option when needed.
Pagy::OPTIONS[:api_limit] = 25

# Map param name 'per_page' for API compatibility (kaminari used 'per_page', pagy default is 'limit')
Pagy::OPTIONS[:limit_key] = "per_page"
