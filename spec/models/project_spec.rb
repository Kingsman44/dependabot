# frozen_string_literal: true

describe Project, :integration do
  let(:project) { create(:project, gitlab_access_token: access_token) }
  let(:access_token) { "test-token" }

  let(:persisted_project) { described_class.find_by(name: project.name) }

  it "persists gitlab access token" do
    expect(persisted_project.gitlab_access_token).to eq(access_token)
  end

  describe "#update_job_covering" do
    it "finds a job whose configured scope covers changed directories" do
      update_job = create(
        :update_job, project: project, package_ecosystem: "bundler", directories: ["/apps/*", "/shared"]
      )

      expect(
        project.update_job_covering(package_ecosystem: "bundler", changed_directories: ["/apps/api"])
      ).to eq(update_job)
    end

    it "does not return a job outside the changed scope" do
      create(:update_job, project: project, package_ecosystem: "bundler", directories: ["/api"])

      expect(
        project.update_job_covering(package_ecosystem: "bundler", changed_directories: ["/web"])
      ).to be_nil
    end
  end
end
