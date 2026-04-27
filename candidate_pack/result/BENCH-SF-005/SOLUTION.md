# BENCH-SF-005 — Account Contact Panel LWC

## Files
- `accountContactPanel/accountContactPanel.html` — markup with loading / empty / error states
- `accountContactPanel/accountContactPanel.js` — wires + create flow
- `accountContactPanel/accountContactPanel.js-meta.xml` — exposes on Account record page
- `AccountContactPanelController.cls` — Apex with sharing, USER_MODE, stripInaccessible
- `AccountContactPanelControllerTest.cls`
- `accountContactPanel/__tests__/accountContactPanel.test.js` + JSON fixtures

## wire vs imperative — choice & rationale
| Concern | Choice | Why |
|---------|--------|-----|
| Account header (Name, Industry) | `getRecord` UI API wire | Native FLS/CRUD enforcement, automatic refresh on record change, no Apex needed. |
| Contact list | `@AuraEnabled(cacheable=true)` Apex wire | Need to filter by `AccountId` and order — UI API child-rels not as flexible; Apex wire result is `refreshApex`-able after the create. |
| Create Contact | Imperative Apex (`createContact`) | Mutations cannot be cacheable; imperative is the correct pattern. After success we `refreshApex(this.contactsWire)` to reload the table without an extra round-trip to the user. |

## Apex security
- `with sharing` + `WITH USER_MODE` on the SELECT.
- `Security.stripInaccessible(AccessType.CREATABLE, ...)` on the insert path so fields the user can't set are quietly dropped instead of throwing.
- `insert as user` enforces sharing on DML.

## UX states
- `accountLoading` / `accountError` / `accountLoaded` for the header.
- `contactsLoading` / `contactsError` / `hasContacts` / `contactsLoaded` for the table; empty message vs. error message vs. data are all distinct branches.
- Create button is disabled while the imperative call is in flight (`creating`).

## Jest scenarios
1. Renders Account fields and Contact rows when both wires resolve.
2. Shows empty message when contacts list is `[]`.
3. Shows error UI when `getContacts` emits an error.
4. Calls `createContact` Apex on Save and triggers refresh.

## Assumptions
- `Account` is the host record page (declared in `targetConfigs`).
- A `Contact` Last Name validation is the org default (required).
- For Jest, `lightning/uiRecordApi` and Apex modules are auto-mocked by `@sa11/sfdx-lwc-jest` (or `@salesforce/sfdx-lwc-jest`).
