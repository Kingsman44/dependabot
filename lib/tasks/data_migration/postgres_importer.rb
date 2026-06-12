# frozen_string_literal: true

# rubocop:disable Metrics/ClassLength, Rails/Output, Rails/Exit, Metrics/BlockLength, Metrics/MethodLength, Layout/LineLength
module MongoToPostgresMigration
  # Imports JSON data into PostgreSQL
  class PostgresImporter
    include ApplicationHelper

    attr_reader :input_dir, :stats, :id_mappings

    def initialize(input_dir: "tmp/migration_data", clear_data: false, skip_vulnerability_issues: false)
      @input_dir = input_dir
      @clear_data = clear_data
      @skip_vulnerability_issues = skip_vulnerability_issues
      @stats = {}
      @id_mappings = {}
      @errors = []
    end

    def import_all
      log(:info, "Starting PostgreSQL import from #{@input_dir}")
      puts "=" * 80

      verify_input_files
      clear_existing_data if @clear_data

      # Import in dependency order
      import_users
      import_projects
      import_update_jobs
      import_update_runs
      import_update_failures
      import_merge_requests
      import_vulnerability_issues

      print_summary
    end

    private

    def verify_input_files
      required_files = %w[
        user.json
        project.json
        merge_request.json
        update_job.json
        update_run.json
        update_failure.json
      ]

      missing = required_files.reject { |f| File.exist?(File.join(input_dir, f)) }

      return if missing.empty?

      puts "ERROR: Missing required JSON files:"
      missing.each { |f| puts "  - #{f}" }
      exit 1
    end

    def clear_existing_data
      puts "⚠ Clearing existing data..."

      ActiveRecord::Base.transaction do
        Update::Failure.delete_all
        Update::Run.delete_all
        Update::Job.delete_all
        MergeRequest.delete_all
        VulnerabilityIssue.delete_all
        Configuration.delete_all
        Project.delete_all
        User.delete_all
      end

      puts "✓ Existing data cleared\n"
    end

    def import_users
      puts "Importing Users..."
      import_model("User", "user.json") do |data|
        user = User.new(
          username: data["username"],
          role: data["role"] || "viewer",
          password: SecureRandom.hex(32),
          created_at: parse_time(data["created_at"]),
          updated_at: parse_time(data["updated_at"])
        )

        user.save!(validate: false)
        map_id("User", data["_id"], user.id)
        user
      end

      puts "  ℹ User password will need to be reset\n"
    end

    def import_projects
      puts "Importing Projects..."

      import_model("Project", "project.json") do |data|
        if forked_project_data?(data)
          legacy_project_id = data["_id"]
          @errors << "Project #{legacy_project_id}: skipped because project is a fork"
          next
        end

        project = Project.new(
          id: data["id"], # Use GitLab project ID
          name: data["name"],
          web_url: data["web_url"],
          webhook_id: data["webhook_id"],
          last_run_status: data["last_run_status"],
          last_update_run_at: parse_time(data["last_update_run_at"]),
          created_at: parse_time(data["created_at"]),
          updated_at: parse_time(data["updated_at"])
        )

        project.save!
        map_id("Project", data["_id"], project.id)

        # Import embedded configuration
        import_configuration(project, data["configuration"]) if data["configuration"]

        project
      end

      puts "  ℹ Projects will need gitlab_access_token re-configured if specific token was set\n"
    end

    def forked_project_data?(data)
      data["forked_from_id"].present? || data["forked_from_name"].present?
    end

    def import_configuration(project, config_data)
      return unless config_data

      Configuration.create!(
        project: project,
        updates: config_data["updates"] || [],
        registries: config_data["registries"] || {}
      )
    rescue StandardError => e
      @errors << "Configuration for project #{project.name}: #{e.message}"
    end

    def import_merge_requests
      puts "Importing MergeRequests..."

      import_model("MergeRequest", "merge_request.json") do |data|
        project_id = lookup_id("Project", data["project_id"])

        unless project_id
          @errors << "MergeRequest #{data['_id']}: Project not found (#{data['project_id']})"
          next
        end

        mr = MergeRequest.new(
          project_id: project_id,
          iid: data["iid"],
          state: data["state"],
          package_ecosystem: data["package_ecosystem"],
          directory: data["directory"],
          dependency_file_dir: data["dependency_file_dir"],
          branch: data["branch"],
          target_branch: data["target_branch"],
          main_dependency: data["main_dependency"],
          update_from: data["update_from"],
          update_to: data["update_to"],
          commit_message: data["commit_message"],
          web_url: data["web_url"] || "",
          auto_merge: data["auto_merge"],
          squash: data["squash"],
          vulnerability_severities: data["vulnerability_severities"] || [],
          created_at: parse_time(data["created_at"]),
          updated_at: parse_time(data["updated_at"])
        )

        mr.save!
        map_id("MergeRequest", data["_id"], mr.id)
        mr
      end
    end

    def import_update_jobs
      puts "Importing Update::Jobs..."

      import_model("Update::Job", "update_job.json") do |data|
        project_id = lookup_id("Project", data["project_id"])

        unless project_id
          @errors << "Update::Job #{data['_id']}: Project not found (#{data['project_id']})"
          next
        end

        job = Update::Job.new(
          project_id: project_id,
          package_ecosystem: data["package_ecosystem"],
          directory: data["directory"],
          cron: data["cron"],
          enabled: data["enabled"].nil? || data["enabled"],
          dependency_files: data["dependency_files"] || [],
          created_at: parse_time(data["created_at"]),
          updated_at: parse_time(data["updated_at"])
        )

        job.save!
        map_id("Update::Job", data["_id"], job.id)
        job
      end
    end

    def import_update_runs
      puts "Importing Update::Runs..."

      import_model("Update::Run", "update_run.json") do |data|
        job_id = lookup_id("Update::Job", data["job_id"])

        unless job_id
          @errors << "Update::Run #{data['_id']}: Job not found (#{data['job_id']})"
          next
        end

        run = Update::Run.new(
          update_job_id: job_id,
          status: data["status"],
          finished_at: parse_time(data["finished_at"]),
          created_at: parse_time(data["created_at"]),
          updated_at: parse_time(data["updated_at"])
        )

        run.save!
        map_id("Update::Run", data["_id"], run.id)
        run
      end
    end

    def import_update_failures
      puts "Importing Update::Failures..."

      import_model("Update::Failure", "update_failure.json") do |data|
        run_id = lookup_id("Update::Run", data["run_id"])

        unless run_id
          @errors << "Update::Failure #{data['_id']}: Run not found (#{data['run_id']})"
          next
        end

        failure = Update::Failure.new(
          update_run_id: run_id,
          klass: data["klass"],
          message: data["message"],
          backtrace: data["backtrace"],
          created_at: parse_time(data["created_at"]),
          updated_at: parse_time(data["updated_at"])
        )

        failure.save!
        map_id("Update::Failure", data["_id"], failure.id)
        failure
      end
    end

    def import_vulnerability_issues
      if @skip_vulnerability_issues
        puts "⊘ Skipping VulnerabilityIssue import (no GitHub access token)"
        return
      end

      filepath = File.join(input_dir, "vulnerability_issue.json")

      unless File.exist?(filepath)
        puts "⊘ Skipping VulnerabilityIssue import (file not found)"
        return
      end

      puts "Importing VulnerabilityIssues..."

      import_model("VulnerabilityIssue", "vulnerability_issue.json") do |data|
        project_id = lookup_id("Project", data["project_id"])

        unless project_id
          @errors << "VulnerabilityIssue #{data['_id']}: Project not found (#{data['project_id']})"
          next
        end

        # Transform package_ecosystem to advisory_ecosystem for vulnerability lookup
        advisory_ecosystem = Github::Vulnerabilities::Fetcher::PACKAGE_ECOSYSTEMS[data["package_ecosystem"]]

        unless advisory_ecosystem
          @errors << "VulnerabilityIssue #{data['_id']}: Unknown package_ecosystem '#{data['package_ecosystem']}'"
          next
        end

        # Lookup vulnerability by db_id, ghsa_id, package and advisory_ecosystem
        vulnerability = Vulnerability.find_by(
          db_id: data["vulnerability_id"],
          ghsa_id: data["vulnerability_ghsa_id"],
          package: data["package"],
          advisory_ecosystem: advisory_ecosystem
        )

        unless vulnerability
          @errors << "VulnerabilityIssue #{data['_id']}: Vulnerability not found (db_id: #{data['vulnerability_id']}, ghsa_id: #{data['vulnerability_ghsa_id']}, package: #{data['package']}, ecosystem: #{advisory_ecosystem})"
          next
        end

        issue = VulnerabilityIssue.new(
          project_id: project_id,
          vulnerability_id: vulnerability.id,
          iid: data["iid"],
          directory: data["directory"],
          package: data["package"],
          package_ecosystem: data["package_ecosystem"],
          severity: data["severity"],
          status: data["status"],
          web_url: data["web_url"] || "",
          created_at: parse_time(data["created_at"]),
          updated_at: parse_time(data["updated_at"])
        )

        issue.save!
        map_id("VulnerabilityIssue", data["_id"], issue.id)
        issue
      end
    end

    def import_model(name, filename)
      filepath = File.join(input_dir, filename)
      data = JSON.parse(File.read(filepath))

      imported = 0
      skipped = 0

      ActiveRecord::Base.transaction do
        data.each do |record|
          result = yield(record)
          if result
            imported += 1
          else
            skipped += 1
          end
        rescue StandardError => e
          skipped += 1
          @errors << "#{name} (#{record['_id'] || 'unknown'}): #{e.message}"
        end
      end

      @stats[name] = { imported: imported, skipped: skipped, total: data.count }
      puts "✓ Imported #{imported}/#{data.count} #{name} records#{" (#{skipped} skipped)" if skipped.positive?}"
    rescue StandardError => e
      puts "✗ Failed to import #{name}: #{e.message}"
      puts e.backtrace.first(5).join("\n")
      @stats[name] = { error: e.message }
    end

    def map_id(model, old_id, new_id)
      @id_mappings[model] ||= {}
      @id_mappings[model][old_id.to_s] = new_id
    end

    def lookup_id(model, old_id)
      return nil unless old_id

      @id_mappings.dig(model, old_id.to_s)
    end

    def parse_time(value)
      return nil if value.nil?

      value.is_a?(String) ? Time.zone.parse(value) : value
    end

    def print_summary
      puts "\n#{'=' * 80}"
      puts "Import Summary:"
      puts "-" * 80

      @stats.each do |model, info|
        if info[:error]
          puts "  #{model.ljust(25)} ERROR: #{info[:error]}"
        else
          status = "#{info[:imported]}/#{info[:total]}"
          status += " (#{info[:skipped]} skipped)" if info[:skipped].positive?
          puts "  #{model.ljust(25)} #{status}"
        end
      end

      if @errors.any?
        puts "\n#{'=' * 80}"
        puts "Errors (#{@errors.count}):"
        puts "-" * 80
        @errors.first(20).each { |err| puts "  • #{err}" }
        puts "  ... and #{@errors.count - 20} more" if @errors.count > 20
      end

      puts "=" * 80
      puts "Import completed!"
    end
  end
end
# rubocop:enable Metrics/ClassLength, Rails/Output, Rails/Exit, Metrics/BlockLength, Metrics/MethodLength, Layout/LineLength
