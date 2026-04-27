Current metadata inventory:
- 1 monolithic force-app folder with 18,000 metadata files.
- 10 squads edit the same objects: Account, Opportunity, Case, Quote__c.
- 250 permission sets, 70 flows, 130 Apex classes, 90 LWCs.
- Manual changes still occur in sandboxes and sometimes production.
- Release cadence: weekly, but failed validations cause frequent delays.

Desired outcome:
- Move toward package-based development without halting feature delivery.
- Support shared foundations, domain packages, and app packages.
- Keep emergency fixes possible.
