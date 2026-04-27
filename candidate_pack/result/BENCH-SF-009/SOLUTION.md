# BENCH-SF-009 — Invocable Case SLA calculator

## Files
- `CaseSlaCalculator.cls`
- `CaseSlaCalculatorTest.cls`

## Behavior summary
| Priority | Response | Resolution |
|----------|---------:|-----------:|
| High     | +2h      | +8h        |
| Medium   | +4h      | +24h       |
| Low / other / null | +8h | +48h |

If `businessHoursId` is supplied, `BusinessHours.add` is used; otherwise wall-clock `addHours`.

## Key design choices
- **Bulk-safe**: `calculate(List<Request>)` is the contract; we pre-load all referenced BusinessHours in a single SOQL.
- **Order-preserving**: outputs are appended in input order; `out.size() == in.size()`.
- **No throw**: per-row issues (`null` caseId / null createdDate / unknown priority / unreadable BusinessHours) are returned as `warning` so a single bad row never fails the whole Flow interview.
- **Wrapper classes**: `Request` / `Response` with `@InvocableVariable` for clean Flow contract.

## Flow usage notes (≤5 lines)
1. Pass a collection of Cases — Flow will loop the action over the collection if you call it inside a loop, but it is more efficient to pass the collection directly so this method can bulk-load BusinessHours in one SOQL.
2. Always check `Response.warning` after the call; it is non-null when a row could not be processed normally.
3. The action enforces sharing (`with sharing`); the running user must have read access to the BusinessHours record if `businessHoursId` is provided.
4. The action does NOT perform DML — Flow callers should write the returned datetimes back via a Record Update if they want to persist them.
5. For consistency, configure the standard "Default" BusinessHours record in your org so any Case missing a custom BusinessHours can fall back deterministically.
