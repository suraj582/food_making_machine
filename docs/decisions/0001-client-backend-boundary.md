# ADR 0001: Tablet to backend boundary

## Status

Implemented as a local-first development default. Product and operations approval for the production topology is pending under OD-04 and OD-05.

## Decision

- The Flutter tablet calls the C backend over versioned JSON HTTP endpoints under `/api/v1`.
- The backend owns PostgreSQL access, authentication and authorization, and all privileged broker credentials. The tablet never connects directly to MQTT or PostgreSQL.
- When the tablet and backend run on the same Linux device, the backend listens on loopback and the client uses HTTP to `127.0.0.1`.
- The backend rejects non-loopback IPv4 bind addresses while direct TLS is unavailable.
- A remote tablet/backend topology is not enabled by this default. It requires TLS termination, server identity validation, endpoint configuration and certificate lifecycle review before the backend is exposed beyond loopback.
- Health status is polled every 10 seconds while the dashboard is visible. The API has no streaming interface in this implementation.
- Authenticated requests use opaque bearer tokens stored by the Linux client in Secret Service. The backend validates token hash, expiry, revocation, account state and the required permission on each request.

## Consequences

This boundary permits offline/local operation without publishing broker credentials to the tablet. Remote deployment, API streaming, target device and kiosk behavior remain open until the product and operations owners approve them. HTTP loopback must not be reused as a remote deployment configuration.

## Evidence in the repository

- [Architecture](../architecture.md) documents loopback binding and the broker trust boundary.
- [API contract](../api.md) documents the versioned endpoints and authenticated access.
- `food_machine_app/lib/src/data/api_client.dart` implements the tablet HTTP client and build-time endpoint.
- `c_backend/src/auth.c` validates hashed, expiring and revocable sessions with endpoint permissions.
