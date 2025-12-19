# frozen_string_literal: true

require "rails_helper"

RSpec.describe DynamicJobSchedulerJob, type: :job do
  subject(:job) { described_class }

  let(:project) { create(:project, jobs_enabled: false) }

  def run_scheduler
    job.perform_now(project.id)
  end

  before do
    allow(UpdateRunnerJob).to receive(:perform_later)
  end

  context "when there are no jobs to schedule" do
    it "completes without scheduling anything" do
      run_scheduler

      expect(UpdateRunnerJob).not_to have_received(:perform_later)
    end
  end

  context "when there are enabled jobs ready to run", :aggregate_failures do
    let(:current_time) { Time.zone.now }
    let!(:job_to_run) { create(:update_job, project: project, enabled: true, next_run_at: 1.hour.ago) }
    let!(:another_job_to_run) { create(:update_job, project: project, enabled: true, next_run_at: 1.hour.ago) }

    it "schedules all ready jobs" do
      run_scheduler

      expect(UpdateRunnerJob).to have_received(:perform_later).twice
    end

    it "updates last_scheduled_at for scheduled jobs" do
      freeze_time do
        run_scheduler

        expect(job_to_run.reload.last_scheduled_at).to eq(current_time)
        expect(another_job_to_run.reload.last_scheduled_at).to eq(current_time)
      end
    end

    it "updates next_run_at for scheduled jobs" do
      freeze_time do
        run_scheduler

        expect(job_to_run.reload.next_run_at).to eq(
          Fugit::Cron.parse(job_to_run.cron).next_time(current_time).to_utc_time
        )
        expect(another_job_to_run.reload.next_run_at).to eq(
          Fugit::Cron.parse(another_job_to_run.cron).next_time(current_time).to_utc_time
        )
      end
    end

    it "passes correct parameters to UpdateRunnerJob" do
      run_scheduler

      # Assert
      expect(UpdateRunnerJob).to have_received(:perform_later).with(
        project_name: job_to_run.project.name,
        package_ecosystem: job_to_run.package_ecosystem,
        directory: job_to_run.directory
      )
    end
  end

  context "when jobs are disabled" do
    before do
      create(:update_job, project: project, enabled: false, next_run_at: 1.hour.ago)
    end

    it "does not schedule disabled jobs" do
      run_scheduler

      expect(UpdateRunnerJob).not_to have_received(:perform_later)
    end
  end

  context "when next_run_at is in the future" do
    before do
      create(:update_job, project: project, enabled: true, next_run_at: 1.hour.from_now)
    end

    it "does not schedule future jobs" do
      run_scheduler

      expect(UpdateRunnerJob).not_to have_received(:perform_later)
    end
  end

  context "when next_run_at is nil" do
    before { create(:update_job, project: project, enabled: true, next_run_at: nil) }

    it "schedules jobs with nil next_run_at" do
      run_scheduler

      expect(UpdateRunnerJob).to have_received(:perform_later)
    end
  end

  context "when scheduling fails for a job", :aggregate_failures do
    let!(:good_job) { create(:update_job, project: project, enabled: true, next_run_at: 1.hour.ago) }
    let!(:bad_job) { create(:update_job, project: project, enabled: true, next_run_at: 1.hour.ago) }

    it "continues scheduling other jobs" do
      allow(UpdateRunnerJob).to receive(:perform_later).with(
        project_name: bad_job.project.name,
        package_ecosystem: bad_job.package_ecosystem,
        directory: bad_job.directory
      ).and_raise(StandardError, "Test error")

      run_scheduler

      expect(UpdateRunnerJob).to have_received(:perform_later).with(
        project_name: good_job.project.name,
        package_ecosystem: good_job.package_ecosystem,
        directory: good_job.directory
      )
    end
  end

  context "with multiple jobs at different times", :aggregate_failures, :integration do
    before do
      create(:update_job, project: project, enabled: true, next_run_at: 2.hours.ago)
      create(:update_job, project: project, enabled: true, next_run_at: 1.minute.ago)
      create(:update_job, project: project, enabled: true, next_run_at: 1.hour.from_now)
    end

    it "schedules only ready jobs" do
      run_scheduler

      expect(UpdateRunnerJob).to have_received(:perform_later).twice
    end
  end

  context "without project scoped run" do
    let(:enabled_jobs) { Update::Job.where(id: [job_to_run.id, job_not_to_run.id]) }

    let!(:job_to_run) do
      create(:update_job, project: project, cron: "0 9 * * *", enabled: true, next_run_at: 1.hour.ago)
    end

    let!(:job_not_to_run) do
      create(:update_job, project: project, cron: "0 10 * * *", enabled: true, next_run_at: 1.hour.from_now)
    end

    before do
      allow(Update::Job).to receive(:where).and_call_original
      allow(Update::Job).to receive(:where).with(enabled: true).and_return(enabled_jobs)
    end

    it "queries all jobs without project scope" do
      job.perform_now

      expect(Update::Job).not_to have_received(:where).with(project_id: anything)
      expect(UpdateRunnerJob).to have_received(:perform_later).once
    end
  end
end
