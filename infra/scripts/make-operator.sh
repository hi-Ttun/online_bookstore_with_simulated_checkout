#!/usr/bin/env bash
# Tạo tài khoản demo Store Operator: đánh dấu email_verified = true cho tài khoản đã ĐĂNG KÝ trên web.
# Backend chỉ cấp ROLE_OPERATOR khi email thuộc APP_OPERATOR_EMAILS VÀ email_verified = true,
# còn trang đăng ký của frontend không gửi email xác thực.
#   bash infra/scripts/make-operator.sh operator@gmail.com
set -euo pipefail
PROJECT="${PROJECT:-bookstore-nhom11-uth}"
EMAIL="${1:?Cách dùng: bash infra/scripts/make-operator.sh email@gmail.com}"
TOKEN=$(gcloud auth print-access-token)
API="https://identitytoolkit.googleapis.com/v1/projects/$PROJECT"
HDR=(-H "Authorization: Bearer $TOKEN" -H "x-goog-user-project: $PROJECT" -H "Content-Type: application/json")

USER_ID=$(curl -fsS "${HDR[@]}" -X POST "$API/accounts:lookup" -d "{\"email\":[\"$EMAIL\"]}" \
  | python3 -c 'import sys,json; u=json.load(sys.stdin).get("users",[]); print(u[0]["localId"] if u else "")')
if [ -z "$USER_ID" ]; then
  echo "Chưa có tài khoản $EMAIL. Hãy ĐĂNG KÝ trên web trước rồi chạy lại."; exit 1
fi
curl -fsS "${HDR[@]}" -X POST "$API/accounts:update" -d "{\"localId\":\"$USER_ID\",\"emailVerified\":true}" >/dev/null
echo "Đã xác thực $EMAIL. Trên web: ĐĂNG XUẤT rồi ĐĂNG NHẬP lại để thấy menu Quản trị."
