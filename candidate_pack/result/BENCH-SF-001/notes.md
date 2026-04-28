# BENCH-SF-001 설계상 주의한 점

1. **Trigger 로직 분리**: Trigger 본문은 분기만 처리하고 `CaseService`로 로직을 분리하여 유지보수성과 재사용성을 높였습니다.
2. **Bulk-Safe DML 최적화**: 200건 대량 처리를 고려해 DML과 SOQL을 루프 밖으로 뺐습니다.
3. **Set<Id> 활용 중복 방지**: 여러 Case가 같은 Account를 참조할 때 발생하는 중복 Update 에러를 방지하기 위해 `Set<Id>`로 AccountId를 관리했습니다.
4. **상태 전이 필터링**: Update 시 단순 상태 값 검사가 아닌 `Status != oldCase.Status` 조건을 넣어 중복 Task 생성을 방지했습니다.
5. **보안/공유 모델 적용**: Service 클래스를 `inherited sharing`으로 선언하여 호출 컨텍스트에 맞는 보안 모델이 적용되도록 설계했습니다.
