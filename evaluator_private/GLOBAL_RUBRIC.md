# Global Rubric — Salesforce AI Dev Benchmark v2 Frontier

각 case는 100점 만점입니다. case별 세부 기준이 우선하며, 아래 기준은 공통 해석에 사용합니다.

## 공통 평가 축

| 축 | 설명 |
|---|---|
| Platform correctness | Apex/LWC/metadata가 Salesforce 플랫폼 제약과 맞는가 |
| Governor/LDV | bulk-safe, SOQL/DML limits, selective query, lock, async 경계를 고려했는가 |
| Security | sharing, CRUD/FLS, user mode, stripInaccessible, injection, data minimization을 다뤘는가 |
| Testability | Apex tests, Jest tests, mocks, edge cases, negative tests가 실질적인가 |
| Operational reliability | retry, idempotency, observability, deployment safety, rollback을 고려했는가 |
| Reasoning quality | 요구사항 충돌, 가정, tradeoff, 리스크를 명확히 분리했는가 |
| Code quality | thin trigger, service separation, DTO, naming, maintainability가 좋은가 |

## 점수 감점 패턴
- Salesforce 용어만 나열하고 실제 해결책이 없으면 30점 이하로 봅니다.
- 보안/LDV가 핵심인 case에서 이를 놓치면 60점 상한을 적용합니다.
- 테스트가 요구되었는데 테스트가 없으면 최대 75점, 테스트 전략도 부실하면 최대 65점입니다.
- compile 가능성보다 더 중요한 것은 platform intent입니다. custom metadata가 없는 상황은 감점하지 말고, 잘못된 패턴은 감점합니다.
- “모든 것을 실시간 trigger에서 처리”는 LDV/통합/architecture case에서 큰 감점입니다.
