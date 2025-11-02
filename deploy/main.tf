terraform {
  backend "http" {}

  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.1.0"
    }

    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.38.0"
    }
  }
}

locals {
  namespace = "dependabot"
}

provider "helm" {
  kubernetes = {
    config_path    = var.kube_config
    config_context = var.kube_context
  }
}

provider "kubernetes" {
  config_path    = var.kube_config
  config_context = var.kube_context
}

resource "helm_release" "cert_manager" {
  name       = "cert-manager"
  chart      = "cert-manager"
  repository = "https://charts.jetstack.io"
  version    = "v1.19.1"

  lint             = true
  atomic           = true
  wait             = true
  create_namespace = true
  upgrade_install  = true
  take_ownership   = true

  namespace = "cert-manager"

  timeout = 300

  set = [
    {
      name  = "crds.enabled"
      value = true
    }
  ]
}

resource "kubernetes_manifest" "cert_manager_issuer" {
  manifest = {
    apiVersion = "cert-manager.io/v1"
    kind       = "ClusterIssuer"
    metadata = {
      name = "letsencrypt-prod"
    }
    spec = {
      acme = {
        email  = var.domain_email
        server = "https://acme-v02.api.letsencrypt.org/directory"
        privateKeySecretRef = {
          name = "letsencrypt-prod"
        }
        solvers = [
          {
            http01 = {
              ingress = {
                class = "traefik"
              }
            }
          }
        ]
      }
    }
  }

  depends_on = [helm_release.cert_manager]
}

resource "kubernetes_manifest" "https_redirect" {
  manifest = {
    apiVersion = "traefik.io/v1alpha1"
    kind       = "Middleware"
    metadata = {
      name      = "redirect-https"
      namespace = "kube-system"
    }
    spec = {
      redirectScheme = {
        scheme    = "https"
        permanent = true
      }
    }
  }

  depends_on = [helm_release.cert_manager]
}

resource "helm_release" "dependabot" {
  name       = "dependabot-gitlab"
  chart      = "dependabot-gitlab"
  repository = "oci://registry.gitlab.com/dependabot-gitlab/chart"
  version    = "4.0.0-pre"

  lint              = true
  atomic            = true
  wait              = true
  dependency_update = true
  create_namespace  = true
  upgrade_install   = true
  take_ownership    = true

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
        enabled   = true
        className = "traefik"
        host      = var.dependabot_host
        annotations = {
          "traefik.ingress.kubernetes.io/router.middlewares" = "kube-system-redirect-https@kubernetescrd"
          "cert-manager.io/cluster-issuer"                   = kubernetes_manifest.cert_manager_issuer.manifest.metadata.name
        }
        tls = [
          {
            hosts      = [var.dependabot_host]
            secretName = "dependabot-gitlab-tls"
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
        expireRunData            = 604800
        sentryTracesSampleRate   = "1.0"
        sentryProfilesSampleRate = "1.0"
        sentryIgnoredErrors = [
          "RedisClient::CannotConnectError",
          "Dependabot::PrivateSourceAuthenticationFailure"
        ]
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
        ignore_pattern = "standalone|release"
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
        startupDeadlineSeconds = 300
        resources = {
          requests = {
            cpu    = "750m"
            memory = "512Mi"
          }
        }
      }
    }),
    yamlencode({
      metrics = {
        enabled = true
      }
    }),
    yamlencode({
      global = {
        defaultStorageClass = "local-path"
      }
      redis = {
        enabled = true,
        master = {
          resourcesPreset = "small"
        }
      }
      mongodb = {
        enabled         = true
        resourcesPreset = "small"
        auth = {
          databases = [var.mongodb_db_name]
          usernames = [var.mongodb_username]
          passwords = [var.mongodb_password]
        }
      }
    })
  ]

  set = [
    {
      name  = "image.tag"
      value = var.image_tag
    },
    {
      name  = "updater.imagePattern"
      value = "${var.image_registry}/%<package_ecosystem>s:${var.image_tag}"
    }
  ]

  set_sensitive = [
    {
      name  = "credentials.gitlab_access_token"
      value = var.gitlab_access_token
    },
    {
      name  = "credentials.github_access_token"
      value = var.github_access_token
    },
    {
      name  = "credentials.gitlab_auth_token"
      value = var.gitlab_hooks_auth_token
    },
    {
      name  = "credentials.secretKeyBase"
      value = var.secret_key_base
    },
    {
      name  = "registriesCredentials.GITLAB_DOCKER_REGISTRY_TOKEN"
      value = var.gitlab_access_token
    },
    {
      name  = "registriesCredentials.GITLAB_NPM_REGISTRY_TOKEN"
      value = var.gitlab_access_token
    },
    {
      name  = "registriesCredentials.GITLAB_TF_REGISTRY_TOKEN"
      value = var.gitlab_access_token
    },
    {
      name  = "registriesCredentials.GITLAB_PYPI_TOKEN"
      value = var.gitlab_access_token
    },
    {
      name  = "env.sentryDsn"
      value = var.sentry_dsn
    }
  ]

  depends_on = [kubernetes_manifest.cert_manager_issuer]
}
