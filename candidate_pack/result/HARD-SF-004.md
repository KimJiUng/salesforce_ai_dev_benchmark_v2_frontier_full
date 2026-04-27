# HARD-SF-004 - Common LWC Grid Engine Strategy

## 1. Common vs. non-common decision

Do not build one universal grid that tries to solve every screen. Build a small grid platform with shared services and adapters, then keep specialized renderers per experience.

Commonize:

- Data loading contract.
- Save/validation contract.
- Error/loading/empty states.
- FLS-aware column metadata.
- Export policy.
- Keyboard/a11y helpers.
- Jest test harness.
- Cache invalidation and refresh strategy.

Do not commonize in v1:

- Merged legal clause rows.
- Rich text preview layout.
- PDF print layout.
- Bulk paste and undo/redo.
- Mobile infinite scroll for external objects.

## 2. Recommended architecture

Components:

- `c-grid-shell`: common toolbar, loading/error/empty, pagination, refresh, export button.
- `c-grid-datatable-adapter`: wrapper around `lightning-datatable` for normal tabular use cases.
- `c-grid-data-service`: Apex/LDS service facade returning rows, columns, permissions, and cache tokens.
- Screen-specific components:
  - `accountRiskGrid`
  - `renewalForecastGrid`
  - `contractClauseGrid`
  - `partnerOrderGrid`
  - `adminMappingGrid`

Data service response:

```apex
public class GridResponse {
    @AuraEnabled public List<GridColumn> columns;
    @AuraEnabled public List<Map<String, Object>> rows;
    @AuraEnabled public String nextPageToken;
    @AuraEnabled public List<GridMessage> messages;
}

public class GridColumn {
    @AuraEnabled public String fieldName;
    @AuraEnabled public String label;
    @AuraEnabled public String type;
    @AuraEnabled public Boolean editable;
    @AuraEnabled public Boolean exportable;
}
```

## 3. Minimal component API

```html
<c-grid-shell
    title="Renewal Forecast"
    data-provider={providerName}
    filters={filters}
    columns={columns}
    rows={rows}
    enable-export
    onrefresh={handleRefresh}
    onsave={handleSave}
    onloadmore={handleLoadMore}>
</c-grid-shell>
```

```js
// Screen component owns interaction details.
const columns = [
    { fieldName: 'accountName', label: 'Account', type: 'text' },
    { fieldName: 'renewalDate', label: 'Renewal Date', type: 'date' },
    { fieldName: 'risk', label: 'Risk', type: 'badge', editable: true }
];
```

Security rule: server returns only fields the user may read/export/edit. CSV export uses the same server-side column permission response; never export hidden FLS fields.

## 4. Test strategy

- Unit test `c-grid-shell` states: loading, empty, error, rows, save errors, keyboard navigation.
- Contract tests for each data provider: FLS filtering, SOQL shape, pagination, save validation.
- Accessibility tests: focus order, ARIA labels, keyboard activation.
- Export tests: hidden/FLS-denied fields are excluded.
- Screen-specific tests stay in each app component to prevent grid platform regressions from masking UX differences.

## 5. Six-week delivery plan

Week 1:

- Define grid contracts, FLS/export policy, and shared visual states.
- Pick two v1 screens: Renewal Forecast and Account Risk.

Week 2:

- Build `c-grid-shell` and Apex data service base classes.
- Add Jest harness and Storybook/scratch-org examples if available.

Week 3:

- Migrate Renewal Forecast inline edit and validation errors.
- Implement cache invalidation after save.

Week 4:

- Migrate Account Risk read-only grouped grid and export.
- Add keyboard navigation and empty/error consistency.

Week 5:

- Security/a11y/performance hardening.
- Document provider API and examples.

Week 6:

- Pilot with two screens, fix regressions, publish v2 roadmap.

V2:

- Partner Order high-latency infinite scroll and mobile tuning.
- Admin Mapping formula columns and bulk paste.

V3:

- Contract Clause specialized merged rows and PDF rendering.

## 6. Risks

- Over-abstracting UI behavior will slow all teams. Keep the shared layer intentionally small.
- `lightning-datatable` cannot handle merged rows; force-fitting legal clause UI into it will create bugs.
- Export can become a security defect unless server-side FLS controls the export shape.
- External object latency requires screen-specific caching and pagination choices.
