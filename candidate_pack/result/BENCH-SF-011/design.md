# BENCH-SF-011 Subscription Billing 데이터 모델 설계

## 1. Object / Field / Relationship 설계
* **Subscription__c (구독 마스터)**
  * `Account__c` (Master-Detail): Account와의 강력한 종속성 부여. Account 삭제 시 함께 삭제.
  * `Start_Date__c` (Date), `End_Date__c` (Date)
  * `Status__c` (Picklist): Active, Expired, Cancelled
  * `External_Billing_Id__c` (Text, External ID, Unique): 외부 빌링 시스템과의 양방향 Sync 기준키.
* **Subscription_Line__c (구독 상세 항목)**
  * `Subscription__c` (Master-Detail)
  * `Product__c` (Lookup to Product2)
  * `Quantity__c` (Number)
  * `Unit_Price__c` (Currency)

## 2. Sharing & Security 설계
* Account를 Master로 하는 Master-Detail 관계이므로, OWD(Organization-Wide Default) 및 공유 규칙은 **Account를 상속**받습니다.
* **영업팀 (Sales)**: Account의 OWD가 `Private`이고 영업담당자가 Account Owner라면, 자신이 소유한 Account의 Subscription만 조회/수정할 수 있습니다.
* **Billing Ops**: Profile 또는 Permission Set을 통해 Account와 Subscription에 대해 `View All` 권한을 부여하여 모든 데이터를 볼 수 있도록 설계합니다.

## 3. External Id 및 Integration 설계
* `External_Billing_Id__c`를 기반으로 ERP/Billing 시스템과 Upsert 연동을 수행합니다.
* 양방향 Sync를 위해 Salesforce에서 변경된 데이터는 Platform Events 또는 Outbound Message(레거시) / Callout을 통해 전송하고, 외부에서는 Salesforce API (Bulk API V2 권장)를 통해 `External_Billing_Id__c` 기준으로 Upsert 합니다.

## 4. 월별 갱신 대상 조회용 SOQL 예시
```apex
SELECT Id, Account__c, Account__r.Name, End_Date__c
FROM Subscription__c
WHERE Status__c = 'Active'
  AND End_Date__c = THIS_MONTH
```

## 5. LDV (Large Data Volume), 인덱스 및 리포팅 고려사항
* 수백만 건의 Subscription Line을 쿼리하거나 리포팅할 때 풀스캔 방지를 위해 **Status__c, End_Date__c, Account__c 필드에 Custom Index** 요청 또는 식별성을 높일 수 있는 필터링 전략이 필요합니다.
* External ID는 자동으로 인덱스 처리됩니다.
* 마스터-디테일의 Roll-up Summary 필드가 과도할 경우 레코드 잠금(Row Lock)이 발생할 수 있으므로, 비동기(Apex Batch)나 외부 시스템 계산 후 덮어쓰기 방식으로 변경하는 것을 고려합니다.
* 리포팅 시에는 Report Type에서 가급적 필터를 필수로 지정(예: 특정 월, 특정 상태)하도록 유도합니다.

## 6. Apex / Flow / Integration 경계 제안
* 실시간 유효성 검사 및 간단한 상태 전이: **Flow**
* 대량 갱신 계산, 복잡한 Proration, LDV 집계: **Apex Batch** 또는 비동기
* Billing System Sync: **Platform Event (Salesforce -> Billing)** 및 **Bulk API 2.0 (Billing -> Salesforce)**.
