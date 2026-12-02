# API and Edge Function Contracts

Implement typed request/response schemas and stable error codes. Exact route naming can be adjusted, but behavior must remain.

## Authentication
Use Supabase Auth client SDK. Never implement custom password storage.

## `create-exam-attempt`
Request:
```json
{
  "stream_id": "uuid",
  "mode": "MOCK",
  "idempotency_key": "client-generated-unique-string"
}
```
Response:
```json
{
  "attempt_id": "uuid",
  "status": "IN_PROGRESS",
  "server_now": "ISO-8601",
  "expires_at": "ISO-8601",
  "duration_seconds": 7200,
  "pattern_version": 1,
  "sections": [],
  "questions": []
}
```
Question payload contains only question ID, text, options in randomized order, position, section and safe display metadata. It must not contain correct option, answer key, or hidden explanation.

Possible errors:
- `STREAM_NOT_AVAILABLE`
- `PATTERN_NOT_VERIFIED`
- `INSUFFICIENT_VERIFIED_POOL`
- `ACTIVE_ATTEMPT_EXISTS`
- `UNAUTHORIZED`

## `save-answer`
Request:
```json
{
  "attempt_id": "uuid",
  "question_id": "uuid",
  "selected_option_id": "uuid-or-null",
  "marked_for_review": false,
  "client_sequence": 12
}
```
Validate ownership, attempt status, expiry, question membership and option membership. Return authoritative save time.

## `get-attempt`
Return attempt status, server time, expiry, safe questions and saved responses. Never return answer keys.

## `submit-exam`
Request:
```json
{
  "attempt_id": "uuid",
  "idempotency_key": "unique-string"
}
```
Server finalizes and scores. Duplicate requests return same result.

## `report-question`
Create a student-owned report with category, comment and optional evidence URL.

## Admin functions
- `admin-import-questions`: parse and stage only.
- `admin-review-question`: approve/reject with reviewer identity and evidence.
- `admin-publish-stream`: validate all source/pattern/topic dependencies.
- `admin-revoke-content`: retire content and record reason.
- `admin-manage-student`: suspend/reactivate with reason.

Every admin endpoint must verify role server-side. Admin UI calls are not authorization.

## Error handling
Use structured errors:
```json
{
  "code": "INSUFFICIENT_VERIFIED_POOL",
  "message": "Not enough approved questions for this section.",
  "details": {
    "section": "section-id",
    "required": 40,
    "available": 27
  },
  "request_id": "uuid"
}
```
Do not include internal stack traces or secrets in client errors.
