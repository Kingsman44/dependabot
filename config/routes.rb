# frozen_string_literal: true

Rails.application.routes.draw do
  if AppConfig.standalone?
    # Standalone mode starts web server with just internal api endpoint
    mount API => "/"
    get "healthcheck" => "health#show", as: :rails_health_check
  else
    constraints AdminConstraint do
      mount GoodJob::Engine => "/jobs"
    end

    constraints AuthConstraint do
      mount Yabeda::Prometheus::Exporter, at: "/metrics"
    end

    mount API => "/"

    root "sessions#new"

    get "healthcheck" => "health#show", as: :rails_health_check

    get "sign_in", to: "sessions#new"
    post "sign_in", to: "sessions#create"
    delete "logout", to: "sessions#destroy"

    # SPA shell — HTML-only routes served before JSON resource routes
    constraints(->(req) { req.format.html? }) do
      get "projects", to: "frontend#index", as: :projects_spa
      get "projects/*path", to: "frontend#index", as: :projects_spa_catchall
    end

    resources :projects, only: %i[show create update destroy], export: true do
      get "all", on: :collection, export: true
      put "toggle", on: :member, export: true
    end

    # Keep projects scope without requiring specific project id
    scope :projects do
      resources :jobs, only: [], export: true do
        put "execute", on: :member
        put "toggle", on: :member
        get "show", on: :member, export: true
        get "runs", on: :member
      end

      resources :runs, only: [], export: true do
        get "logs", on: :collection, export: true
      end

      get "runs/:id", to: "runs#show", as: :run, export: true
    end
  end
end
