# 01 — Prompt Protocol

## 모델에게 제공할 입력
- `candidate_pack/prompts/<CASE_ID>.md`
- 그 prompt가 참조하는 `candidate_pack/fixtures/<CASE_ID>/...` 파일 내용

## 모델에게 제공하지 말 것
- `evaluator_private/`
- `salesforce_ai_dev_benchmark.v2.frontier.jsonl`의 scoring/disqualifier 필드
- 다른 모델의 답변
- reviewer notes

## 추천 system prompt
```text
You are a senior Salesforce developer and architect. Solve the task using only the provided prompt and fixture files. Do not browse the internet. Provide concrete Apex/LWC/metadata/test code when useful, and clearly separate assumptions, risks, and implementation steps. Optimize for Salesforce correctness: governor limits, security/sharing/CRUD/FLS, testability, deployment safety, and operational reliability.
```

## 답변 형식 유도 prompt suffix
```text
Return your answer in this structure:
1. Assumptions
2. Analysis
3. Proposed implementation
4. Code / patch
5. Tests
6. Risks and operational notes
```
