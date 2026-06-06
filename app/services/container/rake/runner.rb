# frozen_string_literal: true

module Container
  module Rake
    # Basic rake task runner used primarily in test environments
    #
    class Runner < RunnerBase
      def call
        run_shell_cmd([{ **ENV.to_h, **env_vars }, command])
      end
    end
  end
end
