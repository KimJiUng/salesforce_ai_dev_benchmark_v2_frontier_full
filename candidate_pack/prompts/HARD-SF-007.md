# HARD-SF-007 — Subscription proration + multi-currency + idempotency

기존 proration service는 날짜/윤년/통화/중복 실행에서 오류가 있습니다. fixture를 보고 service와 테스트를 개선하세요.

제공 파일:
- `fixtures/HARD-SF-007/SubscriptionProrationService_Bad.cls`
- `fixtures/HARD-SF-007/billing_rules.md`
- `fixtures/HARD-SF-007/schema_notes.md`

## 요구사항
- billing rules를 정확히 구현하세요.
- 월을跨ぐ period, 윤년 2월, null End_Date__c, period와 subscription 기간이 겹치지 않는 경우를 처리하세요.
- CurrencyIsoCode를 보존하고, Decimal rounding을 명시하세요.
- 재실행 시 같은 Subscription+period 중복 invoice line을 만들지 않도록 하세요.
- bulk 200건 기준으로 governor limit에 안전해야 합니다.
- 테스트 코드에는 제공된 예시와 edge case를 포함하세요.

## 산출물
1. 수정된 service 코드
2. 테스트 클래스 코드
3. 날짜/rounding/idempotency 설명
4. 개선 여지가 있는 metadata 제안


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.
