variable "create_istio_vs" {
  type    = string
  default = "false"
}

variable "docker_image" {
  type = string
}

variable "k8s_namespace" {
  type = string
}

variable "replicas" {
  type = number
}

# app config

variable "app_env" {
  type = string
  validation {
    condition     = contains(["local", "dev", "stage", "prod"], var.app_env)
    error_message = "app_env must be one of: local, dev, stage, prod."
  }
}

variable "appstor_user" {
  type = string
}

# should be defined in "West to East" direction for smart RTT configuration
variable "dc_regions" {
  type = list(string)
}

variable "jukebox_docker_repo_prefix" {
  type = string
}

variable "os_auth_url" {
  type = string
}

variable "os_identity_api_version" {
  type = string
}

variable "os_username" {
  type = string
}

variable "ovh_endpoint" {
  type = string
}

variable "ovh_project_id" {
  type = string
}

variable "runners" {
  type = map(object({
    ver           = string
    window_system = string
    gpu           = optional(string)
    memory        = optional(number)
  }))
}

variable "signaler_host" {
  type = string
}

variable "signaler_uri" {
  type = string
}

variable "sqldb_user" {
  type    = string
  default = "yag"
}

variable "stun_uri" {
  type = string
}

# app secrets

variable "igdb_client_id" {
  type = string
}

variable "igdb_client_secret" {
  type = string
}

variable "os_password" {
  type = string
}

variable "ovh_application_key" {
  type = string
}

variable "ovh_application_secret" {
  type = string
}

variable "ovh_consumer_key" {
  type = string
}

variable "sqldb_password" {
  type = string
}
