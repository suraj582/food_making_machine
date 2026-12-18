# API contract

Base path: /api/v1. JSON request and response bodies. Authenticated endpoints use Authorization: Bearer token and enforce the endpoint's permission server-side. Tokens expire after eight hours in the current build and are stored by the Linux app with flutter_secure_storage.

Protected resource routes return `401` when the bearer token is missing, invalid, revoked or expired, `403` when the session is valid but lacks the required permission, and `503` when the backend cannot verify authorization because its database is unavailable. This lets the tablet expire a stale local session without confusing it with an access-policy denial.

| Method | Path | Access | Purpose |
|---|---|---|---|
| GET | /health | Public | Backend, database, broker and machine configuration states |
| POST | /auth/login | Public | Username/password sign-in |
| GET | /auth/me | Authenticated user | Current identity and role |
| POST | /auth/logout | Authenticated | Revoke current token |
| POST | /auth/change-password | Authenticated | Change password; revoke other sessions |
| GET | /machines | machines:read | Configured enabled machine identities; live state remains unknown |
| GET | /foods | foods:read | Configured catalog; availability requires an approved recipe |
| GET | /preparations?limit=50&offset=0&q=&status= | preparations:read | Ordered history page with server-side search, status filter and start/completion timestamps plus duration when available |
| GET | /events | events:read | Notifications for the current user (plus broadcast notifications) and recorded machine faults |
| POST | /commands | Disabled | Always denied until a supported, reviewed machine protocol exists |

The public health response reports MQTT as `not_configured`, `invalid_configuration`, `connecting`, `connected`, `disconnected`, or `connection_failed`. A valid configuration is not shown as connected until the broker connection callback confirms success.

`GET /auth/me` validates the current session and returns the user's identity and role without requiring access to a particular resource. Resource endpoints continue to enforce their own permission keys.

Password change returns `401` for an expired/invalid session, `400` for an invalid current password or replacement, `409` if a concurrent password update wins, and `503` for an authentication/database failure. The password update, other-session revocation and audit record are committed atomically.

Login returns `401` for invalid credentials or lockout and `503` when authentication storage, cryptographic token creation, session creation or the required audit write is unavailable. On successful login, session creation, failed-attempt reset and success audit are committed in one database statement that also rechecks the password hash, account enabled state and lockout window.

Food catalogue entries include `image_url` (nullable), availability and an array of approved recipe metadata. Recipe metadata contains its configured recipe key, optional machine key and optional estimated preparation duration in seconds. Missing values remain null; the service does not infer timing or machine compatibility.

Preparation history items include `started_at`, nullable `completed_at`, and nullable `duration_seconds`. Duration is computed from the persisted start and completion timestamps; incomplete or missing timestamps remain null. The tablet displays unavailable values as an em dash.

The preparations endpoint accepts an optional case-insensitive `q` search (up to 128 Unicode characters) across preparation ID, food name and machine ID, plus an optional exact `status` filter from the persisted lifecycle statuses. Invalid UTF-8, unsupported statuses and overly long queries return `400`. Filtering is applied before limit/offset pagination, with a stable creation-time and ID ordering, so later matching records remain discoverable.

Example food item:

    {"id":"food-key","name":"Configured name","description":"","category":"","image_url":null,"available":false,"recipes":[]}

Login request:

    {"username":"operator-name","password":"user-supplied-secret"}

Successful response:

    {"token":"opaque-random-token","user":{"id":"...","username":"operator-name","role":"operator"}}

Errors use {"error":"human-readable message","code":"stable_code"}. The service caps request bodies at 64 KiB and does not log request bodies, credentials or tokens.

The current API is intentionally local-first. If a separate tablet/server topology is selected, define TLS, service identity, endpoint discovery and certificate rotation before exposing it on a network.
