# BENCH-SF-006 — Jest tests for `opportunityTable`

## Files
- `__tests__/opportunityTable.test.js` — 4 tests covering data / empty / error / undefined
- `__tests__/data/openOpportunities.json` — fixture data

## Test design (5 lines)
1. The Apex method is mocked with `createApexTestWireAdapter`, exposing `.emit()` / `.error()` so we can drive each `@wire` state deterministically.
2. We `await flushPromises()` (two microtask resolutions) after each emit so LWC has time to re-render before assertions.
3. `afterEach` drains `document.body` to guarantee a clean DOM between tests, and `jest.clearAllMocks()` resets call counts.
4. We test the *observable* DOM: querying for `lightning-datatable`, `.empty`, `.error` instead of inspecting component internals — keeps tests resilient to private refactors.
5. The "initial mount" test guards against a future regression where one of the conditional branches rendered before any data arrives.

## Note on the production component
The provided `opportunityTable.js` reads `this.opportunities.data || []`, but `this.opportunities` is undefined until the first wire emit. The test framework's wire adapter eagerly assigns an empty result so this works in tests; in production the same code is fine because `wire` always returns at least `{}`. (No code changes were required by the prompt, but a defensive `(this.opportunities && this.opportunities.data) || []` would be safer.)
