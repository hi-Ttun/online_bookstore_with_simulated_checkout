#!/usr/bin/env bash
# Diễn tập sự cố theo đề bài: "Stop the publisher after the database commit. Restart the outbox relay".
#   bash infra/scripts/drill-relay.sh off   # relay vẫn chạy (vẫn ghi outbox_stats cho cảnh báo) nhưng NGỪNG publish
#   bash infra/scripts/drill-relay.sh on    # bật publish lại -> sự kiện tồn được gửi bù
# Lưu ý: tắt bằng biến APP_RELAY_ENABLED, KHÔNG hạ relay về 0 instance, nếu không sẽ không còn log outbox_stats
# và cảnh báo "Outbox ứ đọng" không kích hoạt được.
set -euo pipefail
PROJECT="${PROJECT:-bookstore-nhom11-uth}"; REGION="${REGION:-asia-southeast1}"
case "${1:-}" in
  off) VAL=false ;;
  on)  VAL=true ;;
  *) echo "Cách dùng: bash infra/scripts/drill-relay.sh off|on"; exit 1 ;;
esac
gcloud config set project "$PROJECT" >/dev/null
gcloud run services update bookstore-relay --region "$REGION" --min-instances 1 \
  --update-env-vars "APP_RELAY_ENABLED=$VAL" --quiet
echo "$(date '+%H:%M:%S') APP_RELAY_ENABLED=$VAL (ghi lại mốc thời gian này cho báo cáo diễn tập)"
