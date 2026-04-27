# Salesforce AI 개발 벤치마크 v2 Frontier

상위 모델 비교용으로 v1 Core 세트에 Hard/Expert Mode를 추가한 패키지입니다.

대상 모델 예시:
- GPT-5.5
- Opus 4.7
- Gemini 3.1 Pro
- DeepSeek v4 pro

## 구성 요약

| Mode | Case 수 | 목적 |
|---|---:|---|
| Core | 12 | Salesforce 기본 실무 역량 필터링 |
| Hard | 8 | 상위 모델 간 변별: LDV, 보안, 통합, 배포 장애, 복잡한 테스트 |
| Expert | 5 | 시니어/아키텍트 판단: 모순 요구사항, 대규모 org, packaging, offline architecture |

총 25개 case입니다.

## 폴더 구조

```text
salesforce_ai_dev_benchmark_v2_frontier/
├── README.md
├── salesforce_ai_dev_benchmark.v2.frontier.jsonl
├── official_references.json
├── candidate_pack/
│   ├── README_FOR_CANDIDATE_MODELS.md
│   ├── prompts/
│   └── fixtures/
├── evaluator_private/
│   ├── GLOBAL_RUBRIC.md
│   ├── CASE_EVALUATION_GUIDE.md
│   ├── SCORECARD_TEMPLATE.csv
│   ├── MODEL_SCORECARD_FRONTIER.csv
│   └── FAILURE_TAXONOMY.md
├── runbooks/
│   ├── 00_how_to_run_frontier_eval.md
│   ├── 01_prompt_protocol.md
│   ├── 02_execution_eval_setup.md
│   └── 03_leaderboard_scoring.md
└── tools/
    └── aggregate_scores.py
```

## 사용 방법

1. 모델에게는 `candidate_pack/` 내부의 해당 prompt와 fixture만 제공합니다.
2. `evaluator_private/`는 채점자 전용입니다.
3. 모든 모델에 동일한 system prompt, 동일한 tool 권한, 동일한 temperature/max tokens를 적용합니다.
4. 각 case 산출물을 저장한 뒤 `evaluator_private/CASE_EVALUATION_GUIDE.md` 기준으로 채점합니다.
5. 가능하면 scratch org/sandbox에서 Apex compile/test, LWC Jest, static analysis를 추가로 실행합니다.
6. `evaluator_private/MODEL_SCORECARD_FRONTIER.csv`에 점수를 입력하고 `tools/aggregate_scores.py`로 합산합니다.

## Frontier 권장 가중치

- Core: 30%
- Hard: 45%
- Expert: 25%

상위 모델 비교에서는 Core가 포화될 수 있으므로 Hard/Expert를 더 크게 반영합니다.

## 주의

이 벤치마크는 완전 자동 채점기가 아닙니다. Salesforce metadata/custom field 가정이 들어간 case가 있으므로, 정적 rubric 평가와 실행 평가를 함께 쓰는 것이 가장 안정적입니다.
