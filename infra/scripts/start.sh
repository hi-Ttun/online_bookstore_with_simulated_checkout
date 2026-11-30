#!/usr/bin/env bash
# Bật lại trước buổi demo khoảng 15 phút (Cloud SQL mất vài phút để khởi động).
set -euo pipefail
PROJECT="${PROJECT:-bookstore-nhom11-uth}"; REGION="${REGION:-asia-southeast1}"
gcloud config set project "$PROJECT"
gcloud sql instances patch bookstore-pg --activation-policy=ALWAYS --quiet
gcloud run services update bookstore-relay --region "$REGION" --min-instances 1 --quiet
API=$(gcloud run services describe bookstore-api --region "$REGION" --format='value(status.url)')
WEB=$(gcloud run services describe bookstore-web --region "$REGION" --format='value(status.url)')
curl -s -o /dev/null "$API/api/products"; curl -s -o /dev/null "$WEB/"   # đánh thức trước (tránh cold start khi demo)
echo "ĐÃ BẬT. Link demo: $WEB"
echo "Demo xong nhớ chạy: bash infra/scripts/stop.sh"
