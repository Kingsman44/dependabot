# frozen_string_literal: true

module Container
  module Rake
    # Basic rake task runner used primarily in test environments
    #
    class Runner < RunnerBase
      def call
        run_shell_cmd([{ **ENV.to_h, **env_vars }, rake_command])
      end

      private

      def rake_command
        return "bundle exec rake dependabot:test_update_files" if command == "update_files"

        command
      end
    end
  end
end
