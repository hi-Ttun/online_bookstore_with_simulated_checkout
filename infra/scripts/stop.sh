#!/usr/bin/env bash
# Tắt các thành phần tính tiền theo giờ. Dữ liệu và cấu hình giữ nguyên.
set -euo pipefail
PROJECT="${PROJECT:-bookstore-nhom11-uth}"; REGION="${REGION:-asia-southeast1}"
gcloud config set project "$PROJECT"
gcloud run services update bookstore-relay --region "$REGION" --min-instances 0 --quiet
gcloud sql instances patch bookstore-pg --activation-policy=NEVER --quiet
gcloud sql instances describe bookstore-pg --format='value(settings.activationPolicy,state)'
echo "ĐÃ TẮT (mong đợi: NEVER  STOPPED). Còn tính tiền: ổ đĩa + backup Cloud SQL, image trong Artifact Registry."
