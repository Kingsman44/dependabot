terraform {
  backend "http" {}

  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.3"
    }
  }
}

locals {
  namespace = "dependabot"
}

provider "helm" {
  kubernetes {
    config_path    = var.kube_config
    config_context = var.kube_context
  }
}


resource "helm_release" "dependabot" {
  name  = "dependabot-gitlab"
  chart = "https://storage.googleapis.com/dependabot-gitlab/dependabot-gitlab-pre.tgz"

  lint              = true
  atomic            = true
  wait              = true
  dependency_update = true
  create_namespace  = true

  namespace = local.namespace

  timeout = 300

  values = [
    yamlencode({
      image = {
        repository = var.image_registry
      }
    }),
    yamlencode({
      ingress = {
        enabled = true
        annotations = {
          "traefik.ingress.kubernetes.io/router.entrypoints" = "websecure"
          "traefik.ingress.kubernetes.io/router.tls"         = "true"
        }
        hosts = [
          {
            host = var.dependabot_host
            paths = [
              "/",
              "/favicon.ico",
              "/sign_in",
              "/logout",
              "/projects",
              "/projects/*",
              "/api/*",
              "/sidekiq/*",
              "/jobs/*",
              "/assets/*",
              "/metrics"
            ]
          }
        ]
      }
    }),
    yamlencode({
      auth = {
        enabled = true
      }
    }),
    yamlencode({
      env = {
        dependabotUrl            = "https://${var.dependabot_host}"
        redisTimeout             = 3
        commandsPrefix           = "@dependabot-bot"
        updateRetry              = false
        logColor                 = false
        logLevel                 = var.log_level
        sentryIgnoredErrors      = ["Redis::CannotConnectError", "Dependabot::PrivateSourceAuthenticationFailure"]
        expireRunData            = 604800
        sentryTracesSampleRate   = "1.0"
        sentryProfilesSampleRate = "1.0"
      }
    }),
    yamlencode({
      migrationJob = {
        activeDeadlineSeconds = 600
        enableCleanup         = true
        resources = {
          requests = {
            cpu    = "250m"
            memory = "512Mi"
          }
        }
      }
      backgroundTasksJob = {
        resources = {
          requests = {
            cpu    = "250m"
            memory = "512Mi"
          }
        }
      }
    }),
    yamlencode({
      project_registration = {
        mode           = "automatic"
        allow_pattern  = "dependabot-gitlab"
        ignore_pattern = "standalone"
      }
    }),
    yamlencode({
      worker = {
        maxConcurrency = 5
        updateStrategy = {
          type = "Recreate"
        }
        startupProbe = {
          initialDelaySeconds = 30
        }
        resources = {
          requests = {
            cpu    = "250m"
            memory = "768Mi"
          }
        }
      }
    }),
    yamlencode({
      web = {
        minConcurrency = 1
        maxConcurrency = 4
        startupProbe = {
          initialDelaySeconds = 30
        }
        resources = {
          requests = {
            cpu    = "250m"
            memory = "512Mi"
          }
        }
      }
    }),
    yamlencode({
      updater = {
        resources = {
          requests = {
            cpu    = 1
            memory = "512Mi"
          }
        }
      }
    }),
    yamlencode({
      redis = {
        enabled = false
        auth = {
          enabled  = true
          password = sensitive(var.redis_password)
        }
      }
      mongodb = {
        enabled = false
      }
    }),
    yamlencode({
      metrics = {
        enabled = true
      }
    })
  ]

  set {
    name  = "image.tag"
    value = var.image_tag
  }

  set {
    name  = "updater.imagePattern"
    value = "${var.image_registry}/%<package_ecosystem>s:${var.image_tag}"
  }

  # App credentials
  set_sensitive {
    name  = "credentials.gitlab_access_token"
    value = var.gitlab_access_token
  }

  set_sensitive {
    name  = "credentials.github_access_token"
    value = var.github_access_token
  }

  set_sensitive {
    name  = "credentials.gitlab_auth_token"
    value = var.gitlab_hooks_auth_token
  }

  set_sensitive {
    name  = "credentials.secretKeyBase"
    value = var.secret_key_base
  }

  # Registry credentials
  set_sensitive {
    name  = "registriesCredentials.GITLAB_DOCKER_REGISTRY_TOKEN"
    value = var.gitlab_access_token
  }

  set_sensitive {
    name  = "registriesCredentials.GITLAB_NPM_REGISTRY_TOKEN"
    value = var.gitlab_access_token
  }

  set_sensitive {
    name  = "registriesCredentials.GITLAB_TF_REGISTRY_TOKEN"
    value = var.gitlab_access_token
  }

  set_sensitive {
    name  = "registriesCredentials.GITLAB_PYPI_TOKEN"
    value = var.gitlab_access_token
  }

  # Env
  set_sensitive {
    name  = "env.sentryDsn"
    value = var.sentry_dsn
  }

  set_sensitive {
    name  = "env.mongoDbUri"
    value = "mongodb+srv://${var.mongodb_username}:${var.mongodb_password}@${var.mongodb_host}/${var.mongodb_db_name}?retryWrites=true&w=majority&authSource=admin"
  }

  set_sensitive {
    name  = "env.redisUrl"
    value = var.redis_url
  }
}
