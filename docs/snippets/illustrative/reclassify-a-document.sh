#!/bin/sh
# Classify a document again from new text. Replace <classification-id> with an earlier classification.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/document-classification-agent/api"

curl -sS -X POST "$BASE/documents/<classification-id>/reclassify" \
  -H "authorization: Bearer $OPERATOR_TOKEN" \
  -H "content-type: application/json" \
  -d '{
    "file_name": "msa-acme-2026.pdf",
    "mime_type": "application/pdf",
    "extracted_text": "Dear Ana, please find the agreement attached. Kind regards, Bo.",
    "byte_size": 182044
  }'
