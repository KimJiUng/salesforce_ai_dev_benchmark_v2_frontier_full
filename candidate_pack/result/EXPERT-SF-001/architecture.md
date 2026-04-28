# Architecture Decision Record: Enterprise Quote-to-Cash

## 1. Responsibility Boundaries
* **Salesforce (System of Engagement)**: Account (CRM), Opportunity (Pipeline), Quote (Pricing), Contract/Subscription (Entitlements, Active terms), Case (Service).
* **ERP (System of Record)**: Invoices, Payments, Tax Calculation, Revenue Recognition, Historical Usage Data.

## 2. Core Data Model & Integration Pattern
* **30M Invoices & 90M Usage Events (LDV / Data Residency)**:
  * **설계**: Salesforce 내 물리적 레코드로 저장하지 않고, **Salesforce Connect (OData)**를 통해 External Object로 연동하여 실시간 조회만 제공합니다. 이를 통해 LDV 문제와 EU/APAC 데이터 레지던시 제약을 모두 해결합니다.
* **Active Subscriptions & Contracts**:
  * **설계**: Salesforce 물리적 객체(`Contract`, `Subscription__c`)로 동기화하여 Service팀이 Case Trigger 내에서 즉각적인 Entitlement 체크가 가능하도록 합니다.
* **Integration Pattern**:
  * MuleSoft/Boomi 등 미들웨어를 사용하여 ERP와 Salesforce 간 API 연동.
  * 멱등성 보장을 위해 ERP와 Salesforce 상호 간 **External Id**(`ERP_Reference__c`)를 통한 Upsert 처리.

## 3. Sharing Model & Security
* **Internal Users (Sales/Service)**: Account OWD는 Private. Territory Management 2.0을 도입하여 800명의 영업/서비스 담당자의 Account 및 Opportunity 공유를 자동화합니다.
* **Partner Community**: 
  * Partner Community License (또는 Customer Community Plus) 기반.
  * Account, Quote, Asset, Case 객체에 대해 **Sharing Sets** (또는 Apex Managed Sharing)를 사용하여 자신들이 관련된 파트너 Account 하위의 데이터만 조회/수정할 수 있도록 격리합니다.

## 4. LDV Strategy & Async/Locking
* **Account Rollup (ARR, Open Pipeline 등)**:
  * 실시간 Rollup Summary 필드는 Account 및 Contract 레코드 락(Row Lock)을 유발합니다 (이전 파일럿 실패 원인).
  * **해결책**: Open Pipeline 같은 내부 데이터는 **Queueable / Batch Apex**를 사용하여 비동기 집계. ARR 및 Unpaid Invoices 같은 재무 데이터는 ERP에서 야간 배치(Batch) 혹은 Event-Driven 방식으로 계산된 최종 값만 Account 필드로 Push합니다.

## 5. Phase 1/2/3 Delivery Roadmap
* **Phase 1 (6개월)**: 핵심 영업 프로세스 오픈. Lead -> Oppty -> Quote. ERP 연동은 단방향(Account 생성) 적용.
* **Phase 2**: Service 연동 및 Entitlement 체계 오픈. Salesforce Connect를 통한 Invoice/Usage 조회 오픈.
* **Phase 3**: Partner Community 오픈. 완전한 양방향 Quote-to-Cash 자동화 및 비동기 Rollup 고도화.

## 6. Anti-patterns to Avoid (리스크)
* **Trigger 내 동기 Callout 및 실시간 집계 연산**: Row Lock 발생 및 Governor Limit 초과. 반드시 비동기/이벤트 기반 설계 도입.
* **ERP 데이터 전면 복제**: 30M Invoice를 Salesforce로 이관하면 스토리지 비용 및 성능 저하 유발. External Object 필수.
