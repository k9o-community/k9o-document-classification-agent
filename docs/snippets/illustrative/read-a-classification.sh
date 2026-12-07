#!/bin/sh
# Read one classification. Replace <classification-id> with the classification_id the classify response returned.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/document-classification-agent/api"

curl -sS "$BASE/classifications/<classification-id>" \
  -H "authorization: Bearer $OPERATOR_TOKEN"
