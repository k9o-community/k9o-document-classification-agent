# Document Classification Agent: API reference

For operators and integrators. Every route is under `<gateway-url>/@<project-slug>/extensions/document-classification-agent/api`. Every route except `POST /erasure` takes an operator token in the `authorization: Bearer` header. Placeholders: `<gateway-url>`, `<project-slug>`, and `K9O_OPERATOR_TOKEN` (an operator token).

Every failure body has the shape `{ "ok": false, "error": string, "code": string }`. The `error` text names a field and never repeats a value you sent.

A failure also carries `message` (the same text as `error`) and `context` (the other fields of the failure).

## Contents

1. [Functions](#1-functions)
2. [Routes](#2-routes)
3. [Tables](#3-tables)
4. [Settings](#4-settings)
5. [Events the extension writes](#5-events-the-extension-writes)
6. [Errors](#6-errors)

## 1. Functions

### `bff`

The one sandbox function the extension packages. It hosts the six routes in section 2: an operator reaches it through the five operator routes, and the platform's erasure process through `POST /erasure`.

| | |
|---|---|
| Called by | operator, through a route; the platform's erasure process, through `POST /erasure` |
| Needs | the role of the route called |
| Idempotent | per route, see section 2 |
| Limits | none set by the extension |

## 2. Routes

### `POST /documents/classify`

Classifies one document from its extracted text and stores the result as a record in `document_classifications`.

| | |
|---|---|
| Called by | operator |
| Needs | `PROJECT_EDITOR`, in the project of the path |
| Idempotent | no; each call asks the model again and stores a new record with a new `classification_id` |
| Limits | `extracted_text` up to 200,000 characters; the first 4,000 reach the model |

**Input** (JSON body)

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `document_id` | string | yes | | 1 to 128 characters. Stored as `document_id`. |
| `file_name` | string | yes | | 1 to 255 characters. Sent to the model, not stored. |
| `mime_type` | string | yes | | 1 to 127 characters. A parameter after `;` is ignored and case is ignored. Must be one of the supported types below. Sent to the model, not stored. |
| `extracted_text` | string | yes | | Up to 200,000 characters; may be empty. |
| `byte_size` | integer | yes | | 0 or more. Sent to the model, not stored. |
| `uploaded_at` | string | no | | Up to 64 characters. Accepted and not used. |
| `uploaded_by` | string or null | no | `null` | Up to 128 characters. Accepted and not used. |

Supported `mime_type` values: `application/pdf`, `application/msword`, `application/vnd.openxmlformats-officedocument.wordprocessingml.document`, `application/vnd.oasis.opendocument.text`, `application/rtf`, `text/plain`, `text/markdown`, `text/html`, `text/csv`, `message/rfc822`, `image/png`, `image/jpeg`, `image/tiff`. The agent reads only the text you send, whatever the type. The install's `enabled_formats` setting narrows this list (`pdf`, `docx` and `txt` when not set), and an image type also needs `ocr_enabled`.

**Output** (HTTP 200 when stored, HTTP 202 when queued)

| Field | Type | Notes |
|---|---|---|
| `classification_id` | string | The id of the classification, assigned by the agent. |
| `document_id` | string | The value sent. |
| `status` | string | `stored` (HTTP 200): the record is written to the agent's own collection and can be read back. `queued` (HTTP 202): a project approval policy holds the write; the record is not stored and cannot be read back until the change is applied. The call is not retried and makes no second write. |
| `pending_change_id` | string or null | Only when `status` is `queued`: the id of the pending change the gateway returned for the held write. |
| `outcome` | string | `low-confidence` when `confidence` is below the `confidence_threshold_percent` setting (60 percent when not set; the record is stored, or queued, either way), otherwise `classified`. |
| `document_type` | string | `contract`, `invoice`, `receipt`, `id_document`, `policy`, `spec`, `marketing`, `correspondence` or `other`. |
| `confidence` | number | 0 to 1. |
| `tags` | array of string | 0 to 5 entries; blank entries are dropped. |
| `reasoning` | string | Up to 280 characters. |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | A field is missing or out of bounds, or the body is not an object. | Fix the field `error` names. |
| `DOCUMENT_CLASSIFICATION_AGENT_DOCUMENT_TOO_LARGE` | 413 | `extracted_text` is over 200,000 characters, or `byte_size` is over `max_document_size_mb`. | Send less text. |
| `DOCUMENT_CLASSIFICATION_AGENT_FORMAT_UNSUPPORTED` | 415 | `mime_type` is not a supported type, or the install's `enabled_formats` or `ocr_enabled` setting leaves it out. | Send a supported type, or ask a project admin to enable it. |
| `DOCUMENT_CLASSIFICATION_AGENT_SETTINGS_UNAVAILABLE` | 503 | The install settings could not be read or hold a value outside their bounds. | Correct the setting and call again. |
| `DOCUMENT_CLASSIFICATION_AGENT_INFERENCE_FAILED` | 502 | The model call failed. | Call again. |
| `DOCUMENT_CLASSIFICATION_AGENT_MODEL_OUTPUT_INVALID` | 422 | The model's answer was not a JSON object with a valid `document_type`, a `confidence` from 0 to 1, a `tags` array and a non-empty `reasoning`. | Call again. |
| `DOCUMENT_CLASSIFICATION_AGENT_WRITE_FAILED` | 502 | The write failed. Nothing was written. A write held by a project approval policy is not this error; it answers 202 `queued`. | Call again. |

Validation runs before the size and format checks, so a request with both a bad field and a large text answers 400.

**Example**: `snippets/illustrative/classify-a-document.sh`, `snippets/illustrative/classify-a-document.sh`

### `POST /documents/:classification_id/reclassify`

Classifies a document again from text you send, and stores the result as a new record that supersedes an earlier one.

| | |
|---|---|
| Called by | operator |
| Needs | `PROJECT_EDITOR` |
| Idempotent | no; each call stores a new record |
| Limits | as `classify` |

**Input**

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `classification_id` (path) | string | yes | | 1 to 128 characters. An earlier classification of the document. |
| `document_id` | string | no | the earlier record's | Must equal the earlier record's `document_id` if sent. |
| `file_name`, `mime_type`, `extracted_text`, `byte_size`, `uploaded_at`, `uploaded_by` | | | | As in `classify`. `file_name`, `mime_type`, `extracted_text` and `byte_size` are required. |

**Output** (HTTP 200 when stored, HTTP 202 when queued): the fields of `classify` (including `pending_change_id` when `status` is `queued`), plus

| Field | Type | Notes |
|---|---|---|
| `supersedes` | string | The `classification_id` of the earlier record. The earlier record is not changed or removed. |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | The path id or a body field is invalid, or `document_id` differs from the earlier record's. | Fix the field `error` names. |
| `DOCUMENT_CLASSIFICATION_AGENT_READ_FAILED` | 502 | The earlier record could not be read. | Call again. |
| `DOCUMENT_CLASSIFICATION_AGENT_CLASSIFICATION_NOT_FOUND` | 404 | No classification has this id. Checked before the body. | Use the id of a stored classification. |
| `DOCUMENT_CLASSIFICATION_AGENT_DOCUMENT_TOO_LARGE` | 413 | `extracted_text` is over 200,000 characters, or `byte_size` is over `max_document_size_mb`. | Send less text. |
| `DOCUMENT_CLASSIFICATION_AGENT_FORMAT_UNSUPPORTED` | 415 | `mime_type` is not a supported type, or the install's `enabled_formats` or `ocr_enabled` setting leaves it out. | Send a supported type, or ask a project admin to enable it. |
| `DOCUMENT_CLASSIFICATION_AGENT_SETTINGS_UNAVAILABLE` | 503 | The install settings could not be read or hold a value outside their bounds. | Correct the setting and call again. |
| `DOCUMENT_CLASSIFICATION_AGENT_INFERENCE_FAILED` | 502 | The model call failed. | Call again. |
| `DOCUMENT_CLASSIFICATION_AGENT_MODEL_OUTPUT_INVALID` | 422 | The model's answer failed validation. | Call again. |
| `DOCUMENT_CLASSIFICATION_AGENT_WRITE_FAILED` | 502 | The write failed. Nothing was written. A write held by a project approval policy is not this error; it answers 202 `queued`. | Call again. |

**Example**: `snippets/illustrative/reclassify-a-document.sh`, `snippets/illustrative/reclassify-a-document.sh`

### `GET /classifications/:classification_id`

Reads one classification.

| | |
|---|---|
| Called by | operator |
| Needs | `PROJECT_VIEWER` |
| Idempotent | yes; a read |
| Limits | none set by the extension |

**Input**

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `classification_id` (path) | string | yes | | 1 to 128 characters. |

**Output** (HTTP 200)

| Field | Type | Notes |
|---|---|---|
| `classification_id` | string | |
| `document_id` | string | |
| `document_type` | string | One of the nine types. |
| `confidence` | number | 0 to 1. |
| `tags` | array of string | |
| `reasoning` | string | |
| `model` | string | `phi-3-mini`. |
| `classified_at` | ISO 8601 timestamp | When the record was written. |
| `supersedes` | string | Present on a record made by `reclassify`. |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | The path id is empty or longer than 128 characters. | Send a valid id. |
| `DOCUMENT_CLASSIFICATION_AGENT_CLASSIFICATION_NOT_FOUND` | 404 | No classification has this id. | Use the `classification_id` a classify response returned. |
| `DOCUMENT_CLASSIFICATION_AGENT_READ_FAILED` | 502 | The read failed. | Call again. |

**Example**: `snippets/illustrative/read-a-classification.sh`, `snippets/illustrative/read-a-classification.sh`

### `GET /documents`

Lists classifications, with an optional filter. Every record is listed, superseded ones included. The order is the one the platform returns; no order is promised.

| | |
|---|---|
| Called by | operator |
| Needs | `PROJECT_VIEWER` |
| Idempotent | yes; a read |
| Limits | `limit` 1 to 500, default 50 |

**Input** (query string)

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `document_type` | string | no | | One of the nine types. Case-sensitive. |
| `document_id` | string | no | | 1 to 128 characters. |
| `limit` | integer | no | 50 | 1 to 500. |
| `cursor` | string | no | | 1 to 1,024 characters; the `next_cursor` of the previous page. |

**Output** (HTTP 200)

| Field | Type | Notes |
|---|---|---|
| `items` | array of classification | Each item has the fields of `GET /classifications/:classification_id`. |
| `next_cursor` | string | Present when more records follow; absent on the last page. |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | `document_type` is outside the nine, `document_id` or `cursor` is out of bounds, or `limit` is not an integer from 1 to 500. | Fix the parameter `error` names. |
| `DOCUMENT_CLASSIFICATION_AGENT_READ_FAILED` | 502 | The read failed. | Call again. |

**Example**: `snippets/illustrative/list-classifications.sh`, `snippets/illustrative/list-classifications.sh`

### `DELETE /documents/:document_id/classifications`

Deletes every classification whose `document_id` is the given id.

| | |
|---|---|
| Called by | operator |
| Needs | `PROJECT_ADMIN` |
| Idempotent | yes; a second call deletes 0 |
| Limits | up to 5,000 records a call (50 rounds of 100) |

**Input**

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `document_id` (path) | string | yes | | 1 to 128 characters. |

**Output** (HTTP 200)

| Field | Type | Notes |
|---|---|---|
| `document_id` | string | The id sent. |
| `deleted` | integer | Records deleted by this call. |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | The path id is empty or longer than 128 characters. | Send a valid id. |
| `DOCUMENT_CLASSIFICATION_AGENT_ERASE_QUEUED` | 409 | A project approval policy queued a delete; it was not applied. | Approve the queued deletion or lift the policy, then call again. |
| `DOCUMENT_CLASSIFICATION_AGENT_ERASE_FAILED` | 502 | A delete failed, or the document has more than 5,000 records. | Call again. |

**Example**: `snippets/illustrative/erase-a-documents-classifications.sh`, `snippets/illustrative/erase-a-documents-classifications.sh`

### `POST /erasure`

The platform's subject-erasure call. The manifest declares it as the extension's `erasure_hook` with `auth: "erasure"` and no role: an operator token cannot reach it, and only the platform's erasure process calls it.

| | |
|---|---|
| Called by | the platform, when a subject is erased |
| Needs | nothing from you; it takes no operator role |
| Idempotent | yes; the answer does not depend on the delivery |
| Limits | `deliveryId`, `erasureId` and `subjectId` 1 to 128 characters |

**Input**: a JSON body. The platform sends its opaque ids and a count per collection it matched itself, never an email address.

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `deliveryId` | string | yes | | Stable across the platform's retries. |
| `erasureId` | string | yes | | The erasure request. |
| `subjectId` | string | yes | | The platform's opaque subject id. |
| `matches` | array of object | no | | `kind`, `name` and `count` per collection the platform matches itself. The agent does not read it. |

**What it does.** `document_classifications` is keyed by `document_id`, the id your system gives a document, which is neither an email address nor a platform user id. The platform cannot match that value to a subject, so the agent can match nothing in `document_classifications`. The call deletes nothing and says so.

**Output** (HTTP 200)

| Field | Type | Notes |
|---|---|---|
| `status` | string | `done`. |
| `outcome.deleted` | integer | Records erased for the subject: `0`. |
| `outcome.not_found` | integer | Collections the agent could not match to the subject: `1`. |
| `outcome.document_classifications` | integer | Records deleted from `document_classifications`: `0`. |

The erasure receipt carries these counts, so a zero reads as "could not be matched", not as "covered". To erase a document's records, call [`DELETE /documents/:document_id/classifications`](#delete-documentsdocument_idclassifications).

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | The body is not an object, or `deliveryId`, `erasureId` or `subjectId` is missing or longer than 128 characters. | Nothing: the platform counts it as a failed attempt and retries. |

## 3. Tables

### `document_classifications`

A documents collection in the project. The extension holds `write`, `read` and `delete` on it, and on no other collection. It holds only the agent's own label, so the agent writes it directly.

| Column | Type | Nullable | Default | Meaning |
|---|---|---|---|---|
| `id` | string | no | assigned by the platform | Record id. |
| `classification_id` | string | no | | The id the classify response returned as `classification_id`. |
| `document_id` | string | no | | The `document_id` sent. |
| `document_type` | string | no | | One of the nine types. |
| `classification_confidence` | number | no | | 0 to 1. |
| `classification_tags` | array of string | no | | 0 to 5 entries. |
| `classification_reasoning` | string | no | | Up to 280 characters. |
| `classification_model` | string | no | | `phi-3-mini`. |
| `classification_at` | ISO 8601 timestamp | no | | When the record was written. |
| `supersedes_classification_id` | string | yes | absent | The earlier classification id, on a `reclassify` record. |

| | |
|---|---|
| Indexes | none declared by the extension |
| Written by | the `classify` and `reclassify` routes, directly; no approval step |
| Read by | the routes `get`, `list` and `reclassify`, and the erase route |
| Retention | none set; a record stays until the erase route deletes it |
| Largest read page | 500 records (`GET /documents` `limit`) |

## 4. Settings

The extension declares eight install settings, all protected (a change needs a fresh step-up). They are read from the install on every call, never from a request body. A setting that cannot be read or is outside its bounds answers 503 `DOCUMENT_CLASSIFICATION_AGENT_SETTINGS_UNAVAILABLE` on classify and reclassify.

| Key | Type | Default | Bounds |
|---|---|---|---|
| `enabled_formats` | list | `pdf`, `docx`, `txt` | any of `pdf`, `doc`, `docx`, `odt`, `rtf`, `txt`, `md`, `html`, `csv`, `eml`, `png`, `jpeg`, `tiff`; at least one |
| `max_document_size_mb` | whole number | 25 | 1 to 25 |
| `confidence_threshold_percent` | whole number | 60 | 0 to 100 |
| `inference_models_allowlist` | list | `phi-3-mini` | `phi-3-mini`, `mistral-7b`; at least one |
| `default_inference_model` | one of two | `phi-3-mini` | `phi-3-mini`, `mistral-7b`; must be on the allowlist |
| `ocr_enabled` | on or off | off | |
| `multi_label_classification_enabled` | on or off | off | |
| `audit_inference_execution_enabled` | on or off | off | |

Model: `llm.default` is `phi-3-mini`; `llm.compatibility` is `phi-3-mini` and `mistral-7b`. Every call uses the `default_inference_model` setting, and the request cannot change it.

## 5. Events the extension writes

None. The extension writes no events.

## 6. Errors

Retry column: whether a second identical call can succeed. The agent returns no `reason` field; the `error` text is a constant sentence, except for validation, where it names the field.

| Code | Status | Meaning | Retry |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | A path, query or body value is missing or out of bounds. | no, fix the input |
| `DOCUMENT_CLASSIFICATION_AGENT_CLASSIFICATION_NOT_FOUND` | 404 | No classification with this id. | no, use a stored id |
| `DOCUMENT_CLASSIFICATION_AGENT_DOCUMENT_TOO_LARGE` | 413 | `extracted_text` is over 200,000 characters. | no, send less text |
| `DOCUMENT_CLASSIFICATION_AGENT_FORMAT_UNSUPPORTED` | 415 | `mime_type` is not a supported type. | no, send a supported type |
| `DOCUMENT_CLASSIFICATION_AGENT_MODEL_OUTPUT_INVALID` | 422 | The model's answer failed validation. | yes |
| `DOCUMENT_CLASSIFICATION_AGENT_INFERENCE_FAILED` | 502 | The model call failed. | yes |
| `DOCUMENT_CLASSIFICATION_AGENT_WRITE_FAILED` | 502 | The write failed (a held write is 202 `queued`, not this error). | yes |
| `DOCUMENT_CLASSIFICATION_AGENT_READ_FAILED` | 502 | The collection could not be read. | yes |
| `DOCUMENT_CLASSIFICATION_AGENT_ERASE_FAILED` | 502 | The delete failed, or more than 5,000 records matched. | yes |
| `DOCUMENT_CLASSIFICATION_AGENT_ERASE_QUEUED` | 409 | A project approval policy queued the delete; nothing was applied. | yes, after approval or lifting the policy |
| `COLLECTION_MISSING` | 409 | The `document_classifications` collection does not exist in the project. The body adds a `collection` field naming it. Any route can answer this. | yes, after an operator creates the collection (Data > Collections in the Console) |
