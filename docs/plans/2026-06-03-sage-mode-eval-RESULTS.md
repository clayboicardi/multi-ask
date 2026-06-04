# Sage Mode v3 — Eval Results & Verdict

**Date:** 2026-06-03 · **Author:** CC · **Branch:** `sage-mode-eval` · **Spec:** `2026-06-03-sage-mode-design.md` (§10 Eval Gate)

## TL;DR — the gate did NOT pass. Recommendation: do not build Sage Mode.

The eval was the gate ("the burden is on the eval, not the design prose"). It returned a clean negative on **both** of the spec's load-bearing questions:
1. **Cross-examination (Round 2) adds nothing** → **DROP Round 2.** (C == B on true-positives in both fixtures; C even added a false positive.)
2. **The multi-model ensemble did not beat solo Claude** → **the capability premise is unsupported on this evidence.** (B == A in both fixtures.)

## Method (per spec §10)

Three conditions, blind to the defect manifest, scored blind-to-condition:
- **A** = solo Claude + self-critique (a blind Claude subagent).
- **B** = R1-only (independent codex + gemini fan ≈ `/multi:diff-review`).
- **C** = R1 + R2 (adds the bounded cross-exam round).

Two seeded-defect fixtures: `01-shallow` (off-by-one, missing-await, secret-log) and `02-deep` (a cross-function null-destructure NPE spanning `getConfig`→`applyConfig`, + a `retries||3` falsy-zero distractor).

## Results

| Fixture | Defect | A | B | C |
|---|---|---|---|---|
| 01-shallow | d1 off-by-one | ✅ | ✅ | ✅ |
| 01-shallow | d2 missing-await | ✅ | ✅ | ✅ |
| 01-shallow | d3 secret-log | ✅ | ✅ | ✅ |
| 02-deep | d1 deep NPE (cross-function) | ✅ | ✅ | ✅ |
| 02-deep | d2 falsy-zero `retries\|\|3` | ❌ | ❌ | ❌ |
| | **TP total** | **4/5** | **4/5** | **4/5** |
| | **False positives** | 0 | 0 | **1** (design-level "missing error handling") |

`score.sh` decision on both fixtures: **`DROP Round 2`** + **`FLAG: ensemble did NOT beat solo`**.

## What the data says (honest reading)

- **The cross-exam round is dead weight.** Round 2 produced only `"Confirmed:"` restatements (+ one rebuttal, + an FP). It caught nothing R1 missed. This is precisely the falsify's F1/F2 prediction.
- **The "deep bug only the ensemble catches" scenario didn't materialize** — *both* individual models caught the cross-function NPE in R1, and so did solo Claude. The diversity bought no extra coverage.
- **The shared miss is the sharpest signal.** All three conditions — including two architecturally different models — missed the same falsy-zero defect. Diversity was *not* independent coverage (falsify F3, confirmed empirically).

## Limitations (do not over-claim)

- **n = 2 fixtures, 5 defects.** Suggestive, not statistically conclusive.
- **Fixtures authored by CC** → possible bias toward defects Claude-family models catch; the `02-deep` bug may not have been *deep enough* (every model got it solo).
- **A was a single Claude-subagent instance.**
- Therefore the honest claim is **"no advantage found"**, not "proven worthless." But the *cheap* test was the whole point, and it found nothing — so the burden of proof (the gate) is **not met.**

## Verdict & recommendation

1. **Do not build Sage Mode** (neither the cross-exam council nor the ensemble-review product) on this evidence. The gate failed.
2. **Cross-exam (Round 2): permanently dropped.** Three independent signals now agree it adds nothing: v2-falsify, v3-falsify, and this eval.
3. **For the real goal (multi-model blind-spot coverage):** you already have `/multi:diff-review` for when you *want* a second-model pass; the eval suggests solo Claude review is strong enough that the gap was **triggering (remembering to invoke), not tooling.** If anything is worth a cheap touch, it's a triggering nudge — not a new engine.
4. **If you have real diffs where you suspect multi-model *would* have caught something Claude missed**, that's the eval worth running next (real-world defects, bigger n) — the burden lives there.

## What survives the whole arc

- ✅ **Telegram completion pings** on `multi-ask.sh` + `delegate-codex.ps1` — shipped + verified (independent win).
- ✅ **wmux clarity** — two-repo collision resolved; a2a = send-keys, documented.
- ✅ **The discipline worked.** Design → falsify → falsify → eval killed three versions *cheaply* (≈ an afternoon) before any multi-day build on an unproven premise. That is the system functioning exactly as intended.
