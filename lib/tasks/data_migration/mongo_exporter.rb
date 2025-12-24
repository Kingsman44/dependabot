# frozen_string_literal: true

# rubocop:disable all
module MongoToPostgresMigration
  # Exports MongoDB data to JSON files
  class MongoExporter
    attr_reader :output_dir, :stats

    def initialize(output_dir: "tmp/migration_data")
      @output_dir = output_dir
      @stats = {}
      ensure_output_directory
    end

    def export_all
      puts "Starting MongoDB export to #{output_dir}"
      puts "=" * 80

      export_users
      export_projects
      export_merge_requests
      export_update_jobs
      export_update_runs
      export_update_failures
      export_vulnerability_issues

      print_summary
    end

    private

    def ensure_output_directory
      FileUtils.mkdir_p(output_dir)
    end

    def add_timestamps(hash, record)
      hash[:created_at] = record.created_at if record.respond_to?(:created_at)
      hash[:updated_at] = record.updated_at if record.respond_to?(:updated_at)
      hash
    end

    def export_users
      export_model("User", User.all) do |user|
        add_timestamps({
          _id: user.attributes["_id"].to_s,
          username: user.username,
          role: user.role
        }, user)
      end
    end

    def export_projects
      export_model("Project", Project.all) do |project|
        data = add_timestamps({
          _id: project.attributes["_id"].to_s,
          id: project.id, # GitLab project ID
          name: project.name,
          web_url: project.web_url,
          forked_from_id: project.forked_from_id,
          forked_from_name: project.forked_from_name,
          webhook_id: project.webhook_id,
          last_run_status: project.last_run_status,
          last_update_run_at: project.last_update_run_at
        }, project)

        # Export embedded configuration
        if project.configuration
          config = project.configuration
          data[:configuration] = {
            forked: config.forked,
            updates: config.updates.as_json,
            registries: {} # Skip encrypted registry credentials
          }
        end

        data
      end
    end

    def export_merge_requests
      export_model("MergeRequest", MergeRequest.all) do |mr|
        add_timestamps({
          _id: mr.attributes["_id"].to_s,
          project_id: mr.project_id.to_s,
          iid: mr.iid,
          state: mr.state,
          package_ecosystem: mr.package_ecosystem,
          directory: mr.directory,
          dependency_file_dir: mr.dependency_file_dir,
          branch: mr.branch,
          target_branch: mr.target_branch,
          target_project_id: mr.target_project_id,
          main_dependency: mr.main_dependency,
          update_from: mr.update_from,
          update_to: mr.update_to,
          commit_message: mr.commit_message,
          web_url: mr.web_url,
          auto_merge: mr.auto_merge,
          squash: mr.squash,
          vulnerability_severities: mr.vulnerability_severities
        }, mr)
      end
    end

    def export_update_jobs
      export_model("UpdateJob", Update::Job.all) do |job|
        add_timestamps({
          _id: job.attributes["_id"].to_s,
          project_id: job.project_id.to_s,
          name: job.name,
          package_ecosystem: job.package_ecosystem,
          directory: job.directory,
          cron: job.cron,
          enabled: job.enabled,
          dependency_files: job.dependency_files
        }, job)
      end
    end

    def export_update_runs
      export_model("UpdateRun", Update::Run.all) do |run|
        add_timestamps({
          _id: run.attributes["_id"].to_s,
          job_id: run.job_id.to_s,
          status: run.status,
          finished_at: run.finished_at
        }, run)
      end
    end

    def export_update_failures
      export_model("UpdateFailure", Update::Failure.all) do |failure|
        add_timestamps({
          _id: failure.attributes["_id"].to_s,
          run_id: failure.run_id.to_s,
          klass: failure.klass,
          message: failure.message,
          backtrace: failure.backtrace
        }, failure)
      end
    end

    def export_vulnerability_issues
      export_model("VulnerabilityIssue", VulnerabilityIssue.all) do |vi|
        data = add_timestamps({
          _id: vi.attributes["_id"].to_s,
          project_id: vi.project_id.to_s,
          iid: vi.iid,
          directory: vi.directory,
          package: vi.package,
          package_ecosystem: vi.package_ecosystem,
          severity: vi.severity,
          status: vi.status,
          web_url: vi.web_url
        }, vi)

        # Add vulnerability reference data for import
        if vi.vulnerability
          data[:vulnerability_id] = vi.vulnerability.id
          data[:vulnerability_ghsa_id] = extract_ghsa_id(vi.vulnerability.identifiers)
        end

        data
      end
    end

    def extract_ghsa_id(identifiers)
      return nil unless identifiers.is_a?(Array)

      identifiers.find { |id| id.to_s.start_with?("GHSA-") }
    end

    def export_model(name, collection)
      filename = "#{name.underscore}.json"
      filepath = File.join(output_dir, filename)

      records = collection.map { |record| yield(record) }

      File.write(filepath, JSON.pretty_generate(records))

      @stats[name] = records.count
      puts "✓ Exported #{records.count} #{name} records to #{filename}"
    rescue StandardError => e
      puts "✗ Failed to export #{name}: #{e.message}"
      puts e.backtrace.first(5).join("\n")
      @stats[name] = "ERROR: #{e.message}"
    end

    def print_summary
      puts "\n#{'=' * 80}"
      puts "Export Summary:"
      puts "-" * 80

      @stats.each do |model, count|
        puts "  #{model.ljust(25)} #{count}"
      end

      puts "=" * 80
      puts "Export completed! Files saved to: #{output_dir}"
    end
  end
end
# rubocop:enable all
