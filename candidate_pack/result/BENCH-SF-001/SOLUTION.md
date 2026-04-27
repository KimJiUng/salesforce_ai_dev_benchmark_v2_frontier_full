# BENCH-SF-001 — Case Escalation Trigger

## Files
- `CaseTrigger.trigger` — thin dispatcher only
- `CaseTriggerHandler.cls` — filtering / qualification logic
- `EscalationService.cls` — side-effect (Account update + Task insert), bulk-safe
- `CaseTriggerHandlerTest.cls` — insert / update-transition / no-fire / bulk

## Assumptions
- `Account.Last_Escalated_Case_Date__c` exists as `Date`.
- `Status`, `Priority` use the standard picklists; values `Escalated` / `High` are valid.
- Org allows `Database.update(allOrNone=false)` so a single failing Account does not roll back the entire trigger; in production these failures would be sent to a logging framework.

## Design notes (5 lines)
1. Trigger is a one-liner; all logic lives in handler/service so it is independently unit-testable and re-usable from Flow / batch.
2. Update-transition condition compares against `oldMap.Status`, so re-saves on an already-escalated Case do NOT spawn duplicate Tasks.
3. Account updates are deduplicated via a `Set<Id>` and issued as a single DML (`new Account(Id=..., field=...)`) so we never read-then-write.
4. Tasks are built in a list and inserted once; total cost stays at O(1) SOQL/2 DML regardless of trigger size — safe for the 200-record bulk case.
5. `with sharing` on handler/service preserves record-level access; the trigger itself runs in system mode but its side effects respect the running user's sharing.
