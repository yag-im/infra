locals {
  conf_dir   = "/etc/postgresql"
  pgdata_dir = "${var.pgdata}/pgdata"
}

resource "kubernetes_persistent_volume" "sqldb_data_local" {
  count = var.storage_class_name == "csi-hostpath-sc" ? 1 : 0
  metadata {
    labels = {
      app = "sqldb"
    }
    name = var.pv_name
  }
  spec {
    access_modes = ["ReadWriteOnce"]
    capacity = {
      storage = var.storage_size
    }
    persistent_volume_source {
      host_path {
        path = var.host_data_path
      }
    }
    storage_class_name = var.storage_class_name
  }
}

# resource "kubernetes_persistent_volume" "sqldb_data_cinder" {
#   count = var.storage_class_name == "csi-cinder-high-speed" ? 1 : 0
#   metadata {
#     labels = {
#       app = "sqldb"
#     }
#     name = var.pv_name
#   }
#   spec {
#     access_modes = ["ReadWriteOnce"]
#     capacity = {
#       storage = var.storage_size
#     }
#     persistent_volume_reclaim_policy = "Retain"
#     persistent_volume_source {
#       csi {
#         driver = "cinder.csi.openstack.org"
#         volume_handle = "dummy_volume_handle"
#       }      
#     }
#     storage_class_name = var.storage_class_name
#     volume_mode = "Block"
#   }
# }

resource "kubernetes_persistent_volume_claim" "sqldb_data" {
  metadata {
    labels = {
      app = "sqldb"
    }
    name      = "sqldb-data-pvc"
    namespace = var.k8s_namespace
  }
  spec {
    access_modes = ["ReadWriteOnce"]
    resources {
      requests = {
        storage = var.storage_size
      }
    }
    storage_class_name = var.storage_class_name
    volume_name        = var.pv_name
  }
}

resource "kubernetes_stateful_set" "sqldb" {
  metadata {
    name = "sqldb-stateful-set"
    labels = {
      app = "sqldb"
    }
    namespace = var.k8s_namespace
  }
  spec {
    service_name = "sqldb"
    replicas     = 1
    selector {
      match_labels = {
        app = "sqldb"
      }
    }
    template {
      metadata {
        labels = {
          app = "sqldb"
        }
        annotations = {
          # rolls the pod whenever the postgres config changes
          "checksum/postgres-conf" = sha256(jsonencode(kubernetes_config_map.sqldb_conf.data))
        }
      }
      spec {
        container {
          # command = [ "sh", "-c", "echo Starting container... && sleep 6000" ]
          image             = var.docker_image
          image_pull_policy = "IfNotPresent"
          name              = "sqldb"
          args = [
            "postgres",
            "-c", "config_file=${local.conf_dir}/postgresql.conf",
          ]
          env_from {
            config_map_ref {
              name = kubernetes_config_map.sqldb.metadata[0].name
            }
          }
          env_from {
            secret_ref {
              name = kubernetes_secret.sqldb.metadata[0].name
            }
          }
          port {
            container_port = 5432
            name           = "postgres"
          }
          resources {
            limits = {
              cpu    = "0.5"
              memory = "512Mi"
            }
            requests = {
              cpu    = "250m"
              memory = "50Mi"
            }
          }
          volume_mount {
            name       = "sqldb-data-mount"
            mount_path = var.pgdata
          }
          volume_mount {
            name       = "sqldb-conf-mount"
            mount_path = local.conf_dir
            read_only  = true
          }
          lifecycle {
            pre_stop {
              exec {
                command = ["sh", "-c", "pg_ctl -D ${local.pgdata_dir} -w -t 60 -m fast stop"]
              }
            }
          }
        }
        volume {
          name = "sqldb-data-mount"
          persistent_volume_claim {
            claim_name = kubernetes_persistent_volume_claim.sqldb_data.metadata[0].name
          }
        }
        volume {
          name = "sqldb-conf-mount"
          config_map {
            name = kubernetes_config_map.sqldb_conf.metadata[0].name
          }
        }
      }
    }
  }
}

resource "kubernetes_service" "sqldb" {
  metadata {
    name      = "sqldb"
    namespace = var.k8s_namespace
  }
  spec {
    selector = {
      app = "sqldb"
    }
    port {
      port = 5432
      name = "tcp-sqldb"
    }
    cluster_ip = "None"
  }
}

resource "kubernetes_config_map" "sqldb" {
  metadata {
    name      = "sqldb-cm"
    namespace = var.k8s_namespace
  }
  data = {
    PGDATA          = local.pgdata_dir
    ACCOUNTSVC_USER = var.accountsvc_user
    APPSVC_USER     = var.appsvc_user
    AUTHSVC_USER    = var.authsvc_user
    JUKEBOXSVC_USER = var.jukeboxsvc_user
    PORTSVC_USER    = var.portsvc_user
    SESSIONSVC_USER = var.sessionsvc_user
    TZ              = var.timezone
    YAG_DB          = var.yag_db
  }
}

# Loads the initdb-generated postgresql.conf from PGDATA, then applies overrides (later settings win).
# Settings changed via ALTER SYSTEM (postgresql.auto.conf) still take precedence over these.
resource "kubernetes_config_map" "sqldb_conf" {
  metadata {
    name      = "sqldb-conf-cm"
    namespace = var.k8s_namespace
  }
  data = {
    "postgresql.conf" = <<-EOT
      include '${local.pgdata_dir}/postgresql.conf'

      work_mem = '${var.postgres_work_mem}'
      logging_collector = off
      log_destination = 'stderr'

      shared_preload_libraries = 'pg_stat_statements'
      pg_stat_statements.max = 5000
      pg_stat_statements.track = 'all'
    EOT
  }
}

resource "kubernetes_secret" "sqldb" {
  metadata {
    name      = "sqldb-secret"
    namespace = var.k8s_namespace
  }
  data = {
    ACCOUNTSVC_PASSWORD = var.accountsvc_password
    APPSVC_PASSWORD     = var.appsvc_password
    AUTHSVC_PASSWORD    = var.authsvc_password
    JUKEBOXSVC_PASSWORD = var.jukeboxsvc_password
    PORTSVC_PASSWORD    = var.portsvc_password
    POSTGRES_PASSWORD   = var.postgres_password
    SESSIONSVC_PASSWORD = var.sessionsvc_password
  }
}
