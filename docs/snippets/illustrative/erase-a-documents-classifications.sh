#!/bin/sh
# Delete every classification of one document. Needs PROJECT_ADMIN.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/document-classification-agent/api"

curl -sS -X DELETE "$BASE/documents/doc-7/classifications" \
  -H "authorization: Bearer $OPERATOR_TOKEN"
