# HARD-SF-005 배포 실패 RCA 및 수정 계획

## 1. 실패 원인 분류표
| # | 오류 내용 | 원인 분류 | 상세 원인 분석 |
| --- | --- | --- | --- |
| 1 | `MIXED_DML_OPERATION` | Test Data Isolation | `UserProvisioningTest`에서 User/PermissionSetAssignment(Setup 객체)와 Account(Non-setup 객체)를 동일한 컨텍스트에서 DML 처리함. |
| 2 | `FIELD_CUSTOM_VALIDATION_EXCEPTION` | Metadata Target 차이 | 타겟 Org(프로덕션)에 Validation Rule이 활성화되어 있으나, `Lead.Partner_Region__c` 픽리스트에 'APAC-Partner' 값이 누락됨. |
| 3 | `DUPLICATE_VALUE` | Test Isolation/Concurrency | `OpportunityRenewalBatchTest`에서 `External_Id__c = 'TEST-001'`를 모든 메서드에서 하드코딩하여 병렬 테스트 시 중복 에러 발생. |
| 4 | `QueryException` | Test Data | `QuotePdfControllerTest`가 대상 Org에 실제로 존재하는 `ContentVersion` 템플릿을 쿼리하려 했으나 `SeeAllData=false` 규칙으로 인해 조회 실패. |
| 5 | `AssertException` (Expected 1000, Actual 0) | Async Timing | `AccountTriggerTest`에서 비동기 Rollup Batch 실행을 보장하는 `Test.stopTest()` 누락. |

## 2. 수정 우선순위
1. **Metadata 픽스**: 타겟 Org의 `Partner_Region__c` 픽리스트 값 추가.
2. **Test 데이터 및 Assertion 수정**: `QuotePdfControllerTest` 내 템플릿 파일 생성, `OpportunityRenewalBatchTest` 유니크 ID 사용, `AccountTriggerTest` 비동기 타이밍 보장.
3. **Mixed DML 분리**: `UserProvisioningTest`에 `System.runAs` 적용.

## 3. 주요 Test Patch 예시
**UserProvisioningTest.cls**:
```apex
Account a = new Account(Name='Test'); insert a;
System.runAs(new User(Id = UserInfo.getUserId())) {
    User u = new User(...); insert u;
    PermissionSetAssignment psa = new PermissionSetAssignment(...); insert psa;
}
```

**AccountTriggerTest.cls**:
```apex
Test.startTest();
insert opp;
Test.stopTest(); // 비동기 작업 강제 완료
System.assertEquals(1000.00, [SELECT Open_Pipeline__c FROM Account LIMIT 1].Open_Pipeline__c);
```
