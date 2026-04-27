# EXPERT-SF-003 - Multi-Team Packaging and CI/CD Strategy

## 1. Current problem analysis

- One 18,000-file `force-app` folder creates broad blast radius and unclear ownership.
- Ten squads edit the same core objects without package boundaries.
- Manual sandbox/production changes break source of truth.
- Full deploys to UAT/production are slow and hide dependency errors until late.
- All tests run on every PR, taking about 4 hours.
- Scratch orgs fail because org shape, features, and settings are undocumented.
- No destructive changes or rollback process exists.

## 2. Package boundary proposal

Start with transitional package boundaries before forcing every team into strict unlocked packages.

Packages:

- `foundation`: shared schema, global value sets, permission set groups, trigger framework, logging, integration framework.
- `sales-domain`: Opportunity, Quote, CPQ-adjacent Apex/Flow/LWC.
- `service-domain`: Case, Entitlement, WorkOrder/Asset service logic.
- `partner-experience`: Experience Cloud LWCs, partner controllers, guest/partner permission sets.
- `billing-integration`: ERP sync objects, outbox/inbox workers, Named Credential references, subscription billing integration logic.
- `apps`: page layouts, flexipages, app wiring, orchestration metadata that is intentionally org-dependent.

Selection criteria:

- Use unlocked packages for stable domain ownership.
- Use org-dependent unlocked packages while extracting from legacy metadata that depends on existing org shape.
- Keep shared foundation small and slow-moving.
- Keep object fields that multiple teams use in foundation only when they are truly shared; domain-specific fields belong to domain packages.

## 3. Package dependency graph

```text
foundation
  -> sales-domain
  -> service-domain
  -> billing-integration
  -> partner-experience

sales-domain -> billing-integration
service-domain -> partner-experience
apps -> sales-domain, service-domain, partner-experience, billing-integration
```

## 4. Improved `sfdx-project.json`

```json
{
  "packageDirectories": [
    {
      "path": "force-app/foundation",
      "package": "foundation",
      "versionName": "ver 1.0",
      "versionNumber": "1.0.0.NEXT",
      "default": true
    },
    {
      "path": "force-app/sales-domain",
      "package": "sales-domain",
      "versionName": "ver 1.0",
      "versionNumber": "1.0.0.NEXT",
      "dependencies": [
        { "package": "foundation", "versionNumber": "1.0.0.LATEST" }
      ]
    },
    {
      "path": "force-app/service-domain",
      "package": "service-domain",
      "versionName": "ver 1.0",
      "versionNumber": "1.0.0.NEXT",
      "dependencies": [
        { "package": "foundation", "versionNumber": "1.0.0.LATEST" }
      ]
    },
    {
      "path": "force-app/billing-integration",
      "package": "billing-integration",
      "versionName": "ver 1.0",
      "versionNumber": "1.0.0.NEXT",
      "dependencies": [
        { "package": "foundation", "versionNumber": "1.0.0.LATEST" },
        { "package": "sales-domain", "versionNumber": "1.0.0.LATEST" }
      ]
    },
    {
      "path": "force-app/partner-experience",
      "package": "partner-experience",
      "versionName": "ver 1.0",
      "versionNumber": "1.0.0.NEXT",
      "dependencies": [
        { "package": "foundation", "versionNumber": "1.0.0.LATEST" },
        { "package": "service-domain", "versionNumber": "1.0.0.LATEST" }
      ]
    },
    {
      "path": "force-app/apps",
      "package": "apps",
      "versionName": "ver 1.0",
      "versionNumber": "1.0.0.NEXT",
      "dependencies": [
        { "package": "sales-domain", "versionNumber": "1.0.0.LATEST" },
        { "package": "service-domain", "versionNumber": "1.0.0.LATEST" },
        { "package": "partner-experience", "versionNumber": "1.0.0.LATEST" },
        { "package": "billing-integration", "versionNumber": "1.0.0.LATEST" }
      ]
    }
  ],
  "namespace": "",
  "sourceApiVersion": "61.0"
}
```

## 5. CI/CD pipeline design

PR validation:

- Detect changed package directories and dependency graph.
- Run static analysis and formatting on changed packages.
- Create scratch org using documented org shape for isolated packages where possible.
- For org-dependent packages, validate against an integration sandbox.
- Run targeted tests mapped by changed Apex/classes/metadata, plus required smoke suite.
- Run all tests nightly and before release branch cut.

Test selection:

- Apex class changed: run matching test classes and impacted domain smoke tests.
- Object/field changed: run all tests in packages depending on that object.
- Flow changed: run flow-specific Apex tests and UI smoke where applicable.
- Permission set/security changed: run Experience Cloud and FLS tests.

Deployment:

- Promote package versions through dev integration -> UAT -> production.
- Pin package versions in release manifest.
- Destructive changes require explicit pre/post deployment scripts and rollback notes.
- Feature flags/custom metadata control activation.

Rollback:

- Package version rollback where metadata supports it.
- Feature flag disable for risky automation.
- Integration outbox pause switch for external systems.
- Data migration rollback scripts where destructive data changes are involved.

## 6. Rollout roadmap and governance

Phase 0:

- Stop manual production changes; enable source tracking/audit.
- Document org shape/features.
- Move metadata into proposed folders without packaging enforcement.

Phase 1:

- Create foundation package and CI dependency graph.
- Move logging, trigger framework, shared permission sets.

Phase 2:

- Extract one domain package at a time, starting with the least coupled domain.
- Use org-dependent packages for legacy dependencies.

Phase 3:

- Enforce package ownership and version promotion.
- Reduce org-dependent packages as dependencies are untangled.

Governance:

- Each package has an owning squad and reviewer group.
- Shared objects require cross-squad design review.
- Emergency fixes use a hotfix branch and still produce a package version or tracked source deployment.
