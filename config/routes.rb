# frozen_string_literal: true

Rails.application.routes.draw do
  concern :paginatable do
    get "(page/:page)", action: :projects_table, on: :collection, as: ""
  end

  constraints AuthConstraint do
    mount GoodJob::Engine => "/jobs"
    mount Yabeda::Prometheus::Exporter, at: "/metrics"
  end

  mount API => "/"

  root "sessions#new"

  get "healthcheck" => "health#show", as: :rails_health_check

  get "sign_in", to: "sessions#new"
  post "sign_in", to: "sessions#create"
  delete "logout", to: "sessions#destroy"

  resources :projects, only: %i[index show create update destroy], export: true do
    get "all", on: :collection, concerns: :paginatable, export: true
  end

  # Keep projects scope without requiring specific project id
  scope :projects do
    resources :jobs, only: [], export: true do
      put "execute", on: :member
      put "toggle", on: :member
    end

    resources :runs, only: [:show], export: true do
      get "logs", on: :collection, export: true
    end
  end
end
