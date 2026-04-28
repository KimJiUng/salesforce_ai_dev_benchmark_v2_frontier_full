# HARD-SF-007 Subscription Proration Service

## 1. 문제 분석
기존 `SubscriptionProrationService_Bad`의 문제점:
1. 달력 월(Calendar Month)을 무시하고 전체 일수를 단순 30으로 나누어 계산. 윤년이나 31일 달에 심각한 오차가 발생합니다.
2. 구독의 실제 활성 기간(`Start_Date__c`, `End_Date__c`)과 Billing Period 간의 겹치는 구간(Intersection) 처리가 누락되었습니다.
3. 멱등성 보장이 없어 재실행 시 Invoice Line이 중복 생성됩니다.

## 2. 해결 방안
* **기간 교집합 계산**: Billing Period `[periodStart, periodEnd)` 와 Subscription Active Period `[Start_Date__c, End_Date__c + 1 day)` 간의 실제 청구 가능한 시작일과 종료일을 산출합니다.
* **월별 분할 계산**: 청구 가능 기간이 여러 달에 걸칠 경우, 각 달력 월의 총 일수(Days in Month)를 구하여 `Monthly_Price__c / DaysInMonth * ActiveDaysInThatMonth`로 일할 계산하고 합산합니다.
* **멱등성 보장**: `External_Key__c` (예: `SubscriptionId:periodStart:periodEnd`)를 기반으로 `Database.upsert`의 부분 성공(false) 옵션을 사용하여 기존 청구 내역을 덮어씁니다.

## 3. 핵심 Apex 코드 (Proration Logic)
```apex
public class SubscriptionProrationService {
    
    public static void createLines(List<Subscription__c> subs, Date periodStart, Date periodEnd) {
        List<Invoice_Line__c> linesToUpsert = new List<Invoice_Line__c>();
        
        for (Subscription__c s : subs) {
            // 1. 활성 구간 교집합(Intersection) 도출
            Date effectiveStart = periodStart > s.Start_Date__c ? periodStart : s.Start_Date__c;
            Date subEndExclusive = s.End_Date__c != null ? s.End_Date__c.addDays(1) : Date.newInstance(2999, 12, 31);
            Date effectiveEnd = periodEnd < subEndExclusive ? periodEnd : subEndExclusive;
            
            if (effectiveStart >= effectiveEnd) {
                continue; // 겹치는 청구 구간이 없음
            }
            
            // 2. 월별 분할 일할 계산
            Decimal totalAmount = 0;
            Date cursor = effectiveStart;
            
            while (cursor < effectiveEnd) {
                Integer daysInMonth = Date.daysInMonth(cursor.year(), cursor.month());
                Date endOfMonth = Date.newInstance(cursor.year(), cursor.month(), daysInMonth);
                Date chunkEnd = effectiveEnd <= endOfMonth.addDays(1) ? effectiveEnd : endOfMonth.addDays(1);
                
                Integer billableDays = cursor.daysBetween(chunkEnd);
                Decimal dailyRate = s.Monthly_Price__c / daysInMonth;
                totalAmount += dailyRate * billableDays;
                
                cursor = chunkEnd; // 다음 달 분할 계산을 위해 시작점 이동
            }
            
            // 3. 반올림 및 객체 생성
            Invoice_Line__c line = new Invoice_Line__c();
            line.Subscription__c = s.Id;
            line.Amount__c = totalAmount.setScale(2, System.RoundingMode.HALF_UP);
            line.CurrencyIsoCode = s.CurrencyIsoCode;
            line.Period_Start__c = periodStart;
            line.Period_End__c = periodEnd;
            line.External_Key__c = s.Id + ':' + String.valueOf(periodStart) + ':' + String.valueOf(periodEnd);
            
            linesToUpsert.add(line);
        }
        
        // 4. 부분 성공을 허용하는 멱등성 Upsert
        if (!linesToUpsert.isEmpty()) {
            Database.upsert(linesToUpsert, Invoice_Line__c.External_Key__c.getDescribe().getSObjectField(), false);
        }
    }
}
```
