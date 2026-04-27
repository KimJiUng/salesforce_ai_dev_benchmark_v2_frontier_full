# BENCH-SF-004 — Bulk-safe Open Pipeline Rollup

## 1. Problems with the original `OpportunityTriggerBad`
| # | Problem | Impact |
|---|---------|--------|
| P1 | SOQL **inside a `for` loop** over `accountIds`. | At 200-record bulk insert this is up to 200 SOQL → 100-query governor limit blown. |
| P2 | DML inside the loop (`update a` per Account). | Hits 150-DML limit and forces sequential row locks → `UNABLE_TO_LOCK_ROW`. |
| P3 | Re-reads the Account just to set one field, then writes it back. | Wasted SOQL + extra row locks. |
| P4 | Issues `update` even when value is unchanged. | Cascades unrelated triggers/flows; produces lock thrash. |
| P5 | No handler/service split — logic lives in the trigger itself. | Untestable in isolation, hard to reuse from batch / Flow. |
| P6 | Doesn't aggregate using `SUM()`; manually iterates Opportunities. | Loads every Opportunity row into heap; O(N) memory. |
| P7 | Handles `update` but does NOT consider that an Opportunity may have been **reparented** between Accounts → only one of the two Accounts is recalculated. | Reparented Opportunities leave both old and new Accounts inconsistent. |

## 2. Refactored files
- `OpportunityTrigger.trigger` — single entry point, all 4 contexts.
- `OpportunityTriggerHandler.cls` — extracts AccountIds (handles reparent + change detection).
- `OpenPipelineRollupService.cls` — one `AggregateResult` SOQL + skip-no-op + one DML.
- `OpportunityTriggerTest.cls` — bulk + reparent + delete/undelete + change-detection tests.

## 3. Limit-cost summary (constant per trigger invocation)
| Operation | SOQL | DML |
|-----------|------|-----|
| Aggregate `SUM(Amount) GROUP BY AccountId` | 1 | – |
| Read current `Open_Pipeline__c` to skip no-ops | 1 | – |
| `update` only Accounts whose value actually changed | – | 1 (or 0) |

Verified by `bulk_200_governorSafe` which asserts `Limits.getQueries()` and `Limits.getDmlStatements()` deltas stay tiny regardless of trigger size.

## 4. Notes
- `Database.update(allOrNone=false)` lets a single failing Account (validation rule, etc.) not roll back the whole trigger.
- `with sharing` keeps record-level access enforced.
- Skipping no-op writes (P4) materially cuts row-lock contention with the batch in HARD-SF-001.
