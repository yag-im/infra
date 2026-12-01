terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 5.64.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "= 2.12.1"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "= 2.32.0"
    }
    openstack = {
      source  = "terraform-provider-openstack/openstack"
      version = ">= 2.0.0"
    }
    ovh = {
      source  = "ovh/ovh"
      version = "= 0.48.0"
    }
  }
}

provider "aws" {
  profile = "yag-prod"
  region  = "us-east-1"
}

provider "helm" {
  kubernetes {
    config_path    = "./kubeconfig"
    config_context = "kubernetes-admin@yag-k8s"
  }
}

provider "kubernetes" {
  config_path    = "./kubeconfig"
  config_context = "kubernetes-admin@yag-k8s"
}

provider "openstack" {
  auth_url    = "https://auth.cloud.ovh.us/v3"
  domain_name = "default"
  alias       = "ovh"
}

provider "ovh" {
  alias = "ovh"
}

locals {
  region_mapping = {
    us-east-1 = "US-EAST-VA-1"
    us-west-1 = "US-WEST-OR-1"
  }

  appstor_nodes = [
    {
      host       = "192.168.12.200"
      region     = "us-east-1"
      ovh_region = local.region_mapping["us-east-1"]
    },
    {
      host       = "192.168.13.200"
      region     = "us-west-1"
      ovh_region = local.region_mapping["us-west-1"]
    }
  ]
  docker_repo_prefix = "ghcr.io/yag-im"
  #ovh_project_id = "86a6b6677ce849e8a98a58f08a94a2ae" check .env for prod value
  #ovh_endpoint = "ovh-us" check .env for prod value
  hostnames = {
    bastion    = "bastion.${local.public_tld}"
    grafana    = "grafana.${local.public_tld}"
    otelcol_gw = "otelcol-gw.${local.private_tld}"
    webapp     = local.public_tld
  }
  public_tld  = "yag.im"
  private_tld = "yag.internal"
  ver_bastion = "0.0.5"
  ver_jobs    = "0.2.0"
  ver_sigsvc  = "0.1.11"
  ver_sqldb   = "0.0.2"
  ver_webapi  = "0.3.17"
  ver_webapp  = "0.6.30"
  ver_yagsvc  = "0.1.0"
}

module "bastion" {
  source          = "../../modules/bastion"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/bastion:${local.ver_bastion}"
  k8s_namespace   = "default"
  env             = "prod"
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

module "webapp" {
  source              = "../../modules/webapp"
  create_istio_vs     = var.create_istio_vs
  docker_image        = "${local.docker_repo_prefix}/webapp:${local.ver_webapp}"
  k8s_namespace       = "default"
  replicas            = 2
  app_env             = "prod"
  ga_id               = var.ga_id
  adsense_client_id   = var.adsense_client_id
  adsense_header_slot = var.adsense_header_slot
}

# https://help.ovhcloud.com/csm/en-public-cloud-compute-terraform?id=kb_article_view&sysparm_article=KB0050797
module "ovh" {
  source = "../../modules/ovh"

  appstor = {
    flavor          = "b3-8"
    nodes           = local.appstor_nodes
    public_key_path = "${path.root}/../../modules/bastion/files/secrets/prod/id_ed25519.pub"
    volume_size     = 1000 # in GBs
  }
  k8s = {
    desired_nodes = 2
    flavor        = "d2-8"
    max_nodes     = 2
    min_nodes     = 1
    ovh_region    = local.region_mapping["us-east-1"]
  }
  networks = [
    {
      gateway : "192.168.0.1"
      ovh_region : local.region_mapping["us-east-1"]
      network : "192.168.0.0/16"
      start : "192.168.1.2" # k8s nodes will obtain IPs from this range
      end : "192.168.1.254"
    },
    {
      gateway : "192.168.0.1"
      ovh_region : local.region_mapping["us-west-1"]
      network : "192.168.0.0/16"
      start : "192.168.2.2" # k8s nodes will obtain IPs from this range
      end : "192.168.2.254"
    }
  ]
  project_id = var.ovh_project_id # OS_TENANT_ID from secrets/openrc
  vrack_id   = var.ovh_vrack_id   # check https://us.ovhcloud.com/manager/#/dedicated/vrack

  # for DNS resolution from K8S to VMs
  jukebox_nodes = [
    {
      region         = "us-east-1"
      base_ip_prefix = "192.168.12"
    },
    {
      region         = "us-west-1"
      base_ip_prefix = "192.168.13"
    }
  ]
  appstor_nodes = [
    {
      region         = "us-east-1"
      base_ip_prefix = "192.168.12"
      count          = 1
    },
    {
      region         = "us-west-1"
      base_ip_prefix = "192.168.13"
      count          = 1
    }
  ]
}

module "sigsvc" {
  source          = "../../modules/sigsvc"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/sigsvc:${local.ver_sigsvc}"
  k8s_namespace   = "default"
  replicas        = 2
}

module "sqldb" {
  source        = "../../modules/sqldb"
  docker_image  = "${local.docker_repo_prefix}/sqldb:${local.ver_sqldb}"
  k8s_namespace = "default"
  # app config
  pgdata             = "/var/lib/postgresql/data"
  pv_name            = ""
  storage_class_name = "csi-cinder-high-speed"
  storage_size       = "10Gi"
  timezone           = var.timezone
  yag_db             = "yag"
  # users
  yag_user = "yag"
  # secrets
  postgres_password = data.aws_ssm_parameter.sqldb_postgres_password.value
  yag_password      = data.aws_ssm_parameter.sqldb_yag_password.value
}

module "webapi" {
  source          = "../../modules/webapi"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/webapi:${local.ver_webapi}"
  k8s_namespace   = "default"
  replicas        = 2
  # app config
  behind_proxy = true
  # secrets
  secret_key                  = data.aws_ssm_parameter.authsvc_secret_key.value
  discord_oauth_client_id     = var.discord_oauth_client_id
  discord_oauth_client_secret = data.aws_ssm_parameter.authsvc_discord_oauth_client_secret.value
  google_oauth_client_id      = var.google_oauth_client_id
  google_oauth_client_secret  = data.aws_ssm_parameter.authsvc_google_oauth_client_secret.value
  reddit_oauth_client_id      = var.reddit_oauth_client_id
  reddit_oauth_client_secret  = data.aws_ssm_parameter.authsvc_reddit_oauth_client_secret.value
  twitch_oauth_client_id      = var.twitch_oauth_client_id
  twitch_oauth_client_secret  = data.aws_ssm_parameter.authsvc_twitch_oauth_client_secret.value
}

module "yagsvc" {
  source          = "../../modules/yagsvc"
  create_istio_vs = var.create_istio_vs
  docker_image    = "${local.docker_repo_prefix}/yagsvc:${local.ver_yagsvc}"
  k8s_namespace   = "default"
  replicas        = 2
  # app config
  app_env                    = "prod"
  appstor_user               = "debian"
  dc_regions                 = ["us-west-1", "us-east-1"]
  jukebox_docker_repo_prefix = "${local.docker_repo_prefix}/jukebox"
  ovh_project_id             = var.ovh_project_id
  ovh_endpoint               = var.ovh_endpoint
  os_auth_url                = var.os_auth_url
  os_identity_api_version    = var.os_identity_api_version
  os_username                = var.os_username
  runners = {
    dosbox-x       = { ver = "2026.10.01", window_system = "x11" }
    dosbox-staging = { ver = "0.82.0", window_system = "x11" }
    dosbox         = { ver = "0.74-3", window_system = "x11" }
    scummvm        = { ver = "2026.2.0", window_system = "x11" }
    wine           = { ver = "11.0", window_system = "x11" }
    retroarch      = { ver = "1.21.0", window_system = "x11" }
    qemu           = { ver = "latest", window_system = "x11", memory = 2147483648 } # TODO: winxp only requirement
  }
  signaler_host = local.public_tld                           # this should go in headers (host) from jukebox to sigsvc for a proper routing
  signaler_uri  = "wss://${local.public_tld}/webrtc/streamd" # this should be a public gw ip (check kubectl get svc -n istio-gw-public istio-gw-public output)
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

module "misc" {
  source          = "../../modules/misc"
  create_istio_vs = var.create_istio_vs

  # certman
  cert_manager_issuer_url = "https://acme-v02.api.letsencrypt.org/directory"
  hostnames               = local.hostnames
}

module "otel" {
  source          = "../../modules/otel"
  create_istio_vs = var.create_istio_vs
  k8s_namespace   = "otel"
  # secrets
  grafana_admin_password = data.aws_ssm_parameter.otel_grafana_admin_password.value
}
