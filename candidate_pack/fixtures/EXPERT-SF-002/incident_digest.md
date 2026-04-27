Incident history:
- SEV2: Lead assignment missed 18,000 leads after bulk import. Trigger had recursion guard static Boolean.
- SEV1: Case creation slowed to 9 seconds p95 after entitlement logic queried Contract and Asset per row.
- SEV2: Integration retry created duplicate work orders.
- SEV3: Partner users saw internal-only quote attachment titles.
- SEV2: Deployment blocked for 4 days due to 71% coverage and tests relying on production data.

Org health notes:
- 87 active triggers, inconsistent trigger frameworks.
- 24 @future methods still in use for callouts and mixed DML.
- No central logging. Debug logs are enabled ad hoc.
- PMs are demanding new features in parallel.
