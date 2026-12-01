resource "kubernetes_deployment" "yagsvc" {
  metadata {
    name = "yagsvc-deployment"
    labels = {
      app = "yagsvc"
    }
    namespace = var.k8s_namespace
  }
  spec {
    replicas = var.replicas
    selector {
      match_labels = {
        app = "yagsvc"
      }
    }
    template {
      metadata {
        labels = {
          app = "yagsvc"
        }
      }
      spec {
        # the image runs as a non-root user (uid/gid 1001), mounted secrets must be readable by it
        security_context {
          fs_group = 1001
        }
        container {
          image             = var.docker_image
          image_pull_policy = "IfNotPresent"
          name              = "yagsvc"
          port {
            container_port = 8080
          }
          resources {
            limits = {
              cpu    = "1"
              memory = "1Gi"
            }
            requests = {
              cpu    = "250m"
              memory = "128Mi"
            }
          }
          env_from {
            config_map_ref {
              name = kubernetes_config_map.yagsvc.metadata[0].name
            }
          }
          env_from {
            secret_ref {
              name = kubernetes_secret.yagsvc_env.metadata[0].name
            }
          }
          liveness_probe {
            http_get {
              path = "/healthz"
              port = 8080
            }
            initial_delay_seconds = 10
            period_seconds        = 30
            timeout_seconds       = 3
          }
          readiness_probe {
            http_get {
              path = "/readyz"
              port = 8080
            }
            initial_delay_seconds = 5
            period_seconds        = 10
            timeout_seconds       = 3
          }
          volume_mount {
            name       = "yagsvc-ssh-keys-volume"
            mount_path = "/opt/yag/yagsvc/.ssh"
            read_only  = true
          }
        }
        volume {
          name = "yagsvc-ssh-keys-volume"
          secret {
            secret_name  = kubernetes_secret.yagsvc_ssh_keys.metadata[0].name
            default_mode = "0440"
          }
        }
      }
    }
  }
}

resource "kubernetes_service" "yagsvc" {
  metadata {
    name      = "yagsvc"
    namespace = var.k8s_namespace
  }
  spec {
    selector = {
      app = "yagsvc"
    }
    port {
      port        = 80
      target_port = 8080
      name        = "http"
    }
    type = "ClusterIP"
  }
}

resource "kubernetes_config_map" "yagsvc" {
  metadata {
    name      = "yagsvc-cm"
    namespace = var.k8s_namespace
  }
  data = {
    # service
    APP_ENVIRONMENT = var.app_env
    APP_LOG_LEVEL   = "DEBUG"
    # sqldb
    APP_DB_HOST              = "sqldb.default.svc.cluster.local"
    APP_DB_PORT              = 5432
    APP_DB_USER              = var.sqldb_user
    APP_DB_NAME              = "yag"
    APP_SQLDB_ENGINE_OPTIONS = jsonencode({ "pool_pre_ping" : true, "pool_size" : 3, "max_overflow" : 3, "pool_timeout" : 10, "pool_recycle" : 120 })
    # app: data centers should go from West to East for the smart RTT configuration
    APP_DATA_CENTERS = jsonencode(var.dc_regions)
    APP_RUNNERS_CONF = jsonencode(var.runners)
    # jukebox
    APP_APPSTOR_USER                                      = var.appstor_user
    APP_FPS                                               = 60
    APP_JUKEBOX_CONTAINER_APP_DIR                         = "/opt/yag"
    APP_JUKEBOX_CONTAINER_ENV_GST_DEBUG                   = "3,ximagesrc:3,webrtcsink:3,pulsesrc:4,webrtcbin:4,webrtcsrc-signaller:3,vadisplay:3,webrtcsrc-signaller:7"
    APP_JUKEBOX_CONTAINER_STREAMD_LOADING_DURATION        = 5
    APP_JUKEBOX_CONTAINER_STREAMD_MAX_INACTIVITY_DURATION = 600
    APP_JUKEBOX_CONTAINER_USER                            = "gamer"
    APP_JUKEBOX_DOCKER_REPO_PREFIX                        = var.jukebox_docker_repo_prefix
    APP_RESERVE_ADMIN_CPU_CORE                            = false
    APP_SIGNALER_HOST                                     = var.signaler_host
    APP_SIGNALER_URI                                      = var.signaler_uri
    APP_STUN_URI                                          = var.stun_uri
    # jukebox: OVH and OpenStack APIs
    APP_OVH_ENDPOINT            = var.ovh_endpoint
    APP_OVH_PROJECT_ID          = var.ovh_project_id
    APP_OS_AUTH_URL             = var.os_auth_url
    APP_OS_IDENTITY_API_VERSION = var.os_identity_api_version
    APP_OS_USERNAME             = var.os_username
    # opentelemetry
    OTEL_SERVICE_NAME     = "yagsvc"
    OTEL_TRACES_EXPORTER  = "none"
    OTEL_METRICS_EXPORTER = "none"
    OTEL_LOGS_EXPORTER    = "none"
  }
}

resource "kubernetes_secret" "yagsvc_env" {
  metadata {
    name      = "yagsvc-secret"
    namespace = var.k8s_namespace
  }
  data = {
    APP_DB_PASSWORD            = var.sqldb_password
    APP_IGDB_CLIENT_ID         = var.igdb_client_id
    APP_IGDB_CLIENT_SECRET     = var.igdb_client_secret
    APP_OVH_APPLICATION_KEY    = var.ovh_application_key
    APP_OVH_APPLICATION_SECRET = var.ovh_application_secret
    APP_OVH_CONSUMER_KEY       = var.ovh_consumer_key
    APP_OS_PASSWORD            = var.os_password
  }
}

# appstor ssh keys (used to clone apps on appstor nodes)
resource "kubernetes_secret" "yagsvc_ssh_keys" {
  metadata {
    name      = "yagsvc-ssh-keys"
    namespace = var.k8s_namespace
  }
  data = {
    "id_ed25519"     = file("${path.module}/files/secrets/${var.app_env}/id_ed25519")
    "id_ed25519.pub" = file("${path.module}/files/secrets/${var.app_env}/id_ed25519.pub")
  }
  type = "Opaque"
}
