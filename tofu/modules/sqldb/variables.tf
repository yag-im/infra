variable "docker_image" {
  type = string
}

variable "k8s_namespace" {
  type = string
}

variable "host_data_path" {
  type    = string
  default = ""
}

variable "pgdata" {
  type = string
}

# cloud providers create pv-s and define their own names
variable "pv_name" {
  type    = string
  default = ""
}

variable "storage_class_name" {
  type = string
}

variable "storage_size" {
  type = string
}

variable "timezone" {
  type = string
}

variable "yag_db" {
  type = string
}

variable "yag_user" {
  type = string
}

# secrets

variable "postgres_password" {
  type = string
}

variable "yag_password" {
  type = string
}

variable "postgres_work_mem" {
  type    = string
  default = "64MB"
}
