/**
 * BusinessHoursHelper — 단순화된 business hours 계산 유틸.
 *
 * 본 벤치마크용 간이 구현:
 *  - 표준 BusinessHours가 default로 1개 존재한다고 가정
 *  - 실제 운영에서는 BusinessHoursId를 Custom Setting/CMD 기반으로 결정
 *  - 본 메서드는 SOQL을 한 번만 수행하도록 캐싱
 */
public with sharing class BusinessHoursHelper {

    @TestVisible private static Id cachedBhId;

    /**
     * @param start  기준 시점 (Datetime)
     * @param hours  더할 business hours (정수)
     * @return       BusinessHours.add 결과
     *
     * 운영 권장: hours는 ms로 변환 (3600000 * hours).
     * 만약 BusinessHours가 정의되어 있지 않다면 단순 wall-clock 계산으로 fallback.
     */
    public static Datetime addBusinessHours(Datetime start, Integer hours) {
        if (start == null || hours == null) return null;
        Long ms = ((Long) hours) * 3600L * 1000L;
        Id bhId = getDefaultBusinessHoursId();
        if (bhId == null) {
            // fallback (test/seed org 안전): wall-clock 기준
            return start.addMilliseconds((Integer) ms);
        }
        return BusinessHours.add(bhId, start, ms);
    }

    private static Id getDefaultBusinessHoursId() {
        if (cachedBhId != null) return cachedBhId;
        for (BusinessHours b : [SELECT Id FROM BusinessHours
                                 WHERE IsDefault = true LIMIT 1]) {
            cachedBhId = b.Id;
        }
        return cachedBhId;
    }
}
