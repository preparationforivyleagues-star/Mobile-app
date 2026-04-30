# Scalability / Maintainability Duplication Audit

## Context
This note documents the duplication and probable dead-code concerns reported in earlier discussion:
- duplicate files
- repeated code blocks across files
- files that appear unused or stale

The findings below are based on a quick static repository review (file inventory + import-path checks + direct file comparisons), not runtime reachability analysis.

## High-Confidence Duplicates

### 1) Exact duplicate controller implementation in two locations
- `lib/controllers/home_controller.dart`
- `lib/services/home_controller.dart`

Both files currently contain the same `HomeState`, `HomeController`, providers, polling logic, and method bodies (line-for-line duplication).

**Risk**
- Future bug fixes can land in one copy and be missed in the other.
- Imports can drift, causing inconsistent behavior depending on which path is used.
- Raises onboarding and maintenance cost.

**Recommendation**
- Keep a single canonical location (prefer `controllers/` for controller code).
- Remove the duplicate or replace one with a re-export shim during migration.

---

## Overlapping / Parallel UI Implementations

### 2) Two `AppDrawer` implementations with overlapping purpose
- `lib/core/widgets/app_drawer.dart`
- `lib/widgets/drawer_widgets/app_drawer.dart`

These are not exact clones, but they represent two separate drawer implementations with overlapping responsibilities and divergent styles.

**Risk**
- Fragmented UI behavior and inconsistent design tokens.
- Higher regression surface for menu/UX changes.

**Recommendation**
- Consolidate into one component hierarchy (`core/widgets` + feature-specific composition).
- Deprecate one path and migrate all callsites.

---

## Stale / Backup / Non-source Artifacts in Repo Root

### 3) Backup and analysis artifacts committed alongside source
Examples:
- `lib/main.dart.orig`
- `lib.zip`
- `analysis_output.txt`
- `final_analysis.txt`
- `final_analysis_utf8.txt`
- `build_log.txt`
- `path/to/file` (suspicious placeholder path)

**Risk**
- Noise in repository and PR diffs.
- Confusion over source of truth.
- Potential accidental dependency on stale files.

**Recommendation**
- Move diagnostics to an ephemeral artifacts folder or CI artifacts storage.
- Remove backups from VCS and enforce via `.gitignore`.

---

## Codebase Structure Signals of Duplication Pressure

### 4) Mixed architectural folders for similar concerns
The project contains several parallel organization styles:
- `lib/core/*`
- `lib/services/*`
- `lib/controllers/*`
- `lib/providers/*`
- `lib/widgets/*`
- `lib/features/*`

This can be valid, but in this repository it already correlates with duplicated responsibilities (e.g., home controller copy, duplicate drawer concepts).

**Risk**
- Feature logic spread across layers without strict boundaries.
- Increased chance of re-implementing the same functionality.

**Recommendation**
- Decide one primary architecture pattern (feature-first or layered) and document placement rules.
- Add lint/review checklist: “new logic must reuse existing feature/service unless justified.”

---

## Suggested Cleanup Plan (phased)

### Phase 1 (safe, low-risk)
1. Remove non-source artifacts from VCS (`*.orig`, analysis logs, zip backups).
2. Keep only one `home_controller.dart` implementation.
3. Add short `CONTRIBUTING` section on folder responsibilities.

### Phase 2 (moderate)
1. Consolidate `AppDrawer` into one canonical component.
2. Standardize theme/token usage via `core/theme/*`.
3. Add static checks for unused imports/files in CI.

### Phase 3 (ongoing)
1. Run regular dead-code scans.
2. Track duplication hotspots per feature.
3. Enforce migration policy before introducing parallel implementations.

---

## Quick Wins for Immediate Impact
- Delete obvious stale artifacts from repo root.
- De-duplicate `HomeController` now (highest confidence duplicate).
- Create a single “UI shared components” map to prevent parallel widget implementations.

