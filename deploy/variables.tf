# Application vars
variable "gitlab_access_token" {
  description = "Gitlab access token"
  type        = string
  sensitive   = true
}

variable "postgresql_host" {
  description = "Postgresql host"
  type        = string
}

variable "postgresql_user" {
  description = "Postgresql username"
  type        = string
}

variable "postgresql_password" {
  description = "Postgresql password"
  type        = string
  sensitive   = true
}

variable "postgresql_port" {
  description = "Postgresql port"
  type        = number
  default     = 5432
}

variable "domain_email" {
  description = "Email for dependabot-gitlab certificate generation"
  type        = string
}

variable "image_registry" {
  default     = "registry.gitlab.com/dependabot-gitlab/dependabot"
  description = "Application docker image registry"
  type        = string
}

variable "github_access_token" {
  default     = ""
  description = "Github access token"
  type        = string
  sensitive   = true
}

variable "gitlab_hooks_auth_token" {
  default     = ""
  description = "Gitlab webhook token"
  type        = string
  sensitive   = true
}

variable "secret_key_base" {
  description = "Application base key"
  type        = string
  sensitive   = true
}

variable "sentry_dsn" {
  default     = ""
  description = "Sentry DSN"
  type        = string
  sensitive   = true
}

variable "dependabot_host" {
  default     = ""
  description = "Application hostname"
  type        = string
}

variable "image_tag" {
  default     = "latest"
  description = "Application docker image tag"
  type        = string
}

variable "log_level" {
  default     = "info"
  description = "Application log level"
  type        = string
}

variable "kube_context" {
  default     = "default"
  description = "Kubernetes context"
  type        = string
}

variable "kube_config" {
  default     = "~/.kube/config"
  description = "Kubernetes config"
  type        = string
}
