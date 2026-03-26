# frozen_string_literal: true

describe FrontendController, :anonymous_access, :integration, type: :request do
  include_context "with api helper"

  it "renders SPA shell for /projects", :aggregate_failures do
    get("/projects")

    expect_status(200)
    expect(response.body).to include('id="app"')
  end

  it "renders SPA shell for /projects/:id" do
    get("/projects/42")

    expect_status(200)
    expect(response.body).to include('id="app"')
  end

  it "renders SPA shell for /projects/runs/:id" do
    get("/projects/runs/99")

    expect_status(200)
    expect(response.body).to include('id="app"')
  end
end
