# Architecture

## Runtime boundary

The Flutter tablet application calls the C HTTP API. The C service owns authentication, authorization, PostgreSQL access and broker credentials. The tablet never connects directly to MQTT.

    Flutter Linux tablet
      ├── HTTPS through a trusted TLS proxy when API is remote
      └── HTTP loopback for a co-located tablet/backend
              C backend
              ├── PostgreSQL
              └── optional MQTT passive subscriber

The backend accepts only IPv4 loopback bind addresses and defaults to 127.0.0.1. It does not include TLS termination. A same-host reverse proxy can terminate TLS while the backend remains on loopback; exposing a remote API requires a reviewed TLS and trust design before the bind policy changes.

## Machine boundary

The SRS has no confirmed machine make/model, firmware, MQTT topic contract, payload schema, command list, interlock behavior or safety approval. The current backend therefore:

- reports live machine state as unknown;
- can optionally subscribe to exact topics supplied by the machine owner, and stores messages as opaque inbox records;
- does not parse those records into machine state;
- does not expose any command publishing implementation or grant a machine-control permission;
- does not replay retained messages as commands.

Implement a protocol adapter only after the vendor contract and safety review are available. Machine-side interlocks and emergency stops remain authoritative.

## Implemented state authority

PostgreSQL stores user accounts, hashed passwords, expiring/revocable sessions, role permissions, configured machine identities, foods, recipes, preparation records, events, faults, notifications, audit records and opaque inbound MQTT messages. No catalog or telemetry fixture data is seeded.
