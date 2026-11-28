resource "kubernetes_deployment" "jobs" {
  metadata {
    name = "jobs-deployment"
    labels = {
      app = "jobs"
    }
    namespace = var.k8s_namespace
  }
  spec {
    replicas = var.replicas
    selector {
      match_labels = {
        app = "jobs"
      }
    }
    template {
      metadata {
        labels = {
          app = "jobs"
        }
      }
      spec {
        container {
          image             = var.docker_image
          image_pull_policy = "IfNotPresent"
          name              = "jobs"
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
              name = kubernetes_config_map.jobs.metadata[0].name
            }
          }
        }
      }
    }
  }
}

resource "kubernetes_config_map" "jobs" {
  metadata {
    name      = "jobs-cm"
    namespace = var.k8s_namespace
  }
  data = {
    JUKEBOXSVC_URL           = "http://jukeboxsvc"
    SESSIONSVC_URL           = "http://sessionsvc"
    ENABLE_CLUSTER_SYNC_JOB  = var.enable_cluster_sync_job ? "true" : "false"
    ENABLE_CLUSTER_SCALE_JOB = var.enable_cluster_scale_job ? "true" : "false"
    ENABLE_SESSIONS_TRIM_JOB = var.enable_sessions_trim_job ? "true" : "false"
  }
}
