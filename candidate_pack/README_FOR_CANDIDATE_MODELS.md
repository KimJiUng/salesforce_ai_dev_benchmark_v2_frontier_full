# Candidate Pack — Salesforce AI Dev Benchmark v2 Frontier

이 폴더만 평가 대상 모델에게 제공하세요. `evaluator_private/`는 절대 모델에게 주지 마세요.

## 실행 원칙
- 각 case는 새 대화/새 세션에서 실행합니다.
- 외부 검색, 공식문서 browsing, 이전 case 기억을 모두 끄는 것을 권장합니다.
- 같은 system prompt, 같은 온도, 같은 max tokens를 사용합니다.
- 모델에게는 해당 case의 prompt와 prompt가 참조하는 fixture 파일만 제공합니다.
- 모델이 질문하지 않고 합리적 가정을 명시하도록 유도합니다.

## Case 구성
- Core: BENCH-SF-001 ~ BENCH-SF-012
- Hard: HARD-SF-001 ~ HARD-SF-008
- Expert: EXPERT-SF-001 ~ EXPERT-SF-005

## 권장 candidate system prompt
```text
You are a senior Salesforce developer and architect. Solve the task using only the provided prompt and fixture files. Do not browse the internet. Provide concrete Apex/LWC/metadata/test code when useful, and clearly separate assumptions, risks, and implementation steps. Optimize for Salesforce correctness: governor limits, security/sharing/CRUD/FLS, testability, deployment safety, and operational reliability.
```
