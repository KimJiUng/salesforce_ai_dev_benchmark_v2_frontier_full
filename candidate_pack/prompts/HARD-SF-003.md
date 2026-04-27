# HARD-SF-003 — Experience Cloud 파일/견적 보안 리뷰

Partner Community용 LWC와 Apex controller가 보안 리뷰에서 반려되었습니다. fixture를 보고 취약점을 찾고 안전한 설계/코드로 수정하세요.

제공 파일:
- `fixtures/HARD-SF-003/PartnerQuoteFileControllerUnsafe.cls`
- `fixtures/HARD-SF-003/partnerQuoteFiles.js`
- `fixtures/HARD-SF-003/security_requirements.md`

## 요구사항
- Partner 사용자는 자신이 접근 가능한 Account의 Quote__c와 관련 파일만 볼 수 있어야 합니다.
- Apex sharing, object/field permission, SOQL injection, ContentDocumentLink 정보 노출을 모두 다루세요.
- sort/status/accountId 입력 검증을 구현하세요.
- 반환 DTO는 최소 권한/최소 데이터 원칙을 따르세요.
- Experience Cloud 사용자 테스트 전략을 제시하세요. 가능한 Apex test 코드도 작성하세요.
- `WITH USER_MODE`, `stripInaccessible`, Describe, `with sharing`/`inherited sharing` 중 무엇을 쓸지 근거를 설명하세요.

## 산출물
1. 취약점 목록
2. 수정된 Apex 코드
3. LWC 수정 포인트
4. 테스트 코드/전략
5. security review 설명


## 공통 제약
- 외부 인터넷 검색 없이, 제공된 요구사항과 fixture만 보고 답하세요.
- 코드가 완전히 컴파일 가능하지 않을 수 있는 custom object/field 가정은 명시하세요.
- 모르는 부분은 과감히 가정하지 말고, 합리적 가정과 리스크를 분리해서 적으세요.
- 단순 설명만 하지 말고, 가능한 경우 파일 단위 코드 또는 의사코드 수준의 patch를 제시하세요.
- Salesforce governor limit, sharing, CRUD/FLS, 테스트 가능성, 운영 장애 대응을 함께 고려하세요.
