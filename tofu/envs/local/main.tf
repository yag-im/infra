terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 5.46.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "= 2.12.1"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "= 2.29.0"
    }
  }
}

provider "aws" {
  profile = "yag-dev"
  region  = "us-east-1"
}

provider "helm" {
  kubernetes {
    config_path    = "~/.kube/config"
    config_context = "minikube"
  }
}

provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "minikube"
}

locals {
  appstor_nodes = [
    {
      host : "host.minikube.internal"
      nfs_port : 12049
      region : "us-west-1"
      ssh_port : 2222
    },
    {
      host : "host.minikube.internal",
      nfs_port : 12050,
      region : "eu-central-1"
      ssh_port : 2200
    }
  ]
  docker_repo_prefix      = "docker.io/library"
  ovh_project_id          = "d60289206102496ba63a80be4fa0e921"
  ovh_endpoint            = "ovh-us"
  os_auth_url             = "https://auth.cloud.ovh.us/v3"
  os_identity_api_version = "3"
  os_username             = "user-rNHnXtcC2j24"
  hostnames = {
    bastion    = "bastion.${local.public_tld}"
    grafana    = "grafana.${local.public_tld}"
    otelcol_gw = "otelcol-gw.${local.private_tld}"
    webapp     = local.public_tld
  }
  public_tld     = "yag.mk"
  private_tld    = "yag.internal"
  ver_accountsvc = "dev"
  ver_appsvc     = "dev"
  ver_bastion    = "dev"
  ver_jobs       = "dev"
  ver_jukeboxsvc = "dev"
  ver_portsvc    = "dev"
  ver_sessionsvc = "dev"
  ver_sigsvc     = "dev"
  ver_sqldb      = "dev"
  ver_webapi     = "dev"
  ver_webapp     = "dev"
  ver_yagsvc     = "dev"
}

module "appsvc" {
  source          = "../../modules/appsvc"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/appsvc:${local.ver_appsvc}"
  k8s_namespace   = "default"
  replicas        = 3
  # app config
  # should be defined in "West to East" direction for smart RTT configuration
  dc_regions = ["us-west-1", "eu-central-1"]
  runners = {
    dosbox-x = {
      ver           = "2024.12.04",
      window_system = "x11",
      igpu          = false,
      dgpu          = false
    },
    dosbox-staging = {
      ver           = "0.82.0",
      window_system = "x11",
      igpu          = false,
      dgpu          = false
    },
    dosbox = {
      ver           = "0.74-3",
      window_system = "x11",
      igpu          = false,
      dgpu          = false
    },
    scummvm = {
      ver           = "2.9.0",
      window_system = "x11",
      igpu          = false,
      dgpu          = false
    },
    wine = {
      ver           = "11.0",
      window_system = "x11",
      igpu          = false,
      dgpu          = false
    },
    retroarch = {
      ver           = "1.21.0",
      window_system = "x11",
      igpu          = false,
      dgpu          = false
    },
    qemu = {
      ver           = "1.21.0",
      window_system = "x11",
      igpu          = false,
      dgpu          = false,
      memory        = 2147483648 # TODO: winxp only requirement
    }
  }
  # secrets
  sqldb_password = data.aws_ssm_parameter.sqldb_appsvc_password.value
}

module "bastion" {
  source          = "../../modules/bastion"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/bastion:${local.ver_bastion}"
  k8s_namespace   = "default"
  env             = "local"
}

module "jobs" {
  source          = "../../modules/jobs"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/jobs:${local.ver_jobs}"
  k8s_namespace   = "default"
  replicas        = 1

  enable_cluster_sync_job  = true
  enable_cluster_scale_job = false
  enable_sessions_trim_job = true
}

module "jukeboxsvc" {
  source          = "../../modules/jukeboxsvc"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/jukeboxsvc:${local.ver_jukeboxsvc}"
  k8s_namespace   = "default"
  replicas        = 3
  # app config
  # appstor_pvcs              = module.appstor_nfs.pvcs
  appstor_user               = "vagrant"
  jukebox_docker_repo_prefix = "${local.docker_repo_prefix}/jukebox"
  ovh_project_id             = local.ovh_project_id
  ovh_endpoint               = local.ovh_endpoint
  os_auth_url                = local.os_auth_url
  os_identity_api_version    = local.os_identity_api_version
  os_username                = local.os_username
  app_env                    = "local"
  signaler_host              = local.public_tld                     # this should go in headers (host) from jukebox to sigsvc for a proper routing
  signaler_uri               = "ws://10.108.160.177/webrtc/streamd" # this should be a public gw ip (check kubectl get svc -n istio-gw-public istio-gw-public output)
  stun_uri                   = "stun://stun.l.google.com:19302"
  # secrets
  sqldb_password         = data.aws_ssm_parameter.sqldb_jukeboxsvc_password.value
  ovh_application_key    = data.aws_ssm_parameter.ovh_application_key.value
  ovh_application_secret = data.aws_ssm_parameter.ovh_application_secret.value
  ovh_consumer_key       = data.aws_ssm_parameter.ovh_consumer_key.value
  os_password            = data.aws_ssm_parameter.os_password.value
}

module "webapp" {
  source          = "../../modules/webapp"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/webapp:${local.ver_webapp}"
  k8s_namespace   = "default"
  replicas        = 3
  app_env         = "dev"
}

module "portsvc" {
  source          = "../../modules/portsvc"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/portsvc:${local.ver_portsvc}"
  k8s_namespace   = "default"
  replicas        = 3
  # secrets
  sqldb_password             = data.aws_ssm_parameter.sqldb_portsvc_password.value
  twitch_oauth_client_id     = var.twitch_oauth_client_id
  twitch_oauth_client_secret = data.aws_ssm_parameter.authsvc_twitch_oauth_client_secret.value
}

module "sessionsvc" {
  source          = "../../modules/sessionsvc"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/sessionsvc:${local.ver_sessionsvc}"
  k8s_namespace   = "default"
  replicas        = 3
  # secrets
  sqldb_password = data.aws_ssm_parameter.sqldb_sessionsvc_password.value
}

module "sigsvc" {
  source          = "../../modules/sigsvc"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/sigsvc:${local.ver_sigsvc}"
  k8s_namespace   = "default"
  replicas        = 3
}

module "sqldb" {
  source        = "../../modules/sqldb"
  docker_image  = "${local.docker_repo_prefix}/sqldb:${local.ver_sqldb}"
  k8s_namespace = "default"
  # app config
  host_data_path     = "/data/postgres" # created under: /var/lib/docker/volumes/minikube-mXX/_data/data/postgres in minikube (maps into /var/lib/postgresql/data inside container)
  pgdata             = "/var/lib/postgresql/data"
  pv_name            = "sqldb-data-pv"
  storage_class_name = "csi-hostpath-sc"
  storage_size       = "5Gi"
  timezone           = var.timezone
  yag_db             = "yag"
  # users
  accountsvc_user = "accountsvc"
  appsvc_user     = "appsvc"
  authsvc_user    = "authsvc"
  jukeboxsvc_user = "jukeboxsvc"
  portsvc_user    = "portsvc"
  sessionsvc_user = "sessionsvc"
  # secrets
  accountsvc_password = data.aws_ssm_parameter.sqldb_accountsvc_password.value
  appsvc_password     = data.aws_ssm_parameter.sqldb_appsvc_password.value
  authsvc_password    = data.aws_ssm_parameter.sqldb_authsvc_password.value
  jukeboxsvc_password = data.aws_ssm_parameter.sqldb_jukeboxsvc_password.value
  portsvc_password    = data.aws_ssm_parameter.sqldb_portsvc_password.value
  sessionsvc_password = data.aws_ssm_parameter.sqldb_sessionsvc_password.value
  postgres_password   = data.aws_ssm_parameter.sqldb_postgres_password.value
}

module "webapi" {
  source          = "../../modules/webapi"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/webapi:${local.ver_webapi}"
  k8s_namespace   = "default"
  replicas        = 3
  # app config
  behind_proxy                = true
  oauthlib_insecure_transport = 1
  oauthlib_relax_token_scope  = 1
  # secrets
  secret_key                  = data.aws_ssm_parameter.authsvc_secret_key.value
  sqldb_password              = data.aws_ssm_parameter.sqldb_authsvc_password.value
  discord_oauth_client_id     = var.discord_oauth_client_id
  discord_oauth_client_secret = data.aws_ssm_parameter.authsvc_discord_oauth_client_secret.value
  google_oauth_client_id      = var.google_oauth_client_id
  google_oauth_client_secret  = data.aws_ssm_parameter.authsvc_google_oauth_client_secret.value
  reddit_oauth_client_id      = var.reddit_oauth_client_id
  reddit_oauth_client_secret  = var.reddit_oauth_client_secret
  twitch_oauth_client_id      = var.twitch_oauth_client_id
  twitch_oauth_client_secret  = data.aws_ssm_parameter.authsvc_twitch_oauth_client_secret.value
}

module "accountsvc" {
  source          = "../../modules/accountsvc"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/accountsvc:${local.ver_accountsvc}"
  k8s_namespace   = "default"
  replicas        = 3
  # app config
  app_env = "dev"
  # secrets
  sqldb_password = data.aws_ssm_parameter.sqldb_accountsvc_password.value
}

module "yagsvc" {
  source          = "../../modules/yagsvc"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/yagsvc:${local.ver_yagsvc}"
  k8s_namespace   = "default"
  replicas        = 3
  # app config
  app_env                    = "local"
  appstor_user               = "vagrant"
  dc_regions                 = ["us-west-1", "eu-central-1"]
  jukebox_docker_repo_prefix = "${local.docker_repo_prefix}/jukebox"
  ovh_project_id             = local.ovh_project_id
  ovh_endpoint               = local.ovh_endpoint
  os_auth_url                = local.os_auth_url
  os_identity_api_version    = local.os_identity_api_version
  os_username                = local.os_username
  runners = {
    dosbox-x       = { ver = "2025.10.01", window_system = "x11" }
    dosbox-staging = { ver = "0.82.0", window_system = "x11" }
    dosbox         = { ver = "0.74-3", window_system = "x11" }
    scummvm        = { ver = "2.9.0", window_system = "x11" }
    wine           = { ver = "11.0", window_system = "x11" }
    retroarch      = { ver = "1.21.0", window_system = "x11" }
    qemu           = { ver = "1.11.3", window_system = "x11", memory = 2147483648 } # TODO: winxp only requirement
  }
  signaler_host = local.public_tld                     # this should go in headers (host) from jukebox to sigsvc for a proper routing
  signaler_uri  = "ws://10.108.160.177/webrtc/streamd" # this should be a public gw ip (check kubectl get svc -n istio-gw-public istio-gw-public output)
  stun_uri      = "stun://stun.l.google.com:19302"
  # secrets
  igdb_client_id         = var.twitch_oauth_client_id
  igdb_client_secret     = data.aws_ssm_parameter.authsvc_twitch_oauth_client_secret.value
  os_password            = data.aws_ssm_parameter.os_password.value
  ovh_application_key    = data.aws_ssm_parameter.ovh_application_key.value
  ovh_application_secret = data.aws_ssm_parameter.ovh_application_secret.value
  ovh_consumer_key       = data.aws_ssm_parameter.ovh_consumer_key.value
  sqldb_password         = data.aws_ssm_parameter.sqldb_yag_password.value
}

# TODO: istio, misc and otel modules should come at the end, otherwise tofu fails to init

module "istio" {
  source          = "../../modules/istio"
  create_istio_vs = var.create_istio_vs
  k8s_namespace   = "default"

  # endpoints exposed through the istio gateways (both public and private)
  hostnames            = local.hostnames
  private_lb_subnet_id = module.ovh.private_lb_subnet_id
}

module "otel" {
  source          = "../../modules/otel"
  create_istio_vs = var.create_istio_vs
  k8s_namespace   = "otel"
  # secrets
  grafana_admin_password = data.aws_ssm_parameter.otel_grafana_admin_password.value
}
