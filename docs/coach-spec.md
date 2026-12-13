# Coach spec

Status: placeholder. Filled in after the Week 1 AI spike (see PLAN.md).

The coaching prompt and output schema live here, not only in Swift, so every
platform produces reviews with the same shape.

## Input

Computed by `StatsEngine`, never raw match JSON:

- Match summary: hero, role, game mode (Ranked / Turbo), result, duration.
- Benchmark gaps: metric, value, benchmark (e.g. GPM, LH@10, deaths, wards).

## Output (`Review`)

| Field | Type | Notes |
|---|---|---|
| `summary` | string | One or two sentences |
| `strengths` | [string] | What went well |
| `mistakes` | [string] | What to fix |
| `actionItems` | [string] | Exactly 3 concrete actions |

## Prompt

TBD after the spike.

## Context budget

On-device model: 4,096 tokens for instructions, data and output combined.
Keep input lean.
