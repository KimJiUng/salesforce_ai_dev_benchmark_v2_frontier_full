# Legacy Org Stabilization Plan

## 1. Incident RCA 및 Hotfix 패치 방향 (2주 이내)

### SEV2: Lead assignment missed 18,000 leads (Snippet A)
* **RCA**: Static Boolean을 이용한 재귀 방지 로직(`hasRun = true`)이 Chunk(200건) 단위로 들어오는 Bulk Import의 첫 번째 청크만 처리하고 나머지 17,800건을 무시하게 만들었습니다.
* **Hotfix Patch**: Static Boolean 대신 `Set<Id> processedLeadIds = new Set<Id>()`를 사용하여 처리된 레코드의 Id만 체크하도록 변경합니다.
```apex
public class LeadTriggerGuard { public static Set<Id> processedIds = new Set<Id>(); }
// Trigger 내부에서
for (Lead l : Trigger.new) {
    if (!LeadTriggerGuard.processedIds.contains(l.Id)) {
        // 처리 로직
        LeadTriggerGuard.processedIds.add(l.Id);
    }
}
```

### SEV1: Case creation slowed to 9s (Snippet B)
* **RCA**: Trigger의 For Loop 내부에서 SOQL 쿼리를 수행하여 DML 병목과 CPU Time 초과를 유발했습니다.
* **Hotfix Patch**: Loop 외부에서 `Map<Id, List<Contract>>` 형태로 데이터를 수집하도록 Bulkify 패턴 적용.

### SEV2: Integration retry created duplicate work orders (Snippet C)
* **RCA**: `@future` 메서드는 실패 시 자동 재시도가 불가능하며, Idempotency Key도 없어서 중복 DML이 발생했습니다.
* **Hotfix Patch**: `@future`를 `Queueable`로 전환하고, HTTP Header에 WorkOrderId를 Idempotency-Key로 설정하며, 에러 시 Custom Object에 로깅.

### SEV3: Partner users saw internal-only quote attachments
* **RCA**: ContentDocumentLink 생성 시 Visibility 설정 누락으로 외부 사용자에게 노출됨.
* **Hotfix Patch**: 파일을 첨부할 때 `ContentDocumentLink.Visibility = 'InternalUsers'`로 명시적 설정.

### SEV2: Deployment blocked (Coverage 71%)
* **RCA**: 기존 테스트 클래스들이 SeeAllData=true이거나 Prod 데이터에 의존하여 Sandbox Validation 시 실패.
* **Hotfix Patch**: 즉각적인 배포를 위해 필수 Trigger의 테스트에 더미 데이터를 넣고, `@isTest(SeeAllData=false)` 기반 테스트 코드를 일부 추가해 커버리지 75% 이상 달성.

## 2. 30 / 60 / 90 일 장기 개선 로드맵

### 30 Days (기반 다지기 및 모니터링)
* **Trigger Framework 도입**: 87개의 개별 Trigger를 Object당 1개의 Trigger + Handler 패턴으로 리팩터링 시작.
* **Test Data Factory 구축**: 프로덕션 데이터 의존성 제거를 위한 공통 테스트 데이터 생성 클래스 배포.
* **Observability (로깅)**: `Error_Log__c` 객체 및 Platform Event 기반의 에러 로깅 프레임워크 전역 배포.

### 60 Days (비동기 표준화 및 최적화)
* **Async 아키텍처 전환**: 남은 24개의 `@future` 메서드를 모니터링 가능한 `Queueable` 및 `Batch Apex`로 100% 전환.
* **통합 계층 멱등성 보장**: 모든 외부 통신(Outbound)에 Idempotency Key 추가.

### 90 Days (품질 게이트 적용 및 지속 가능성 확보)
* **Security & Sharing Review**: 모든 Apex 클래스에 `with sharing`, `inherited sharing`, `WITH USER_MODE` 적용 확인.
* **CI/CD Quality Gate**: PR Merge 조건으로 Code Coverage 85% 이상 강제화. PM과 협의하여 기술 부채 탕감 스프린트를 정규화.
