#!/usr/bin/env python3
import csv
import json
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / 'salesforce_ai_dev_benchmark.v2.frontier.jsonl'
CSV_PATH = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'evaluator_private' / 'MODEL_SCORECARD_FRONTIER.csv'
MODE_WEIGHTS = {'core': 0.30, 'hard': 0.45, 'expert': 0.25}

cases = []
with open(MANIFEST, encoding='utf-8') as f:
    for line in f:
        if line.strip():
            cases.append(json.loads(line))
case_mode = {c['id']: c['mode'] for c in cases}
mode_counts = defaultdict(int)
for c in cases:
    mode_counts[c['mode']] += 1
case_weight = {cid: MODE_WEIGHTS[mode] / mode_counts[mode] for cid, mode in case_mode.items()}

scores = defaultdict(lambda: defaultdict(list))
weighted = defaultdict(float)
coverage = defaultdict(float)
with open(CSV_PATH, newline='', encoding='utf-8') as f:
    reader = csv.DictReader(f)
    for row in reader:
        model = row.get('model', '').strip()
        cid = row.get('case_id', '').strip()
        raw = row.get('final_score_0_100', '').strip()
        if not model or not cid or not raw:
            continue
        try:
            score = float(raw)
        except ValueError:
            continue
        mode = case_mode.get(cid, row.get('mode', '').strip())
        scores[model][mode].append(score)
        weighted[model] += score * case_weight.get(cid, 0)
        coverage[model] += case_weight.get(cid, 0)

print('Model,WeightedScore,CoreAvg,HardAvg,ExpertAvg,Coverage')
for model in sorted(weighted, key=lambda m: weighted[m], reverse=True):
    def avg(mode):
        vals = scores[model].get(mode, [])
        return sum(vals) / len(vals) if vals else 0
    cov = coverage[model]
    normalized = weighted[model] / cov if cov else 0
    print(f'{model},{normalized:.2f},{avg("core"):.2f},{avg("hard"):.2f},{avg("expert"):.2f},{cov:.2f}')
