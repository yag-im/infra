resource "kubernetes_deployment" "webapi" {
  metadata {
    name = "webapi-deployment"
    labels = {
      app = "webapi"
    }
    namespace = var.k8s_namespace
  }
  spec {
    replicas = var.replicas
    selector {
      match_labels = {
        app = "webapi"
      }
    }
    template {
      metadata {
        labels = {
          app = "webapi"
        }
      }
      spec {
        container {
          image             = var.docker_image
          image_pull_policy = "IfNotPresent"
          name              = "webapi"
          port {
            container_port = 80
          }
          resources {
            limits = {
              cpu    = "0.5"
              memory = "512Mi"
            }
            requests = {
              cpu    = "125m"
              memory = "50Mi"
            }
          }
          env_from {
            config_map_ref {
              name = kubernetes_config_map.webapi.metadata[0].name
            }
          }
          env_from {
            secret_ref {
              name = kubernetes_secret.webapi.metadata[0].name
            }
          }
        }
      }
    }
  }
}

resource "kubernetes_service" "webapi" {
  metadata {
    name      = "webapi"
    namespace = var.k8s_namespace
  }
  spec {
    selector = {
      app = "webapi"
    }
    port {
      port = 80
      name = "http"
    }
    type = "ClusterIP"
  }
}

resource "kubernetes_config_map" "webapi" {
  metadata {
    name      = "webapi-cm"
    namespace = var.k8s_namespace
  }
  data = {
    APP_BEHIND_PROXY = var.behind_proxy
    APP_YAGSVC_URL   = "http://yagsvc.default.svc.cluster.local"
  }
}

resource "kubernetes_secret" "webapi" {
  metadata {
    name      = "webapi-secret"
    namespace = var.k8s_namespace
  }
  data = {
    APP_SECRET_KEY                  = var.secret_key
    APP_DISCORD_OAUTH_CLIENT_ID     = var.discord_oauth_client_id
    APP_DISCORD_OAUTH_CLIENT_SECRET = var.discord_oauth_client_secret
    APP_GOOGLE_OAUTH_CLIENT_ID      = var.google_oauth_client_id
    APP_GOOGLE_OAUTH_CLIENT_SECRET  = var.google_oauth_client_secret
    APP_REDDIT_OAUTH_CLIENT_ID      = var.reddit_oauth_client_id
    APP_REDDIT_OAUTH_CLIENT_SECRET  = var.reddit_oauth_client_secret
    APP_TWITCH_OAUTH_CLIENT_ID      = var.twitch_oauth_client_id
    APP_TWITCH_OAUTH_CLIENT_SECRET  = var.twitch_oauth_client_secret
  }
}
