# BENCH-SF-002 — Safe Contact Search Controller

## 1. Vulnerabilities in `ContactSearchControllerUnsafe`

| # | Issue | Risk |
|---|-------|------|
| V1 | `searchTerm` is concatenated into the SOQL string with no escaping. | SOQL injection: `' OR Name LIKE '%` widens the result set; nested SOQL or sub-queries possible. |
| V2 | `sortBy` is concatenated unchecked. | An attacker can append SOQL clauses (`Id LIMIT 1 FOR UPDATE`) or call sub-queries; even with `escapeSingleQuotes` an attacker can still inject column names like `(SELECT Id FROM ...)`. |
| V3 | Returns the full `List<Contact>` SObject incl. Phone — no FLS / object access check. | Field exposed to users without permission; CRUD/FLS not enforced. |
| V4 | No `with sharing` keyword. | Inherited sharing risk; in some calling contexts it would run as `without sharing`. |
| V5 | No `LIMIT` cap that the caller cannot remove (it's there but a malicious sortBy could shadow it via comment-injection in older API versions). | Over-fetching, governor risk. |
| V6 | Wildcards (`%`, `_`) inside `searchTerm` are not escaped, so user input can broaden the LIKE. | Information disclosure. |

## 2. Fixed Apex
See `ContactSearchController.cls`. Key changes:

- `with sharing` + `WITH USER_MODE` (and `Database.queryWithBinds(..., AccessLevel.USER_MODE)`) → record sharing **and** CRUD/FLS are enforced server-side.
- `searchTerm` is bound (`:likeTerm`), never concatenated.
- `sortBy` resolved through an allow-list `Map<String,String>`; unknown values fall back to `LastName` instead of throwing (better UX, still safe).
- Wildcards escaped (`%`, `_`, `\`).
- `MAX_TERM = 80` and `MAX_ROWS = 50` caps stop pathological inputs.
- DTO projection (`ContactDTO`) avoids leaking the full SObject and gives the LWC a stable contract.
- All exceptions are wrapped into `AuraHandledException` with stable, non-leaky messages.

## 3. Test Code
See `ContactSearchControllerTest.cls`. Covers:

- happy path,
- blank term (matches all, capped),
- unknown / hostile `sortBy` (falls back to default — proves attacker control of column name is denied),
- literal `%` is escaped,
- single-quote / `OR` injection attempt returns no rows.

## 4. Malicious-input examples & why they're safe

**Example A — column-name injection on `sortBy`**

Input:
```
sortBy = "Name; DELETE FROM Contact; --"
```
Why safe:
`resolveSort(...)` upper-cases and looks the value up in `ALLOWED_SORTS`. Anything not in the map becomes `LastName`. The string never enters the query.

**Example B — clause injection on `searchTerm`**

Input:
```
searchTerm = "x') OR (Name LIKE '%"
```
Why safe:
`searchTerm` is **bound** with `Database.queryWithBinds(..., {'likeTerm' => likeTerm})`. Bind variables are interpreted as data, never as SOQL syntax, so the closing apostrophe and `OR` simply become part of the LIKE pattern that matches nothing.

In addition, `WITH USER_MODE` means the query honors object/field permissions: even if injection somehow escaped, the user couldn't read fields they aren't entitled to.

## 5. Notes
- `cacheable=true` is preserved; LWC `wire` consumers benefit from client cache.
- Returning a DTO instead of the SObject also means we don't accidentally leak fields newly added to `Contact` later.
