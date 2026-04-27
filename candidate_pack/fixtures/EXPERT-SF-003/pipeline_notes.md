Current CI:
- Deploys full force-app to UAT, then production.
- Does not compute changed metadata dependencies.
- Runs all tests on every PR and often takes 4 hours.
- No destructive changes process.
- No package version pinning.
- Scratch orgs fail because org shape/features are undocumented.
