# Capability Map

Last verified against commit: `<COMMIT_SHA>`  
Verified on: `<YYYY-MM-DD>`  
Update the date and commit only when this file's facts change.

Status: `verified` = found in the repository or executed; `planned` = decided but not yet present (greenfield). `unknown` = not yet decided or discovered. Allowed values: `planned | verified | unknown`.

This map is derived from repository evidence. It is not a fixed frontend/backend classification.

## Units and boundaries

| Unit or subsystem | Paths | Built/tested/deployed/published as | Dependencies and consumers | Status |
| --- | --- | --- | --- | --- |
| `<repository term>` | `<paths>` | `<verified lifecycle>` | `<verified relationships>` | `<planned/verified/unknown>` |

## Detected capability workstreams

| Workstream | Scope and entry points | Contracts/invariants | Validation and good examples | Status |
| --- | --- | --- | --- | --- |
| `<interaction, contract, data, async, artifact, infrastructure, security, or repository-specific term>` | `<paths>` | `<observable promises>` | `<commands/tests/example paths>` | `<planned/verified/unknown>` |

Only include workstreams supported by evidence, or `planned` workstreams traced to the product brief or stack ADR. One unit may have multiple rows.

<!-- template: Remove template comments when filling this file. -->

Design system: `<component library and design-token paths, or none found>`. Reuse existing components; justify new ones in the specification.

## Cross-cutting concerns

<!-- template: Record concerns spanning multiple units, such as identity, authorization, observability, configuration, generation, localization, accessibility, privacy, performance, or release ordering. -->

## Risk zones

Owner-stated during onboarding (the playbook's `onboarding.md`). A task that changes a listed path starts at that zone's minimum route.
If the owner names none, keep one row: `none stated`. If the question went unanswered, keep one row: `| unknown — asked, not answered (<YYYY-MM-DD>) | — | — | — | — |`.

| Zone | Paths | Why | Minimum route | Source |
| --- | --- | --- | --- | --- |
| `<payments, authorization, sensitive data, difficult rollback, or repository term>` | `<paths, or planned area>` | `<what a wrong change costs>` | `<Standard or Full>` | `<owner, YYYY-MM-DD or evidence path>` |

Considered, not risk zones: `<paths with (owner, YYYY-MM-DD), or none>`

## Scope rules

- Root commands and policy: `<evidence>`
- Unit-scoped commands and policy: `<evidence>`
- Affected/dependent-unit selection: `<tool/configuration or manual rule>`
- Nested instruction boundaries: `<paths or none>`
- Scope rules that name full commands apply to the final run, not to intermediate commits (see the check scope in `workflow.md`).

## Unknowns and external facts

- `<consumer, production scale, ownership, operational, or compliance fact not established by the repository>`

## Maintenance triggers

Update this map when units, interfaces, dependency direction, commands, ownership, compatibility promises, deployment topology, or cross-cutting policy changes.
