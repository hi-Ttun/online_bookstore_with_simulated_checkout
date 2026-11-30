# Giám sát theo đề bài: checkout latency, outbox age, reconciliation backlog, inventory conflicts
# + 1 cảnh báo gắn với failure drill (tắt outbox relay). Thông số theo backend/docs/HANDOVER.md mục 6.2.
# Nguồn dữ liệu: log JSON có cấu trúc do backend ghi (jsonPayload.event = ...).

locals {
  run_logs = "resource.type=\"cloud_run_revision\""
}

resource "google_logging_metric" "checkout_latency" {
  name   = "checkout_latency_ms"
  filter = "${local.run_logs} AND jsonPayload.event=\"http_request\" AND jsonPayload.path=\"/api/checkout\" AND jsonPayload.method=\"POST\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "DISTRIBUTION"
    unit        = "ms"
  }
  value_extractor = "EXTRACT(jsonPayload.durationMs)"
  bucket_options {
    exponential_buckets {
      num_finite_buckets = 32
      growth_factor      = 1.5
      scale              = 1
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_logging_metric" "outbox_age" {
  name   = "outbox_oldest_age_seconds"
  filter = "${local.run_logs} AND jsonPayload.event=\"outbox_stats\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "DISTRIBUTION"
    unit        = "s"
  }
  value_extractor = "EXTRACT(jsonPayload.oldestAgeSeconds)"
  bucket_options {
    explicit_buckets {
      bounds = [0, 5, 10, 30, 60, 120, 300, 600, 1800, 3600]
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_logging_metric" "reconcile_backlog" {
  name   = "payments_unknown_count"
  filter = "${local.run_logs} AND jsonPayload.event=\"reconcile_stats\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "DISTRIBUTION"
    unit        = "1"
  }
  value_extractor = "EXTRACT(jsonPayload.unknownCount)"
  bucket_options {
    explicit_buckets {
      bounds = [0, 1, 2, 5, 10, 20, 50, 100]
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_logging_metric" "inventory_conflicts" {
  name   = "inventory_conflicts"
  filter = "${local.run_logs} AND jsonPayload.event=\"inventory_conflict\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }

  depends_on = [google_project_service.apis]
}

# ---------- Dashboard 4 chỉ số ----------
locals {
  metric_prefix = "logging.googleapis.com/user"

  charts = [
    { title = "Checkout latency p95 (ms)", metric = google_logging_metric.checkout_latency.name, aligner = "ALIGN_PERCENTILE_95", reducer = "REDUCE_MAX" },
    { title = "Outbox age - max (s)", metric = google_logging_metric.outbox_age.name, aligner = "ALIGN_PERCENTILE_99", reducer = "REDUCE_MAX" },
    { title = "Payment reconciliation backlog (PAYMENT_UNKNOWN)", metric = google_logging_metric.reconcile_backlog.name, aligner = "ALIGN_PERCENTILE_99", reducer = "REDUCE_MAX" },
    { title = "Inventory conflicts / phút", metric = google_logging_metric.inventory_conflicts.name, aligner = "ALIGN_SUM", reducer = "REDUCE_SUM" },
  ]
}

resource "google_monitoring_dashboard" "ops" {
  dashboard_json = jsonencode({
    displayName = "Bookstore - Vận hành"
    mosaicLayout = {
      columns = 12
      tiles = [for i, c in local.charts : {
        xPos   = (i % 2) * 6
        yPos   = floor(i / 2) * 4
        width  = 6
        height = 4
        widget = {
          title = c.title
          xyChart = {
            dataSets = [{
              plotType = "LINE"
              timeSeriesQuery = {
                timeSeriesFilter = {
                  filter = "metric.type=\"${local.metric_prefix}/${c.metric}\" resource.type=\"cloud_run_revision\""
                  aggregation = {
                    alignmentPeriod    = "60s"
                    perSeriesAligner   = c.aligner
                    crossSeriesReducer = c.reducer
                  }
                }
              }
            }]
          }
        }
      }]
    }
  })

  depends_on = [google_project_service.apis]
}

# ---------- Cảnh báo gắn với failure drill ----------
resource "google_monitoring_notification_channel" "email" {
  count        = var.alert_email == "" ? 0 : 1
  display_name = "Bookstore ops email"
  type         = "email"
  labels = {
    email_address = var.alert_email
  }

  depends_on = [google_project_service.apis]
}

resource "google_monitoring_alert_policy" "outbox_stagnation" {
  display_name = "Outbox ứ đọng > 60s (relay ngừng publish)"
  combiner     = "OR"

  conditions {
    display_name = "outbox_oldest_age_seconds > 60 trong 2 phút"
    condition_threshold {
      filter          = "metric.type=\"${local.metric_prefix}/${google_logging_metric.outbox_age.name}\" AND resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = 60
      duration        = "120s"
      aggregations {
        alignment_period     = "60s"
        per_series_aligner   = "ALIGN_PERCENTILE_99"
        cross_series_reducer = "REDUCE_MAX"
      }
    }
  }

  notification_channels = google_monitoring_notification_channel.email[*].id

  documentation {
    mime_type = "text/markdown"
    content   = <<-EOT
      **Outbox relay ngừng publish.** Độ trễ phát hiện dự kiến 3-4 phút (log-based metric trễ 1-2 phút + cửa sổ 2 phút).

      Hành động đầu tiên:
      1. Kiểm tra service `bookstore-relay` (đang tắt? `APP_RELAY_ENABLED=false`? lỗi quyền Pub/Sub?).
      2. Xem cột `last_error` trong bảng `outbox_event`.
      3. Khởi động lại / deploy lại relay với `APP_RELAY_ENABLED=true`.
      4. Xác nhận `oldestAgeSeconds` về 0 trên dashboard "Bookstore - Vận hành".
    EOT
  }

  depends_on = [google_project_service.apis]
}
