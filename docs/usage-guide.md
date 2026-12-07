# Document Classification Agent: usage guide

For integrators and operators. Each task starts from a project with the extension installed and ends in a result. Term: a **classification** is a record the agent writes to the `document_classifications` collection; no approval step sits between the call and the record unless the project's own approval policy holds the write. Reference for every field and error: [API reference](api-reference.md).

Placeholders in the snippets: `<gateway-url>` (your gateway, read from `K9O_GATEWAY_URL`), `<project-slug>` (the project, read from `K9O_PROJECT_SLUG`), `<classification-id>` (an id a response returned), and the `K9O_OPERATOR_TOKEN` environment variable (an operator token with the role each task names).

Operators reach this extension only through the extension forwarder, signed in with a Console or CLI session. A personal access token is refused.

## Create the collections

The agent does not create collections; an operator does. Before the first call, an operator creates this collection in the Console (Data > Collections) in the project:

| Collection | Used for |
|---|---|
| `document_classifications` | Every classification the agent writes, reads back and erases (the manifest grants documents write, read and delete on this collection only). |

Until it exists, every route answers 409 `COLLECTION_MISSING` with the collection's name in `collection`. Create the collection and call again.

## Tasks

1. [Classify the first document and read the result](#1-classify-the-first-document-and-read-the-result)
2. [Read the stored classification](#2-read-the-stored-classification)
3. [List classifications](#3-list-classifications)
4. [Classify a document again](#4-classify-a-document-again)
5. [Erase a document's classifications](#5-erase-a-documents-classifications)
6. [Change what the agent is told](#6-change-what-the-agent-is-told)

## 1. Classify the first document and read the result

**Goal.** Send one document's text and see the type, confidence and tags the agent stores.

**Before you start.** The extension is installed. You hold an operator token with `PROJECT_EDITOR` or higher in `K9O_OPERATOR_TOKEN`. You have the document's text from your own extraction step, its id in your system, its file name, its MIME type and its size in bytes.

**Steps.**

1. Call [`POST /documents/classify`](api-reference.md#post-documentsclassify) with the operator token in the `authorization: Bearer` header. Send `document_id`, `file_name`, `mime_type`, `extracted_text` and `byte_size`.
2. Read the answer. It is HTTP 200 (or 202, see Check) and carries `classification_id`, `document_id`, `status`, `outcome`, `document_type`, `confidence`, `tags` and `reasoning`; the fields are listed under the route's Output in the reference.

**Check.** `status` is `stored`, `document_type` is one of the nine types, and the record is in the `document_classifications` collection. `outcome` is `classified` here and `low-confidence` when `confidence` is below the install's confidence threshold (60 percent when not set); the record is stored (or queued) either way. If the project reviews writes to the collection, the answer is HTTP 202 with `status` `queued` and a `pending_change_id`: the record is stored when that change is applied, and until then it cannot be read back. Do not call again; a second call queues a second change.

**When it goes wrong.**

- 400 `K9O_VALIDATION_ERROR`: `error` names the field, for example `byte_size must be a non-negative integer`. Fix it and send again.
- 413 `DOCUMENT_CLASSIFICATION_AGENT_DOCUMENT_TOO_LARGE`: `extracted_text` is over 200,000 characters, or `byte_size` is over the `max_document_size_mb` setting. Send less text.
- 415 `DOCUMENT_CLASSIFICATION_AGENT_FORMAT_UNSUPPORTED`: `mime_type` is not on the supported list, or the install's `enabled_formats` setting leaves it out. Send the source file's type, or ask a project admin to enable it.
- 503 `DOCUMENT_CLASSIFICATION_AGENT_SETTINGS_UNAVAILABLE`: an install setting could not be read or is outside its bounds. Nothing was classified; correct the setting and call again.
- 422 `DOCUMENT_CLASSIFICATION_AGENT_MODEL_OUTPUT_INVALID`, or 502 `..._INFERENCE_FAILED` or `..._WRITE_FAILED`: send again; nothing was stored. A 502 `..._WRITE_FAILED` is a failed write only; a write the project holds for review is a 202 `queued`, not an error.

**Next.** Read the stored classification.

## 2. Read the stored classification

**Goal.** Read back the classification that task 1 stored.

**Before you start.** Task 1 is done. Role `PROJECT_VIEWER` or higher.

**Steps.**

1. Read the classification with `snippets/illustrative/read-a-classification.sh` (curl: `snippets/illustrative/read-a-classification.sh`), with `<classification-id>` replaced by the `classification_id` from task 1:

Illustrative: shows the shape of the call. Replace the placeholders for your project.
```sh
#!/bin/sh
# Read one classification. Replace <classification-id> with the classification_id the classify response returned.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/document-classification-agent/api"

curl -sS "$BASE/classifications/<classification-id>" \
  -H "authorization: Bearer $OPERATOR_TOKEN"
```

The answer is HTTP 200 with the stored record; its fields are listed under the route's Output in the reference.

**Check.** The 200 response carries `model` `phi-3-mini` and a `classified_at` timestamp.

**When it goes wrong.**

- 404 `DOCUMENT_CLASSIFICATION_AGENT_CLASSIFICATION_NOT_FOUND`: the id is not the `classification_id` task 1 returned, or the record was erased. Check the id.
- 502 `DOCUMENT_CLASSIFICATION_AGENT_READ_FAILED`: the collection could not be read. Read again.

**Next.** List classifications.

## 3. List classifications

**Goal.** Page through classifications, filtered by document type or document id.

**Before you start.** Role `PROJECT_VIEWER` or higher. At least one classification is stored.

**Steps.**

1. Run `snippets/illustrative/list-classifications.sh` (curl: `snippets/illustrative/list-classifications.sh`). It asks for type `contract`, 100 records a page, and follows `next_cursor` until it is absent. Filters: `document_type` and `document_id`.

Illustrative: shows the shape of the call. Replace the placeholders for your project.
```sh
#!/bin/sh
# List classifications. Add &cursor=<next_cursor> for the next page.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/document-classification-agent/api"

curl -sS "$BASE/documents?document_type=contract&limit=100" \
  -H "authorization: Bearer $OPERATOR_TOKEN"
```

2. Each page is HTTP 200 with `items` and, when more follow, `next_cursor`. The item fields are those of a classification in the reference.

**Check.** A document classified more than once has one item per classification; filter by `document_id` to see them all.

**When it goes wrong.**

- 400 `K9O_VALIDATION_ERROR` with `document_type must be one of contract, invoice, receipt, id_document, policy, spec, marketing, correspondence, other` or `limit must be an integer from 1 to 500`: use a value the message allows. Values are case-sensitive.
- A page holds fewer records than `limit`: follow `next_cursor` until it is absent.

**Next.** Classify a document again.

## 4. Classify a document again

**Goal.** Get a new classification for a document that already has a stored one, because its text changed or the first answer was poor.

**Before you start.** The earlier classification is stored (task 1). Role `PROJECT_EDITOR` or higher. You have the text again: the stored record holds no text.

**Steps.**

1. Run `snippets/illustrative/reclassify-a-document.sh` (curl: `snippets/illustrative/reclassify-a-document.sh`), with `<classification-id>` set to the earlier classification. The path carries the classification id. The document id comes from that record; send no `document_id`, or the same one.

Illustrative: shows the shape of the call. Replace the placeholders for your project.
```sh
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
```

2. The answer is HTTP 200, with the fields of task 1 plus `supersedes`, the id of the earlier record. `<new-classification-id>` is the `classification_id` of the new record. `outcome` is `low-confidence` when `confidence` is below the install's confidence threshold (60 percent when not set).

**Check.** `GET /documents?document_id=doc-7` lists both records. The new one has `"supersedes": "<classification-id>"`. The earlier record is unchanged; a reader that wants the current classification takes the record that no other record supersedes.

**When it goes wrong.**

- 404 `DOCUMENT_CLASSIFICATION_AGENT_CLASSIFICATION_NOT_FOUND`: no classification has this id. Check the id.
- 400 `K9O_VALIDATION_ERROR` with `document_id must match the classification's document, or be omitted`: leave `document_id` out.
- 413 or 415: the text is over 200,000 characters or the `mime_type` is not supported.

**Next.** Erase a document's classifications when asked.

## 5. Erase a document's classifications

**Goal.** Delete every classification of one document.

**Before you start.** Role `PROJECT_ADMIN`. You have the `document_id` as sent in task 1.

**Steps.**

1. Run `snippets/illustrative/erase-a-documents-classifications.sh` (curl: `snippets/illustrative/erase-a-documents-classifications.sh`).

Illustrative: shows the shape of the call. Replace the placeholders for your project.
```sh
#!/bin/sh
# Delete every classification of one document. Needs PROJECT_ADMIN.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/document-classification-agent/api"

curl -sS -X DELETE "$BASE/documents/doc-7/classifications" \
  -H "authorization: Bearer $OPERATOR_TOKEN"
```

2. The answer is HTTP 200 with `document_id` and `deleted`, the number of records deleted, superseded ones included.
3. Call again. The second answer is `"deleted": 0`.
4. When the platform erases a subject, it calls the agent's erasure route (`POST /erasure`). The agent holds `document_id`, the id your system gives a document, which is neither an email address nor a platform user id, so it can match nothing to the subject and answers `deleted: 0`, `not_found: 1`; the receipt shows that answer. Run the call above for the records themselves.

**Check.** A second call returns `deleted` 0, and `GET /documents?document_id=doc-7` returns no items.

**When it goes wrong.**

- 409 `DOCUMENT_CLASSIFICATION_AGENT_ERASE_QUEUED`: a project approval policy on the collection queued the delete. Nothing changed for that record and the erasure is not complete. Approve the queued deletion or lift the policy, then call again. Records deleted before the queued one stay deleted.
- 502 `DOCUMENT_CLASSIFICATION_AGENT_ERASE_FAILED`: the delete stopped part-way. Call again to continue.

**Next.** None. The route deletes only this agent's own records and never touches the document or any file.

## 6. Change what the agent is told

**Goal.** Control what the model reads for a document.

**Before you start.** Tasks 1 and 4 are done. No route or request field changes the system prompt, the nine types, the model or the temperature: the prompt is fixed, the model is the `default_inference_model` install setting (`phi-3-mini` when not set), and a `model` field in a body is ignored.

**Steps.**

1. Choose the text you send. The model reads the first 4,000 characters of `extracted_text`. Put the part that identifies the document (title, parties, headings) at the start, and drop cover pages or boilerplate.
2. Send a true `file_name`, `mime_type` and `byte_size`. The model reads all three with the text.
3. To change a result, classify again (task 4) with better text.

**Check.** Classify the same document with its heading text first, then with the boilerplate first, and compare `document_type` and `confidence`.

**When it goes wrong.**

- A long document is typed by its cover page: only the first 4,000 characters are read. Send the part that identifies it first.
- A scanned image gives an empty or garbled type: the agent does not read images. Send text from your own extraction step.

**Next.** Back to [task 1](#1-classify-the-first-document-and-read-the-result).
