# frozen_string_literal: true

# :reek:InstanceVariableAssumption
class RunsController < ApplicationController
  def show
    @run = Update::Run.find(params.require(:id))
    @project = @run.job.project
  end
end
