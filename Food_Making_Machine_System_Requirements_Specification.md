<!-- Markdown companion to Food_Making_Machine_System_Requirements_Specification.docx -->

SYSTEM REQUIREMENTS
SPECIFICATION

Food Making Machine Management and Control System

| Document field | Value |
| --- | --- |
| Document ID | FM-SRS-001 |
| Version | 1.0 — Initial requirements baseline |
| Source | User-provided Master Development Prompt |
| Status | Draft for stakeholder and hardware review |

### Purpose

Define functional, interface, data, safety, security, operational and verification requirements for a Linux touchscreen system that manages and controls a food making machine. This specification converts the supplied prompt into reviewable requirements. It does not claim that any specific machine protocol, capability or safety envelope has been verified.

### Baseline principle

The system shall use Flutter/Dart, Riverpod, a modular C backend, PostgreSQL and MQTT. Machine-dependent commands, telemetry, recipes, limits and interlocks require confirmation against actual hardware documentation.

## Document control

| Version | Date | Change | Owner |
| --- | --- | --- | --- |
| 1.0 | 10 Dec 2026 | Initial SRS from supplied prompt | Stakeholders — TBD |

### Review and approval

| Role | Name | Approval/date |
| --- | --- | --- |
| Product owner | TBD | Pending |
| Machine/safety authority | TBD | Pending |
| Software lead | TBD | Pending |
| Operations | TBD | Pending |

## Contents

1. 1. Purpose and scope

1. 2. System overview

1. 3. Constraints and assumptions

1. 4. Functional requirements

1. 5. Interfaces and data

1. 6. Safety, security and reliability

1. 7. Quality requirements

1. 8. Deployment and operations

1. 9. Verification and acceptance

1. 10. Delivery phases

1. 11. Open decisions

1. Appendix A. Traceability

## 1. Purpose and scope

The system provides an operator-facing tablet and backend services for authorized users to view machine status, choose supported food items, configure supported settings, issue commands, monitor progress, review history and receive fault or system notifications.

### 1.1 In scope

- Flutter Linux touchscreen application with feature modules.

- C backend for authentication, authorization, machine lifecycle, command validation, MQTT, persistence, events and audit records.

- PostgreSQL persistence, migrations, backup and restore guidance.

- MQTT communication between backend and machine using the verified device protocol.

- Linux build, service management, logs, testing strategy and documentation.

### 1.2 Excluded until confirmed

- Machine firmware changes or alteration of physical safety controls.

- Unverified recipes, capabilities, operating limits, telemetry units or MQTT contracts.

- Specific role matrix, network topology, API protocol, retention period or Linux distribution.

- Claims of measured performance, successful tests, hardware validation or production readiness.

## 2. System overview and context

The tablet communicates with the C backend. The backend is the policy and integration boundary: it authenticates users, authorizes actions, validates machine state and payloads, communicates over MQTT, and persists authoritative application records. Privileged MQTT credentials shall not be embedded in the Flutter client.

![System diagram](food_machine_srs_assets/diagram_1.png)

Figure 1. Logical system context. Tablet-to-backend protocol and deployment topology remain to be selected.

### 2.1 Component responsibilities

| Component | Responsibilities | Technology |
| --- | --- | --- |
| Tablet app | Touch UI, sign-in, machine/menu views, configuration, command intent, progress, history, notifications | Flutter, Dart, Riverpod |
| Backend | Authentication, authorization, validation, lifecycle, MQTT, persistence, audit | Modular C |
| Data store | Users, roles, machines, recipes, sessions, telemetry, faults, notifications, audit | PostgreSQL |
| Machine interface | Status, telemetry, heartbeat, commands, acknowledgements, preparation/fault events | MQTT; contract TBD |

The context figure is logical, not a network deployment diagram. REST/HTTP is only a possible backend API style in the source prompt; the exact client protocol, process placement, broker topology and trust boundaries require confirmation.

## 3. Constraints and assumptions

| ID | Constraint / assumption |
| --- | --- |
| C-01 | Frontend: Flutter/Dart; target: Linux desktop/tablet. |
| C-02 | State management: Riverpod. |
| C-03 | Backend: C; persistent database: PostgreSQL. |
| C-04 | MQTT is the primary real-time backend-to-machine mechanism. |
| C-05 | Linux target and device profile are TBD; build/runtime evidence must come from a compatible Linux environment. |
| A-01 | Supported machine operations and protocol are specified by an external authoritative hardware source. |
| A-02 | A simulator may support software integration tests but cannot establish physical-machine validation. |
| A-03 | Example topic names/payloads in the prompt are illustrative only. |

## 4. Functional requirements

“Shall” statements are normative. Stable identifiers support design, verification and traceability.

### 4.1 Startup and connectivity

| ID | Requirement |
| --- | --- |
| FR-001 | Show initialization progress and separately report verified backend, broker and machine availability states where checks are available. |
| FR-002 | Do not display successful connectivity until the relevant connection is verified. |
| FR-003 | Present backend and connection failures in an understandable state with recovery guidance. |
| FR-004 | Monitor broker connection and machine heartbeat freshness using documented configured thresholds (values TBD). |

### 4.2 Authentication and machine access

| ID | Requirement |
| --- | --- |
| FR-010 | Support login and logout with server-side credential validation. |
| FR-011 | Enforce session expiry and failed-login handling; policy values are TBD. |
| FR-012 | Backend shall authorize every privileged operation; hiding a client control is not authorization. |
| FR-013 | List machines available to the user with identity and connection status. |
| FR-014 | Reject selection or operation on unavailable or unauthorized machines. |
| FR-015 | Display machine name, ID and serial number when supplied by trusted configuration/device identity. |

### 4.3 Food, recipe and configuration

| ID | Requirement |
| --- | --- |
| FR-020 | Display configured food name, image, description, category, preparation time, availability and linked recipe when supplied. |
| FR-021 | Expose only preparation parameters supported by verified machine hardware and protocol. |
| FR-022 | Backend shall validate recipe, parameter values, quantity and machine compatibility before command publication. |
| FR-023 | Present a preparation summary for review before submission. |
| FR-024 | Do not invent or synthesize supported recipes or operating limits. |

### 4.4 Machine control and lifecycle

| ID | Requirement |
| --- | --- |
| FR-030 | Offer start, pause, resume, stop or reset only when the target machine confirms that operation is supported. |
| FR-031 | Require explicit confirmation for operations designated potentially dangerous in approved interaction design. |
| FR-032 | Backend shall validate authorization, machine state, payload and allowed transition before publishing a control command. |
| FR-033 | Give every command a unique correlation ID, machine association and timestamp. |
| FR-034 | Publishing a command shall not count as execution success; process the appropriate machine acknowledgement. |
| FR-035 | Prevent duplicate preparation starts for the same applicable machine/session state. |
| FR-036 | Distinguish pending, acknowledged, rejected, timed-out and failed command states. |
| FR-037 | Mark preparation complete only after a valid completion event from the machine or approved authoritative source. |
| FR-038 | Persist preparation outcome and relevant timestamps in PostgreSQL. |

![System diagram](food_machine_srs_assets/diagram_2.png)

Figure 2. Preparation lifecycle; rejected or timed-out commands lead to a visible failure and audit record.

### 4.5 Status, telemetry and faults

| ID | Requirement |
| --- | --- |
| FR-040 | Dashboard shall show machine identity, online/offline and operating state, current preparation and progress when supported. |
| FR-041 | Temperature, lid/door state, sensor readings and remaining time shall appear only when provided by verified telemetry or a documented reliable calculation. |
| FR-042 | Live preparation view shall show food, session ID, status, progress, elapsed time, supported readings, warnings and outcome. |
| FR-043 | Validate incoming telemetry; reject or quarantine malformed, stale, duplicated or out-of-sequence messages under documented rules. |
| FR-044 | Display machine faults and safety warnings with time and machine association. |
| FR-045 | Production UI shall not use fabricated real-time values. |

### 4.6 History, notifications and settings

| ID | Requirement |
| --- | --- |
| FR-050 | History shall show preparation ID, food, start/completion times, duration, final status and machine ID when available. |
| FR-051 | History shall support search, filtering and pagination. |
| FR-052 | Notifications shall represent supported completion, connectivity, fault, safety warning and command failure events. |
| FR-053 | Settings shall provide authorized machine/app information, profile, theme, version and logout. |
| FR-054 | Sensitive configuration shall not be exposed to unauthorized users. |

## 5. Interfaces and data

### 5.1 MQTT interface

- Backend owns privileged MQTT credentials; Flutter uses backend unless a reviewed decision requires direct MQTT.

- MQTT client supports authentication, TLS where supported, publish/subscribe, configured QoS, connection monitoring, reconnection, heartbeat, validation, duplicate handling, timestamps and acknowledgements.

- After reconnect, do not automatically replay old control commands; apply explicit policy to retained messages.

- Use command IDs and acknowledgements to correlate request and outcome.

| Proposed topic pattern — illustrative | Intended use; confirm with machine specification |
| --- | --- |
| foodmachine/{machineId}/status | Machine state |
| foodmachine/{machineId}/telemetry | Sensor/progress data |
| foodmachine/{machineId}/heartbeat | Liveness |
| foodmachine/{machineId}/command | Backend-to-machine command |
| foodmachine/{machineId}/command/ack | Machine acknowledgement |
| foodmachine/{machineId}/preparation | Preparation events |
| foodmachine/{machineId}/fault | Fault events |
| foodmachine/{machineId}/event | Other events |

Final topics, schemas, QoS, retained-message policy, units, timestamp authority, timeout policy, TLS profile and command semantics are pending confirmation against machine/broker specifications.

### 5.2 Client API and secret storage

| ID | Requirement |
| --- | --- |
| IR-001 | Document the Flutter-to-backend interface. Protocol, endpoint catalogue, versioning and streaming method remain TBD. |
| IR-002 | Use Linux secure storage for client-held secrets/tokens where required and supported by the target. |
| IR-003 | Externalize configuration; never hardcode credentials, broker addresses or database passwords in source. |
| IR-004 | User messages and logs shall not expose passwords, tokens, secrets or sensitive connection values. |

### 5.3 Data model and persistence

The following proposed entities come from the prompt; final schema depends on confirmed requirements. PostgreSQL schema shall use suitable keys, relationships, constraints, indexes, timestamps, transactions and migrations.

| Proposed entities | Representative data |
| --- | --- |
| users, roles, permissions, role_permissions | Accounts, hashed passwords, roles and grants |
| machines, machine_status | Identity and current/last-known status |
| recipes, food_items | Approved catalogue, configuration, availability |
| preparation_sessions, preparation_events | Lifecycle, timestamps, transitions, final result |
| machine_telemetry, machine_faults | Validated readings and faults |
| notifications, audit_logs | Operator events and security/action history |
| application_settings | Non-secret configuration and preferences |

| ID | Requirement |
| --- | --- |
| DR-001 | Never store plaintext passwords; use an appropriate established password-hashing method. |
| DR-002 | Use parameterized SQL. |
| DR-003 | Define appropriate primary/foreign keys, uniqueness and required-field constraints. |
| DR-004 | Deliver schema changes as versioned migrations. |
| DR-005 | Document backup and restore. |
| DR-006 | Select telemetry retention/partitioning based on measured volume and operational need; values TBD. |

## 6. Safety, security and reliability

### 6.1 Safety

| ID | Requirement |
| --- | --- |
| SR-001 | Enable machine control only after protocol and applicable safety requirements have been reviewed. |
| SR-002 | Backend shall validate machine state and required interlocks before each supported operation. |
| SR-003 | Do not bypass hardware interlocks or replace physical emergency-stop mechanisms. |
| SR-004 | Prevent invalid state transitions and provide clear rejection feedback. |
| SR-005 | Show communication loss and do not replay/restart control automatically. |
| SR-006 | After application restart during preparation, reconcile authoritative state and do not restart preparation. |
| SR-007 | Obtain actual limits and stop behavior from manufacturer/hardware documentation and safety authority approval. |

### 6.2 Security

| ID | Requirement |
| --- | --- |
| SEC-001 | Support authentication, session management, password change and role-based access control. |
| SEC-002 | Backend enforces authorization for every privileged request. |
| SEC-003 | Manage database, broker and session secrets outside source code, using target-appropriate protection. |
| SEC-004 | Use MQTT authentication and TLS where supported; document least-privilege topic permissions. |
| SEC-005 | Audit security-relevant actions and command outcomes without recording secrets. |
| SEC-006 | Technical logs provide diagnostic context without credentials or tokens. |

### 6.3 Reliability and fault recovery

![System diagram](food_machine_srs_assets/diagram_3.png)

Figure 3. Recovery behavior for disconnects, invalid telemetry and faults.

| ID | Requirement |
| --- | --- |
| REL-001 | Distinguish backend, database, broker and machine unavailability. |
| REL-002 | Reconnection restores subscriptions/monitoring without stale command replay. |
| REL-003 | Handle duplicate/delayed messages idempotently using identifiers, time and documented freshness rules. |
| REL-004 | Retain enough state to reconcile active preparation after restart, subject to defined source-of-truth rules. |
| REL-005 | Surface understandable errors and preserve technical diagnostic context. |

## 7. Quality requirements

| Area | Requirement |
| --- | --- |
| Usability | Light theme by default, readable status, large touch controls, consistent spacing, clear loading/empty/error/success states. |
| Responsive UI | Support target tablet resolutions and portrait/landscape where practical; exact sizes/orientation TBD. |
| Performance | Agree and measure startup, dashboard, MQTT, acknowledgement, query, ingestion, CPU and memory targets; no unmeasured claims. |
| Maintainability | Feature-based Flutter modules, Clean Architecture, consistent Riverpod, modular C, explicit errors, minimal dependencies. |
| Observability | Structured app/backend logs with diagnostic identifiers and no secrets. |
| Portability | Build and verify Linux in a target-compatible environment; Windows-only build is not Linux evidence. |
| Accessibility | Readable text and operable controls on selected tablet; detailed targets TBD. |

## 8. Deployment and operations

| ID | Requirement |
| --- | --- |
| OPS-001 | Build Flutter application for Linux desktop and support touchscreen input. |
| OPS-002 | Where kiosk mode is required, support full-screen launch and configured startup on boot. |
| OPS-003 | Handle network interruption, graceful shutdown and restart with observable logs. |
| OPS-004 | Build C backend with GCC-compatible toolchain and manage as systemd service with restart behavior. |
| OPS-005 | Load configuration securely from environment or approved configuration source. |
| OPS-006 | Document dependencies, migrations, broker requirements, services, logs and troubleshooting. |
| OPS-007 | Restrict PostgreSQL access and document backup/restore. |
| OPS-008 | Target Linux version, tablet, boot/login approach and kiosk needs remain TBD. |

## 9. Verification and acceptance

No test or performance result is asserted here. Simulator results must be identified as simulator evidence and do not establish physical machine behavior.

| Verification class | Coverage examples |
| --- | --- |
| Flutter unit/widget | Navigation, validation, providers, authentication states, live status, errors, responsive layouts |
| C backend unit | Auth, authorization, validation, transitions, parsing and resource/error handling |
| Database | Migrations, constraints, transactional persistence, backup/restore procedure |
| MQTT integration | Publish/subscribe, correlation, duplicates, delay, broker loss and reconnect |
| End-to-end | Flutter → backend → broker → simulator/device → backend → PostgreSQL → Flutter |
| Performance | Startup, dashboard, message/ack latency, queries, ingestion, CPU/memory, recovery |
| Hardware validation | Actual protocol/commands, safety interlocks, touchscreen in target environment |

### 9.1 Acceptance criteria

1. Flutter builds and runs on selected Linux tablet; touch interaction is usable.

1. C backend builds and connects to PostgreSQL.

1. MQTT connection and machine status work using confirmed protocol.

1. Supported commands validate, receive acknowledgement and update UI; duplicate/stale behavior is verified.

1. Preparation updates and terminal events persist; completion relies on valid authoritative event.

1. Network/broker loss is handled without stale command replay or automatic preparation restart.

1. Authentication, authorization, logs, migrations, backup and documentation are verified.

1. Unit/integration tests pass; physical-machine validation is separately evidenced.

1. Critical safety/security findings are resolved or formally dispositioned before production.

## 10. Delivery phases

| Phase | Outcome / exit focus |
| --- | --- |
| 1. Repository and requirement analysis | Inspect existing code; confirm machine, MQTT, Linux, safety, and data assumptions; document unknowns. |
| 2. Foundation | Flutter/Riverpod structure, theme/navigation, C service foundation, configuration, PostgreSQL connectivity. |
| 3. Authentication and database | Migrations, users, sessions, authorization and security controls. |
| 4. MQTT integration | Broker client, subscriptions, validation, command/ack, reconnect and telemetry. |
| 5. Machine management | Selection, status, telemetry, events and faults. |
| 6. Food and recipes | Approved menu, recipe mapping, supported settings and validation. |
| 7. Machine control | Confirmed commands, safety/state validation and live preparation. |
| 8. History and notifications | Persisted sessions, search/filter/page, notifications and audit. |
| 9. Verification and optimization | Unit/integration/performance testing, Linux tablet and hardware validation. |
| 10. Linux deployment | Packaging, systemd, database/broker setup and installation documentation. |

## 11. Open decisions and risks

| ID | Decision/evidence required | Owner | Status |
| --- | --- | --- | --- |
| OD-01 | Machine make/model, firmware, supported commands, authoritative state | Product + vendor | Pending |
| OD-02 | Approved safety limits, interlocks, emergency behavior and sign-off | Safety authority | Pending |
| OD-03 | Broker, security, topics, schemas, QoS, retain rules, units, acknowledgement/timeouts | Machine/backend leads | Pending |
| OD-04 | Linux distribution/version, tablet, resolution/orientation, kiosk/startup | Operations | Pending |
| OD-05 | Flutter/backend protocol, API, streaming and trust boundary | Architecture lead | Pending |
| OD-06 | Roles, permission matrix, session expiry, lockout and password policy | Product/security | Pending |
| OD-07 | Recipe source, approval, parameter ranges and catalogue ownership | Product/vendor | Pending |
| OD-08 | Retention, backup RPO/RTO and privacy needs | Operations/product | Pending |
| OD-09 | Performance targets, machine count, concurrency and telemetry rate | Engineering | Pending |
| OD-10 | Simulator and physical integration test access | Project lead | Pending |

Primary risk: control functionality depends on accurate hardware protocol and safety information. Until OD-01 through OD-03 are resolved, commands and operating limits are not implementation-ready.

## Appendix A. Requirement traceability

| Source prompt area | SRS coverage |
| --- | --- |
| Project overview and mandated stack | Sections 2, 3 and 8 |
| Repository inspection and reuse | Phase 1 in Section 10 |
| Architecture and UI/screen requirements | Sections 2, 4 and 7 |
| MQTT, commands and examples | Sections 4–6 and 9; examples marked illustrative |
| Database and proposed entities | Section 5.3 |
| Authentication and authorization | Sections 4.2 and 6.2 |
| Preparation workflow | Section 4.4 and Figure 2 |
| Safety and reliability | Section 6 and Figure 3 |
| Linux deployment | Section 8 |
| Testing and performance | Section 9 |
| Errors, logs and documentation | Sections 4, 6, 8 and 9 |
| Phases and acceptance | Sections 9 and 10 |

## Appendix B. Verification convention

This baseline does not assign business priority because the source prompt does not define criticality. Verification evidence should record requirement ID, test environment, build/version, machine or simulator identity, data, observed result and deviations.
