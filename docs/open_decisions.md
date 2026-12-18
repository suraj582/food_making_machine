# Open decisions

These items are unresolved in the provided SRS and block production hardware operation:

- OD-01 to OD-03: machine model/firmware, authoritative status, supported commands, topic/payload contract, QoS, TLS, acknowledgements, interlocks and safety review.
- OD-04: target Linux distribution, tablet, resolution, orientation and kiosk startup.
- OD-05: remote API deployment, TLS/trust boundary, and whether API streaming is required. The current local-first HTTP REST/polling default is recorded in [ADR 0001](decisions/0001-client-backend-boundary.md); it is not production approval for a remote topology.
- OD-06: approved role/permission matrix, lockout/session policies and password policy.
- OD-07: recipe catalogue owner, approval and supported configuration bounds.
- OD-08: telemetry/inbox retention, backup RPO/RTO and privacy requirements.
- OD-09: deployment scale and measured performance targets.
- OD-10: simulator/device access for integration and physical acceptance.

Use [the hardware integration intake](hardware_integration_intake.md) to collect the vendor protocol, transport, state, command, safety and acceptance evidence needed to resolve OD-01 through OD-03 and OD-10.

Current implementation policy: no fabricated catalog content, machine state, telemetry, recipe values or command success. The application and backend provide authentication, read-only management foundations, persisted history/events, and optional passive MQTT storage. The physical command path remains disabled.
