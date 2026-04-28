# HARD-SF-004 LWC Grid Engine 공통화 및 설계 전략

## 1. 공통화/비공통화 판단표
| 기능 / 화면 | 공통화 대상 (Foundation) | 개별 구현 대상 (Domain/App) | 판단 근거 (과추상화 방지) |
| --- | --- | --- | --- |
| **데이터 페칭 및 캐싱** | ✅ LDS(Wire), 공통 Apex Utility | ❌ 화면별 커스텀 필드 지정 | 모든 표가 데이터를 가져오는 패턴은 유사하나, 요구 필드는 각각 다름. |
| **정렬/필터/페이징 UI** | ✅ LWC 기본 `lightning-datatable` 활용 | ❌ 외부 객체 무한 스크롤(#4) | 대부분의 경우 표준 LWC를 사용하여 유지보수 최소화. 예외적 UX만 분리. |
| **단순 인라인 편집** | ✅ 표준 `lightning-datatable` 기능 | ❌ 종속 픽리스트/복잡한 에러(#2) | 종속 픽리스트 등 복잡한 에디터는 표준 LWC 한계가 있으므로 커스텀 셀 적용. |
| **렌더링 레이아웃** | ❌ 공통화 불가 | ✅ 계층형/병합형 표(#1, #3) | 병합(rowspan)이나 트리 렌더링은 `lightning-datatable` 지원 외곽이므로 커스텀 렌더러 필요. |

## 2. 추천 Architecture
하나의 거대한 "Universal Grid Engine"을 만드는 것은 **안티패턴(God Component)**입니다. 대신, **Grid Foundation Framework**를 구축합니다.
- Base Component: 데이터 조회, 에러 핸들링, 로딩 상태 관리 등 논리적 공통 요소를 담당하는 Headless LWC 또는 공통 Utility JS.
- Standard Grid: `lightning-datatable`을 확장하여 공통 CSS/Export 기능만 래핑한 컴포넌트 (#2, #5 적용).
- Custom Renderers: 표준이 불가능한 화면(#1, #3, #4)은 Base Component를 상속받아 화면용 Custom Table 태그로 구현.

## 3. 최소 Component API 스켈레톤 (Standard Grid)
```javascript
export default class BaseDatatable extends LightningElement {
    @api keyField = 'Id';
    @api columns = [];
    @api recordData = [];
    @api isLoading = false;
    
    // 공통화: CSV Export 기능 등
    @api exportToCsv() { /* ... */ }
}
```

## 4. 6주 Delivery Plan 및 리스크
* **Phase 1 (Week 1-3)**: Base JS Data Utility 개발 및 단순 Grid(#2 Renewal, #5 Admin Mapping) 적용. 기존 중복 에러 핸들링 제거.
* **Phase 2 (Week 4-6)**: 복합 UX Grid(#1 Risk, #3 Contract) 개발 시작.
* **리스크**: UX 디자이너가 표준 컴포넌트의 한계를 인지하지 못하고 무리한 디자인을 요구할 경우 기간 내 불가. PM/UX와 "표준 룩앤필 사용 시 개발 기간 단축"에 대한 트레이드오프 합의 필수.
