# Security Audit & Hardening Notes

## Context
This document summarizes practical security concerns observed in the repository and proposes a prioritized hardening plan.

It is intended as an internal engineering checklist focused on:
- secret exposure prevention
- auth/session robustness
- network/API safety
- mobile overlay/accessibility risk controls
- dependency and release hygiene

> Note: This is a repository-level static review. A complete assessment should include runtime penetration testing, mobile binary analysis, and backend policy validation.

---

## 1) Secrets & Credential Exposure

### Observations
- Project contains files that commonly become secret-leak vectors if committed carelessly (example: `keys.txt`, backup/artifact files, logs).
- `lib/main.dart` includes default values for Supabase URL and anon key via `String.fromEnvironment(...)` fallbacks.

### Risks
- Secrets or quasi-secrets can leak through committed artifacts or fallback values.
- Developers may assume fallback defaults are safe for all environments.

### Recommendations
1. Treat **all** environment/config values as sensitive until classified.
2. Remove accidental key files from VCS history when feasible.
3. Enforce secret scanning in CI (e.g., gitleaks/trufflehog).
4. Use environment-specific injection only (no production-like defaults embedded in app source).
5. Rotate any exposed credentials immediately if uncertain.

---

## 2) Authentication & Session Security

### Observations
- App startup includes a session-restore wait step before first-frame API usage.
- Auth relies on Supabase session state and token propagation.

### Risks
- Race conditions around auth restoration can produce unauthenticated requests.
- If session state handling diverges across files, security behavior becomes inconsistent.

### Recommendations
1. Keep a single auth/session gateway path for API callers.
2. Add integration tests for startup + token availability.
3. Fail closed on missing/expired token for protected operations.
4. Centralize token-refresh/error handling in one client layer.

---

## 3) Network/API Client Hardening

### Observations
- Multiple service/client files exist across features and core network layers.
- Repeated patterns can lead to uneven header, timeout, retry, and error handling behavior.

### Risks
- Inconsistent request hardening across endpoints.
- Partial validation/logging may expose sensitive response details.

### Recommendations
1. Standardize through a single hardened base client (timeouts, retries, auth headers, redaction).
2. Add request/response logging policy with PII redaction by default.
3. Validate TLS assumptions and disallow insecure transport in release builds.
4. Implement uniform error classification to prevent leaking internal details to UI.

---

## 4) Overlay / Accessibility / Automation Attack Surface (Android)

### Observations
- App includes overlay, accessibility, screen-reader, command-router, and automation-related components under Android Kotlin sources.

### Risks
- Elevated capabilities can be abused if intent routing, command execution, or permission gates are weak.
- Overlay + accessibility combos are sensitive and may be flagged by platform policies if over-permissioned.

### Recommendations
1. Enforce strict caller validation for exported components and intent entry points.
2. Gate high-risk commands behind explicit user action and runtime checks.
3. Add allow-listing/deny-listing for command execution paths.
4. Audit `AndroidManifest.xml` exported flags and permission declarations.
5. Add abuse-case tests for intent spoofing and unauthorized command triggering.

---

## 5) Logging, Telemetry, and Data Minimization

### Observations
- Analyzer output previously flagged direct `print` usage in active app files.
- Mixed logging style increases chance of sensitive data leaking into logs.

### Risks
- Tokens/user data may appear in plaintext logs.
- Inconsistent observability hinders incident response.

### Recommendations
1. Replace direct `print` usage with centralized logger wrappers.
2. Redact tokens, emails, user IDs, and request payloads by default.
3. Differentiate debug vs release logging behavior.
4. Add “no secrets in logs” lint/test checks in CI.

---

## 6) Dependency & Supply Chain Controls

### Observations
- Project uses Flutter/Dart and native platform dependencies.
- No explicit security policy automation is documented in this file.

### Risks
- Outdated dependencies can introduce known vulnerabilities.
- Transitive dependencies may change risk posture silently.

### Recommendations
1. Enable dependency vulnerability scanning in CI/CD.
2. Run scheduled updates with changelog review and security triage.
3. Pin critical dependency versions where appropriate.
4. Maintain SBOM output for release artifacts.

---

## 7) Repository Hygiene & Policy

### Observations
- Repository contains non-source artifacts/backups/log-like files.

### Risks
- Artifact files may accidentally include sensitive debugging information.
- Increases reviewer burden and obscures risky diffs.

### Recommendations
1. Add/expand `.gitignore` for logs, backups, archives, local analysis files.
2. Block commits of high-risk patterns (`*.pem`, `*.key`, `.env`, raw dumps).
3. Add pre-commit hooks for secret detection and large-file checks.

---

## 8) Priority Hardening Roadmap

### Immediate (0–2 days)
1. Secret scan repository and rotate any suspect credentials.
2. Remove obvious non-source artifacts from VCS.
3. Standardize logging and eliminate direct `print` for sensitive paths.

### Short Term (3–10 days)
1. Consolidate API client security behavior into one hardened layer.
2. Audit Android exported components/permissions for overlay-accessibility features.
3. Add auth/session integration tests and fail-closed token checks.

### Ongoing
1. Continuous dependency vulnerability scanning.
2. Quarterly mobile security review (intent abuse, overlay abuse, auth flows).
3. Security checklist required in PR template for high-risk changes.

---

## 9) Security Checklist for PR Reviews

Use this checklist when reviewing changes touching auth/network/overlay features:
- [ ] No secrets or credentials added to source, logs, or artifacts.
- [ ] Protected APIs fail closed without valid session/token.
- [ ] Logs are redacted and do not expose PII or tokens.
- [ ] New/changed Android components have least-privilege exported settings.
- [ ] Network calls use hardened client defaults.
- [ ] High-risk command paths require explicit user intent and authorization checks.

