# Hardware integration intake

Complete this with the machine manufacturer or the organization's machine and safety owners before implementing MQTT interpretation or any control operation. Attach the source manual, protocol document, firmware release notes and safety approval. Do not treat example values or an incomplete vendor response as authorization to operate equipment.

## Machine identity (OD-01)

| Field | Approved value / source |
| --- | --- |
| Manufacturer and support contact | |
| Machine make, model and variant | |
| Serial number / device identity method | |
| Controller and firmware versions | |
| Protocol and document revision | |
| Manufacturer supported operation list | |
| Machine operating-state definitions and authoritative source | |

## Broker and transport (OD-03)

| Field | Approved value / source |
| --- | --- |
| Broker product/version and deployment owner | |
| Hostname, port and network boundary (do not place secrets here) | |
| TLS version, CA trust, server-name validation and certificate rotation | |
| Client authentication method and credential provisioning/rotation | |
| Client identity and least-privilege ACL | |
| MQTT protocol version, keepalive, reconnect and session-expiry policy | |
| Topic namespace and machine identifier rules | |
| Retained-message policy and last-will behavior | |

For each topic, attach a schema document and complete the table:

| Purpose | Direction | Topic | QoS | Retained? | Schema/revision | Freshness/sequence rules |
| --- | --- | --- | --- | --- | --- | --- |
| Heartbeat / online state | | | | | | |
| Authoritative machine status | | | | | | |
| Telemetry | | | | | | |
| Fault / safety events | | | | | | |
| Command request (if supported) | | | | | | |
| Command acknowledgement/result | | | | | | |

## State, commands and acknowledgements (OD-01 / OD-03)

For every supported state and command, provide a vendor-backed definition. Add rows as needed.

| State or operation | Exact values / payload schema | Preconditions | Expected acknowledgement | Rejection and timeout behavior | Idempotency / correlation rules |
| --- | --- | --- | --- | --- | --- |
| Machine state | | | | | |
| Start preparation | | | | | |
| Pause preparation | | | | | |
| Resume preparation | | | | | |
| Stop preparation | | | | | |
| Reset / clear fault | | | | | |

Also document:

- Units, ranges, precision and invalid-value handling for every field.
- How to distinguish command accepted, execution started, completed, rejected, failed and timed out.
- Correlation identifier format, duplicate delivery behavior, ordering, replay and stale-message handling.
- Whether the controller reports state after reconnect or application restart, and how current work is reconciled.
- Safe behavior on broker loss, machine power loss, controller restart and network partition.
- Whether any operation can cause motion, heat, pressure, dispensing or other hazard, and the vendor's required operator confirmation.

## Safety review and interlocks (OD-02)

This section requires approval from the designated safety authority and manufacturer documentation. Software validation must not replace or bypass physical safeguards.

| Item | Required evidence / approved behavior | Approver and date |
| --- | --- | --- |
| Hazard analysis and applicable standards | | |
| Physical emergency-stop behavior and reset procedure | | |
| Door/lid, temperature, pressure, presence and other interlocks (as applicable) | | |
| Required safe state and stop behavior for each fault | | |
| Allowed transitions and prohibited transitions | | |
| Safe recovery after communication or power loss | | |
| Operator role, confirmation and training requirements | | |
| Maximum operating limits and source document | | |

## Integration evidence (OD-10)

| Evidence | Details |
| --- | --- |
| Vendor simulator or test controller, version and access | |
| Non-production broker and test credentials process | |
| Test machine identity and permitted test operations | |
| Vendor protocol conformance procedure | |
| Physical acceptance procedure and responsible safety authority | |
| Required logs, test vectors and sign-off record | |

## Approval gate

Before implementing the adapter, record the reviewed source documents and approvals in `docs/open_decisions.md`. The implementation must be reviewed against the exact firmware/protocol revision, tested with the vendor simulator, and then accepted on the physical machine under the approved test procedure. Until then, machine commands remain unavailable and MQTT input must not be presented as authoritative machine state.
