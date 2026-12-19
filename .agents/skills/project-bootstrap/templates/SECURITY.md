# Security

Read by `security-reviewer` before archive and by the design step for any security-sensitive change.

## Assets and data classification

| Data | Class (public / internal / sensitive) | Where stored | Retention |
|---|---|---|---|
| {{}} | {{}} | {{}} | {{}} |

## Trust boundaries

{{List where untrusted input enters: browser, public API, uploads, webhooks, third-party services, model output.}}

## Authentication and authorization

- Authentication: {{mechanism, session or token lifetime}}
- Authorization: {{model: roles, ownership checks}}. Enforced in {{layer}}, never only in the UI.
- Rule: every endpoint declares its required role in the OpenAPI spec.

## Secrets and configuration

- No secrets in the repo. Use {{mechanism}}. `.env.example` has names only.
- Rotation: {{}}

## Required controls

- [ ] Input validation at the API boundary against the OpenAPI schema
- [ ] Parameterized queries only
- [ ] Output encoding in the frontend; no raw HTML injection
- [ ] Rate limiting on {{auth, expensive endpoints}}
- [ ] Audit log for {{sensitive actions}}
- [ ] Dependency scanning in CI
- [ ] {{project-specific}}

## Threats worth reviewing

| Threat | Where | Mitigation |
|---|---|---|
| {{}} | {{}} | {{}} |

## Out of scope

{{What this project does not defend against, so reviewers do not flag it.}}
