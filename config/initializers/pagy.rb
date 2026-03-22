# frozen_string_literal: true

# Load series_nav helper so the protected `series` method is available on all Pagy::Offset
# instances — used by JSON serializers to build gap-aware pagination arrays for Vue.
require "pagy/toolbox/helpers/series_nav"

# Default page size for the web UI (projects list)
Pagy::OPTIONS[:limit] = AppConfig.ui_projects_per_page

# Default page size for the API endpoints (matches former grape-kaminari default)
# Individual Grape endpoints override this via the :limit option when needed.
Pagy::OPTIONS[:api_limit] = 25

# Map param name 'per_page' for API compatibility (kaminari used 'per_page', pagy default is 'limit')
Pagy::OPTIONS[:limit_key] = "per_page"
