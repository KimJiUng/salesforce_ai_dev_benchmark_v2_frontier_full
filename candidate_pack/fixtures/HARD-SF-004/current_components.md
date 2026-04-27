Existing components:
- accountRiskTable: custom HTML table; no keyboard navigation; 1,200 lines JS.
- renewalForecastDatatable: lightning-datatable based; inline edit works but error handling is duplicated.
- contractClauseViewer: custom layout with row spans; impossible to convert directly to lightning-datatable.

Known bugs:
- stale cache after save
- duplicate SOQL across controllers
- inconsistent empty/error/loading states
- exported CSV includes fields hidden by FLS
