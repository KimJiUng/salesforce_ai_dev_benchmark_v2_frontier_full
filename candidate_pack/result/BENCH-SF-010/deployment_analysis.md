# BENCH-SF-010 배포 실패 분석 및 복구 계획

## 1. Root Cause 그룹화 및 연쇄 결과 분류

| 분류 | 에러 내용 | 원인 구분 | 상세 원인 |
| --- | --- | --- | --- |
| **Object/Field** | `Cannot update a field to be required...` (Invoice__c.object-meta.xml) | **1차 원인** | 대상 Org의 기존 데이터 중 빈 값이 있는 필드를 Required로 변경하려 함 |
| **Object/Field** | `No such column 'Billing_Email__c' on entity 'Account'` | **1차 원인** | `Account.Billing_Email__c` 필드가 package.xml에 누락되었거나 대상 Org에 없음 |
| **Object/Field** | `Picklist value: Enterprise not found` (RecordType) | **1차 원인** | Picklist Value `Enterprise`가 대상 Org에 없거나 배포 패키지에 포함되지 않음 |
| **Test** | `Methods defined as TestMethod do not support Web service callouts` | **1차 원인** | 테스트 코드에서 `HttpCalloutMock`을 사용하지 않고 실제 Callout을 시도함 |
| **Test** | `System.AssertException: Assertion Failed...` | **1차 원인** | 테스트 데이터 세팅 부족 또는 비즈니스 로직 버그로 인한 Assertion 실패 |
| **Test** | `Org Wide Coverage: 72%` | **1차 원인** | Production 배포 최소 기준인 75% 미달 |
| **연쇄 결과** | `Invalid type: Invoice__c` (InvoiceControllerTest) | 연쇄 결과 | Invoice__c 객체 배포가 실패하여 발생한 파생 에러 |
| **연쇄 결과** | `no CustomField named Invoice__c.Billing_Email__c found` (Layout) | 연쇄 결과 | Invoice__c 배포 실패 또는 해당 커스텀 필드 누락으로 인한 레이아웃 참조 에러 |
| **연쇄 결과** | `Dependent class is invalid...: InvoiceController` (Trigger) | 연쇄 결과 | Controller 컴파일 실패(Account 필드 누락 등)로 인한 트리거 컴파일 실패 |

## 2. 수정 우선순위
1. **Metadata 누락 해결 (package.xml 수정)**: `Account.Billing_Email__c`, Picklist Value `Enterprise`, 커스텀 필드들을 패키지에 명시적으로 추가.
2. **필드 Required 설정 롤백 또는 데이터 마이그레이션**: 에러가 발생한 필드의 Required 속성을 잠시 해제(false)하고 배포하거나, 대상 Org의 기존 데이터에 임시 값을 채우는 Data Loader 작업 선행.
3. **Callout 테스트 코드 수정**: `Test.setMock(HttpCalloutMock.class, ...)` 적용.
4. **로직/Assertion 테스트 수정**: `InvoiceControllerTest` 내의 Assertion 조건과 데이터 셋업 수정.
5. **Coverage 확보 보완**: 위 테스트 픽스 외에 누락된 클래스의 테스트 코드를 작성하여 75% 이상(가급적 85% 이상 권장) 확보.

## 3. 재배포 전 체크리스트
- [ ] `Account.Billing_Email__c` 및 누락된 필드가 package.xml (또는 Git 브랜치)에 있는지 확인.
- [ ] 대상 Org의 기존 데이터 중 Required로 만들 필드에 null 값이 없는지 확인/업데이트 완료 여부.
- [ ] `Enterprise` Picklist 값이 Standard Value Set 또는 Custom Field Value Set에 포함되어 있는지 확인.
- [ ] 테스트 코드에서 실제 Callout 코드를 Mock으로 전환했는지 확인.
- [ ] 로컬 또는 Sandbox Validation에서 RunLocalTests 결과 75% 이상 커버리지 확인.

## 4. Callout 및 테스트 커버리지 해결 계획
- **Callout**: `InvoiceControllerTest`에서 `Test.setMock`을 구현하여 가상의 JSON Response를 반환하도록 합니다.
- **Coverage**: 현재 72%인 커버리지는 실패하는 테스트(Callout 에러, Assert 에러)가 픽스되어 패스하면 일부 상승할 수 있습니다. 픽스 후 다시 계산해보고, 그래도 75% 미만이라면 유틸리티나 헬퍼 클래스, 에러 분기 등에 대한 테스트를 추가 작성합니다.
