# HARD-SF-008 Case SLA Invocable Action Bulkification

## 1. 문제 분석
기존 `CaseSlaAction_Bad`의 문제점:
1. `requests[0]`만 참조하여 벌크 처리를 하지 않습니다. Flow가 200건의 인터뷰를 한 번에 전달하면 첫 번째 레코드만 처리되고 나머지는 예외가 발생합니다.
2. For 루프 내부(또는 단일 건 처리 방식)에서 SOQL 쿼리를 하므로 대량 호출 시 비효율적입니다.
3. Flow Invocable Action의 절대 룰인 **"입력 리스트와 반환 리스트의 크기 및 순서가 정확히 1:1 일치해야 함"**을 위반합니다.

## 2. 해결 방안
* **Bulk SOQL**: 전달된 전체 `caseId`를 수집하여 단 한 번의 SOQL로 200건을 묶어서 조회하고, Map으로 저장합니다.
* **Return Order Preservation**: `requests` 루프를 돌면서 결과를 만들어, 입력과 정확히 1:1 매핑되는 순서를 가진 `List<Response>`를 반환합니다.
* **에러 제어**: 잘못된 `caseId`나 허용되지 않은 `priorityOverride` 값이 들어오더라도 전체 트랜잭션을 터뜨리지 않고, 해당 응답의 `error` 필드에 내용을 기록하여 반환함으로써 Flow 설계자가 개별 건별로 에러 처리를 할 수 있게 합니다.

## 3. 핵심 Apex 코드
```apex
public class CaseSlaAction {
    public class Request {
        @InvocableVariable(required=true) public Id caseId;
        @InvocableVariable public String priorityOverride;
    }
    public class Response {
        @InvocableVariable public Id caseId;
        @InvocableVariable public Datetime dueAt;
        @InvocableVariable public String error;
    }

    @InvocableMethod(label='Calculate Case SLA Bulk-Safe')
    public static List<Response> calculate(List<Request> requests) {
        List<Response> responses = new List<Response>();
        
        // 1. 필요한 Case Id 수집
        Set<Id> caseIds = new Set<Id>();
        for (Request req : requests) {
            if (req.caseId != null) caseIds.add(req.caseId);
        }
        
        // 2. Bulk SOQL 조회 (WITH USER_MODE 적용)
        Map<Id, Case> caseMap = new Map<Id, Case>();
        if (!caseIds.isEmpty()) {
            caseMap = new Map<Id, Case>([
                SELECT Id, Priority, CreatedDate 
                FROM Case 
                WHERE Id IN :caseIds 
                WITH USER_MODE
            ]);
        }
        
        // 3. 입력 순서를 보존하며 결과 생성
        for (Request req : requests) {
            Response res = new Response();
            res.caseId = req.caseId;
            
            if (req.caseId == null || !caseMap.containsKey(req.caseId)) {
                res.error = 'Invalid or inaccessible Case ID';
                responses.add(res);
                continue; // 에러를 담고 해당 루프만 스킵 (순서 보장)
            }
            
            Case c = caseMap.get(req.caseId);
            String effectivePriority = String.isNotBlank(req.priorityOverride) ? req.priorityOverride : c.Priority;
            
            Integer hoursToAdd = 24; // Low or Default
            if (effectivePriority == 'High') {
                hoursToAdd = 4;
            } else if (effectivePriority == 'Medium') {
                hoursToAdd = 12;
            } else if (effectivePriority != 'Low') {
                res.error = 'Invalid priority override: ' + effectivePriority;
                responses.add(res);
                continue;
            }
            
            // 단순화된 Business Hours 산식 (현실에서는 BusinessHours.add 메서드를 사용)
            res.dueAt = c.CreatedDate.addHours(hoursToAdd);
            responses.add(res);
        }
        
        return responses;
    }
}
```
