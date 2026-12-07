# Document Classification Agent

Document Classification Agent takes the extracted text of one document, asks a language model for a document type, a confidence and up to 5 tags, and stores that result as a classification record in the project's `document_classifications` collection. It connects to no file store and no outside system: you send the text in the request body.

For evaluators and integrators. Operators also need the [API reference](api-reference.md).

## Contents

1. [Quick start](#1-quick-start)
2. [What it does and does not do](#2-what-it-does-and-does-not-do)
3. [Requirements](#3-requirements)
4. [Install and configure](#4-install-and-configure)
5. [Troubleshooting](#5-troubleshooting)
6. [What it stores and where it sends data](#6-what-it-stores-and-where-it-sends-data)
7. [Limits](#7-limits)
8. [Placeholders](#8-placeholders)
9. [Where to go next](#9-where-to-go-next)

## 1. Quick start

You need these in place before the first request:

- The extension is installed and enabled in the project.
- An operator token with `PROJECT_EDITOR` to classify, kept in the `K9O_OPERATOR_TOKEN` environment variable.
- The `document_classifications` collection in the project, which the agent writes into.
- The environment variables `K9O_GATEWAY_URL`, `K9O_PROJECT_SLUG` and `K9O_OPERATOR_TOKEN` ([section 8](#8-placeholders)) set.
- The document's text from your own extraction step, its id in your system, its file name, its MIME type and its size in bytes.

The first route you call is `POST /documents/classify`. It requires `document_id`, `file_name`, `mime_type`, `extracted_text` and `byte_size`; see [`POST /documents/classify`](api-reference.md#post-documentsclassify) in the API reference for their bounds. The answer is `stored` with a `classification_id` (or `queued` with a `pending_change_id`, if the project reviews writes to the collection). Read the stored record with [`GET /classifications/:classification_id`](api-reference.md#get-classificationsclassification_id). The [usage guide](usage-guide.md#1-classify-the-first-document-and-read-the-result) walks through both calls.

Make the first call:

Illustrative: shows the shape of the call. Replace the placeholders for your project.

```sh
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
```

The [usage guide](usage-guide.md) walks through each task, and [snippets/illustrative/classify-a-document.sh](snippets/illustrative/classify-a-document.sh) is the complete script for this call.

## 2. What it does and does not do

**It does**

- Classifies one document per call (`POST /documents/classify`) into `contract`, `invoice`, `receipt`, `id_document`, `policy`, `spec`, `marketing`, `correspondence` or `other`, with a `confidence` from 0 to 1, up to 5 `tags` and a `reasoning` of up to 280 characters.
- Reports an `outcome` with each result: `low-confidence` when `confidence` is below the install's confidence threshold (60 percent when not set), otherwise `classified`.
- Writes the result directly to its own `document_classifications` collection, as its own label. The answer reports `status` `stored`. The agent asks for no approval, and you can read the record back as soon as the call answers. If the project reviews writes to the collection, the write is held instead: the answer is HTTP 202 with `status` `queued` and a `pending_change_id`, and the record is stored when that change is applied.
- Reads classifications back, one by id or as a list filtered by document type or document id.
- Classifies a document again (`reclassify`) from text you send again, and stores the new result as a record that carries `supersedes`, the id of the earlier classification.
- Deletes every classification it holds for one document (`erase`), directly, with role `PROJECT_ADMIN`.
- Answers the platform when a subject is erased (`POST /erasure`, called by the platform, no operator role). `document_classifications` is keyed by `document_id`, the id your system gives a document, which is neither an email address nor a platform user id, so the agent matches nothing to the subject, deletes nothing, and reports that it could not match the collection. A document's records are erased with `DELETE /documents/:document_id/classifications`.

**It does not**

- Read files. It holds no files permission and does not fetch, open or OCR a document. You send the text you extracted; image and PDF types are accepted as the source format when the install allows them, and the text must already be extracted.
- Receive upload events or webhooks. A call classifies; nothing triggers it.
- Move, tag, rename or change a file or any other record in your project or in another system. A tag is text in a classification.
- Assign more than one type to a document unless the install turns on `multi_label_classification_enabled`, which adds up to 2 `secondary_types`. It takes no taxonomy of your own: the nine types are fixed.
- Hide or remove an earlier classification when a newer one supersedes it. `list` returns both; the earlier record is not changed.
- Change any record outside its own `document_classifications` collection. It holds a write grant on that one collection only.
- Take the model from the request. It asks for `phi-3-mini` on every call.
- Provide a Console page. Its only surface is the routes in the [API reference](api-reference.md).

## 3. Requirements

| Need | Detail |
|---|---|
| Project | A project with the extension installed. |
| Roles | An operator token with `PROJECT_EDITOR` to classify and reclassify, `PROJECT_VIEWER` to read, `PROJECT_ADMIN` to erase. |
| Text | The document's extracted text, from your own extraction step. |
| Model | `phi-3-mini` from the curated model library. `mistral-7b` is selected only by the install settings `default_inference_model` and `inference_models_allowlist`; no route or request field selects it. |
| Credentials | None in the Vault. The extension calls no external service. |
| To run the snippets | `curl`. |

## 4. Install and configure

Install the extension from the catalogue into the project. It has install settings, set by a project admin in the Console (see the table below). Every one has a default, so nothing is required at install.

| Setting | Type and bounds | Default | What it does |
|---|---|---|---|
| `enabled_formats` | list of `pdf`, `doc`, `docx`, `odt`, `rtf`, `txt`, `md`, `html`, `csv`, `eml`, `png`, `jpeg`, `tiff` | `pdf`, `docx`, `txt` | Source formats accepted; any other is refused with 415. |
| `max_document_size_mb` | whole number, 1 to 25 | 25 | `byte_size` over this is refused with 413. |
| `confidence_threshold_percent` | whole number, 0 to 100 | 60 | A confidence below this percent is reported `low-confidence`. |
| `inference_models_allowlist` | list of `phi-3-mini`, `mistral-7b`; at least one | `phi-3-mini` | Models the install allows. |
| `default_inference_model` | `phi-3-mini` or `mistral-7b`; must be on the list above | `phi-3-mini` | The model every classification calls. |
| `ocr_enabled` | on or off | off | Accept `png`, `jpeg` and `tiff` documents (also needs the format on the list); the agent does not read the image, you send the text. |
| `multi_label_classification_enabled` | on or off | off | Add up to 2 `secondary_types` to a classification. |
| `audit_inference_execution_enabled` | on or off | off | Try to emit one audit event per model call, without document content; no event is written until the platform accepts extension audit events. |

The settings are read on every call. A setting that cannot be read, or holds a value outside its bounds, makes classify and reclassify answer 503 and classify nothing.

What the model is told is fixed in the code: the system prompt names the nine types, the answer is a JSON object, the temperature is 0.1 and the answer is capped at 256 tokens. What you control is the file name, the MIME type, the size and the text you send.

## 5. Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| 400 `K9O_VALIDATION_ERROR` | A field is missing or outside its bounds. `error` names it. | Correct the field named; see section 7. |
| 413 `DOCUMENT_CLASSIFICATION_AGENT_DOCUMENT_TOO_LARGE` | `extracted_text` is over 200,000 characters, or `byte_size` is over `max_document_size_mb`. | Send the first part of the text; the model reads 4,000 characters. |
| 415 `DOCUMENT_CLASSIFICATION_AGENT_FORMAT_UNSUPPORTED` | `mime_type` is not on the supported list, or the install's `enabled_formats` (or `ocr_enabled`, for an image) leaves it out. | Send a listed type, or ask a project admin to enable the format. |
| 503 `DOCUMENT_CLASSIFICATION_AGENT_SETTINGS_UNAVAILABLE` | The install settings could not be read, or one holds a value outside its bounds. | Correct the setting and call again; nothing was classified. |
| `GET` or `reclassify` answers 404 | No classification has this id, or it was erased. | Use the `classification_id` a classify response returned. |
| 422 `..._MODEL_OUTPUT_INVALID` | The model's answer was not JSON, held a type outside the nine, a confidence outside 0 to 1, no tags array or an empty reasoning. | Call again; nothing was stored. |
| 502 `..._INFERENCE_FAILED`, `..._WRITE_FAILED` or `..._READ_FAILED` | The model call, the write or a read failed. After a failed write nothing was stored. | Call again. |
| 202 with `status` `queued` | A project that reviews writes to the collection holds the record. The response carries the `pending_change_id`; the record is stored when the change is applied. | Do not call again; apply the change, then read the record with its `classification_id`. |
| 409 `..._ERASE_QUEUED` | A project approval policy queued the delete. Nothing was deleted by that call. | Approve the queued deletion or lift the policy, then call again. |
| `outcome` is `low-confidence` | `confidence` is below the install's confidence threshold (60 percent when not set). | The record is stored; read it closely, send more text or reclassify. |

## 6. What it stores and where it sends data

**Stored.** One collection in the project's documents, `document_classifications`, holds one record per classification:

| Field | Holds |
|---|---|
| `classification_id` | The id the classify response returned as `classification_id`. |
| `document_id` | The `document_id` you sent. |
| `document_type` | One of the nine types. |
| `classification_confidence` | The confidence, 0 to 1. |
| `classification_tags` | Up to 5 tags. |
| `classification_reasoning` | The model's reasoning, up to 280 characters. |
| `classification_model` | The model asked for, `phi-3-mini`. |
| `classification_at` | The time the record was written, ISO 8601. |
| `supersedes_classification_id` | Present on a record made by `reclassify`: the earlier classification id. |

The document's text, file name, MIME type and size are not stored; they are used for the one model call. Tags and reasoning are model text and can repeat words from the document. The agent sets no retention period: a record stays until `erase` deletes it. **Subject erasure.** The platform's erasure of a subject does not reach `document_classifications`: the agent answers its erasure call with `deleted: 0` and `not_found: 1`, and the receipt shows it. Erase the records with `DELETE /documents/:document_id/classifications`.

**Sent.** The file name, the MIME type, the byte size and the first 4,000 characters of the text go to the model through the platform's model call (`k9o.ai.generate`). The extension calls no other host.

**Permissions held.** `documents` write, read and delete on `document_classifications` only, and `ai` generate. The write grant covers that one collection, which holds only the agent's own label (type, confidence, tags and reasoning). The agent changes no record outside it.

## 7. Limits

| Limit | Value |
|---|---|
| `document_id` | 1 to 128 characters |
| `file_name` | 1 to 255 characters |
| `mime_type` | 1 to 127 characters; must be a supported type (the classify route in the [API reference](api-reference.md) lists them) |
| `extracted_text` | up to 200,000 characters, over that is 413; the first 4,000 reach the model |
| `byte_size` | over `max_document_size_mb` megabytes (25 when not set) is 413 |
| `byte_size` | integer, 0 or more |
| `uploaded_at` | up to 64 characters; accepted and not used |
| `uploaded_by` | up to 128 characters or null; accepted and not used |
| Model answer | up to 256 tokens; up to 5 tags (more are cut); `reasoning` up to 280 characters (longer is cut) |
| List page | default 50, maximum 500 records; `cursor` 1 to 1,024 characters |
| One erase call | up to 5,000 records (50 rounds of 100) |
| Rate limit | none set by the extension |

## 8. Placeholders

| Placeholder | Meaning |
|---|---|
| `<gateway-url>` | The base address of your gateway. |
| `<project-slug>` | The slug of the project the extension is installed in. |
| `<operator-token>` | An operator token. The snippets read it from `K9O_OPERATOR_TOKEN`. It is the access token from a Console sign-in or from CLI device login. A personal access token is refused. |
| `<classification-id>` | The `classification_id` a classify response returned. |

The snippets read these environment variables:

| Variable | Value |
|---|---|
| `K9O_GATEWAY_URL` | `<gateway-url>` |
| `K9O_PROJECT_SLUG` | `<project-slug>` |
| `K9O_OPERATOR_TOKEN` | The operator token. |

Every route is under `<gateway-url>/@<project-slug>/extensions/document-classification-agent/api`.

## 9. Where to go next

- [Usage guide](usage-guide.md): classify a first document, read results, reclassify, erase a document's classifications, and what the agent is told.
- [API reference](api-reference.md): every route, the collection, the settings and the errors.
