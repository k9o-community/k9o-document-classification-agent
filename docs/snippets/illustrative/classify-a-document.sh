#!/bin/sh
# Classify one document from its extracted text. Needs PROJECT_EDITOR or higher.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/document-classification-agent/api"

curl -sS -X POST "$BASE/documents/classify" \
  -H "authorization: Bearer $OPERATOR_TOKEN" \
  -H "content-type: application/json" \
  -d '{
    "document_id": "doc-7",
    "file_name": "msa-acme-2026.pdf",
    "mime_type": "application/pdf",
    "extracted_text": "MASTER SERVICES AGREEMENT between Acme Ltd and Example Corp. This Agreement is entered into on 1 March 2026 and is signed by both parties.",
    "byte_size": 182044
  }'
