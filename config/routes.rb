# frozen_string_literal: true

require "sidekiq/web"
require "sidekiq/cron/web"

Rails.application.routes.draw do
  concern :paginatable do
    get "(page/:page)", action: :projects_table, on: :collection, as: ""
  end

  mount Sidekiq::Web, at: "/sidekiq", constraints: AuthConstraint
  mount Yabeda::Prometheus::Exporter, at: "/metrics", constraints: AuthConstraint
  mount API => "/"

  root "sessions#new"

  get "healthcheck" => "health#show", as: :rails_health_check

  get "sign_in", to: "sessions#new"
  post "sign_in", to: "sessions#create"
  delete "logout", to: "sessions#destroy"

  resources :projects, only: %i[index create update destroy] do
    get "all", on: :collection, concerns: :paginatable, export: true
  end

  # Keep projects scope without requiring specific project id
  scope :projects do
    resources :jobs, only: [], export: true do
      put "execute", on: :member
      put "toggle", on: :member
    end

    resources :runs, only: [:show]
  end
end
