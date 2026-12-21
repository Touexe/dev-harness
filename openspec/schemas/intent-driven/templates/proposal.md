## Why

<!-- Explain the motivation for this change. What problem does this solve? Why now? -->

## What Changes

<!-- Describe what will change. Be specific about new capabilities, modifications, or removals. -->

## Capabilities

### New Capabilities
<!-- Capabilities being introduced. Replace <name> with kebab-case identifier (e.g., user-auth, data-export, api-rate-limiting). Each creates specs/<name>/spec.md with OpenSpec delta headers and Gherkin-style scenarios. -->
- `<name>`: <brief description of what this capability covers>

### Modified Capabilities
<!-- Existing capabilities whose behaviour is changing (not just implementation).
     Only list here if spec-level behaviour changes. Each needs a delta spec.md file.
     Use existing spec names from openspec/specs/. Leave empty if no requirement changes. -->
- `<existing-name>`: <what behaviour is changing>

## Impact

<!-- Affected code, APIs, dependencies, systems -->

## Risk

<!-- One line `Risk: low | standard | high` and one sentence why. It decides how much checking this change gets.
     low: small and reversible; no auth, money, personal data, secrets, data migration or public contract change.
     high: touches any of those, crosses services, or is hard to undo.
     Everything else is standard. When unsure, choose standard. -->
Risk: standard
