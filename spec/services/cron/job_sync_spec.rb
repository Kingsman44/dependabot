# frozen_string_literal: true

describe Cron::JobSync, :integration do
  let(:project) { create(:project, config_yaml: config_yaml) }
  let(:config) { project.configuration.updates }
  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          directory: "/"
          schedule:
            interval: daily
            time: "02:00"
        - package-ecosystem: docker
          directory: "/"
          schedule:
            interval: daily
            time: "02:00"
        - package-ecosystem: npm
          directory: "/"
          schedule:
            interval: daily
            time: "02:00"
    YAML
  end

  context "with new configuration", :aggregate_failures do
    it "creates jobs" do
      project.update_jobs.destroy_all

      synced_jobs = described_class.call(project)

      expect(synced_jobs.count).to eq(3)
      expect(synced_jobs.map(&:package_ecosystem)).to match_array(%w[bundler docker npm])
      expect(synced_jobs.map(&:directories)).to all(eq(["/"]))
      expect(synced_jobs.map(&:cron).uniq).to eq(["0 2 * * * UTC"])
    end
  end

  context "with multidirectory configuration" do
    let(:config_yaml) do
      <<~YAML
        version: 2
        updates:
          - package-ecosystem: bundler
            directories:
              - /api
              - /web
            schedule:
              interval: daily
      YAML
    end

    it "creates one job for the complete scope" do
      project.update_jobs.destroy_all

      expect(described_class.call(project)).to contain_exactly(
        have_attributes(package_ecosystem: "bundler", directories: ["/api", "/web"])
      )
    end
  end

  context "with changed configuration", :aggregate_failures do
    let(:modified_config) { config.dup.tap(&:pop) }

    before do
      described_class.call(project)
      project.configuration.update!(updates: modified_config)
    end

    it "removes non existing job" do
      synced_jobs = described_class.call(project)

      expect(synced_jobs.count).to eq(2)
      expect(synced_jobs.map(&:package_ecosystem)).to match_array(%w[bundler docker])
      expect(project.update_jobs.count).to eq(2)
      expect(project.update_jobs.pluck(:package_ecosystem)).to match_array(%w[bundler docker])
    end
  end
end
