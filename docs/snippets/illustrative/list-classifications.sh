#!/bin/sh
# List classifications. Add &cursor=<next_cursor> for the next page.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/document-classification-agent/api"

curl -sS "$BASE/documents?document_type=contract&limit=100" \
  -H "authorization: Bearer $OPERATOR_TOKEN"
