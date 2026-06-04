# Design Spec — Sage Mode v3 (capability-framed: human-adjudicated multi-model review + cross-examination)

**Status:** DRAFT v3 (v1/v2 FALSIFIED on the *quota* frame — see §0) → pending light re-`/multi:falsify` OR prototype → impl
**Date:** 2026-06-03
**Owner:** ClaydeClaw (CC) + Clay
**Targets:** **both** Clay's daily capability **and** the Clayworks bundle.
**Relates:** composes the `multi-ask` stack (`scripts/multi-ask.sh`, `ask-*.sh`, `/multi:diff-review`, `/multi:falsify`). Harvest origin: `docs/wmux-integration-assessment_2026-06-03.md` (inter-model-interaction idea, done clean — bounded, file-based, human-adjudicated; NOT wmux.app's send-keys).

---

## 0. Evolution (why v3 is a different animal)

v1 (open peer council, AUTO net-positive) and v2 (Shadow Clone solver→verifier) were both **falsified** — but on a frame that was wrong for Clay's actual goal. CC had anchored on "net-Claude-positive or don't" and even fed it to the panel as the success criterion. **Clay's real goal: a capable toolset — multi-model blind-spot coverage on his work — with quota-saving SECONDARY, not the gate.** Under that frame the v1/v2 kill-shots (blind-trust paradox, net-positive economics) **dissolve**, because a *human adjudicates* and pays for coverage on purpose. v3 is built on that frame. The dead v1/v2 broker/channel/daemon machinery does **not** return.

---

## 1. Purpose & frame

**Sage Mode** surfaces **model-specific blind-spots** on a piece of CC's work (diff / PR / design / decision / plan) by convening **diverse models in adversarial review roles**, running a **bounded cross-examination round**, and presenting a structured **perspectives artifact** that **Clay/CC adjudicates.** It *informs* judgment; it never decides.

**Principles:**
- **Human-in-the-loop.** Clay/CC reads + adjudicates. (Kills blind-trust + autonomous-correctness risks.)
- **Diversity is the value.** Different training/failure modes (Claude vs Codex vs Gemini) = different blind-spots caught. Adversarial roles, not "helpful reviewer."
- **Capability primary, quota secondary.** Pay tokens for coverage deliberately. Not net-positive-gated.
- **Bounded.** One cross-exam round. No open-ended debate, no runaway.
- **Compose, don't rebuild.** Built on the proven `multi-ask`/`ask-*.sh` stack — a thin orchestrator + a specialized synthesis, not a new engine.

---

## 2. Core flow

```
  CC produces work (diff/PR/design/decision)  ──▶  /sage <target> [--roster ...] [--lenses ...]
                                                        │
   ┌────────────────────────────────────────────────────┘
   ▼  ROUND 1 — independent adversarial review (parallel fan, reuses multi-ask)
   Codex (code-correctness/security lens)  ─┐
   Gemini (different-training/edge-case lens)─┤──▶ each returns structured findings
   (+ optional Claude / Cerebras lens)       ─┘    [{severity, claim, evidence/loc, confidence}]
   ▼  ROUND 2 — bounded cross-examination (ONE turn each)
   each reviewer sees the OTHERS' Round-1 findings ─▶ rebut / concur(+verify) / concede(+why) / escalate-new
   ▼  SYNTHESIS — CC builds the PERSPECTIVES ARTIFACT (§5)
   CONSENSUS (independent) | DISPUTED (cross-exam conflict) | UNIQUE (single-model) | CONCEDED
   ▼
   Clay/CC ADJUDICATES — decides what's real, what to act on. (Optional: emit a PR-review record.)
```

No daemon, no persistent channel — `sage.sh` runs the two fans + synth and exits.

---

## 3. How v3 dodges every v1/v2 fatal — *by construction*

| v1/v2 fatal | v3 |
|---|---|
| Blind-trust paradox | **Human adjudicates.** Nothing trusts an unverified summary; perspectives inform Clay's judgment. |
| Clean transport ≠ epistemic quality | v3 doesn't claim autonomous correctness — it **surfaces diverse perspectives to a human**. Epistemic quality = Clay + diversity. |
| Net-positive economics illusory | **Not a quota play.** Coverage is the value; cost is accepted. |
| Stateless sycophancy / loops | Cross-exam is **one bounded round**; synthesis **flags cross-exam-consensus vs independent-consensus** (§4) so sycophantic agreement is visible, not hidden. |
| Advisory MVP = ambiguous correctness | Target is **concrete work** (a real diff/PR/design); Clay judges usefulness directly. |
| Demand ~nil | It's **Clay's existing habit** (gemini/codex review Claude's PRs), productized + better-triggered (§8). |

---

## 4. The cross-examination round (the new mechanism — and its one risk)

After Round 1, each reviewer is shown the others' findings and gets **ONE** turn:
- **Rebut** a finding it disagrees with (state why, specifically).
- **Concur** — but only if it *independently verifies* (the prompt says: "do NOT agree just to agree").
- **Concede** — "X caught something I missed; it's valid because…" (concession is informative, not mere agreement).
- **Escalate** — raise something the others' findings made it newly notice.

**Sycophancy guard — and its KNOWN LIMIT (v3-falsify F2/F3):** the synthesis records whether agreement appeared in Round 1 (*before* models saw each other) vs only in Round 2. **Hard caveat the falsify forced:** this records *when* agreement happened, **not whether it's genuine** — and because the models share pretraining + RLHF priors, even Round-1 agreement is **correlated, not independent**, so it can be a shared false-*positive* OR a shared false-*negative* (all miss the same deep bug). Therefore the artifact labels Round-1 agreement **"shared-prior convergence," NEVER "strong."** Whether the R1-vs-R2 timing distinction correlates with anything real (genuine detection vs conformity) is an **open empirical question** — see **Eval Gate (§13)**. If it doesn't, the cross-exam round (the v3 differentiator) is **dropped**, and Sage Mode collapses to better-triggered `/multi:diff-review`.

---

## 5. The perspectives artifact (the output Clay adjudicates)

A structured markdown surfaced to Clay — **ordered to fight false-confidence (F10: do NOT train the human to over-trust agreement):**
- **DISPUTED** — cross-exam conflict (A says bug, B says fine) → *the blind-spots worth your eyes first*; both sides' reasoning shown.
- **UNIQUE** — only one model raised it → coverage gain (the whole point of diversity); its lens noted. **Often the highest-signal item — surfaced high, never buried.**
- **SHARED-PRIOR CONVERGENCE** (was "consensus") — flagged by multiple models → noted but **demoted**: correlation, not proof; may be a shared blind-spot. **Not auto-prioritized.**
- **CONCEDED** — withdrawn under cross-exam (+ why) → deprioritized, but **audit-trailed** (F16: a confident-but-wrong rebuttal can bury a valid minority finding).
- **CC's read** — CC's own synthesis + what it'd act on; Clay decides.

Each item carries: severity (shared rubric — exploitability/impact/likelihood/surface, per F14), model(s), evidence (exact quote or runnable repro, not bare `file:line` — F11), confidence, R1-vs-R2 provenance.

---

## 6. Reuse of the multi-ask substrate

`sage.sh` (new orchestrator) composes existing primitives — no new engine:
1. **Round 1:** parallel `ask-codex.sh` + `ask-gemini.sh` (+ optional `ask-claude.sh`/`ask-cerebras.sh`) with a review-role prompt + the target. (Same parallelism pattern as `multi-ask.sh`.)
2. **Round 2:** assemble per-reviewer prompts (= brief + your-R1 + others'-R1 + cross-exam instruction); fan again.
3. **Synthesis:** the perspectives artifact — CC synthesizes (it's the adjudicator's aide), or a `-P` synth prompt via the multi-ask synth path.

`sage.sh` writes a session dir (`%TEMP%\sage-<uid>\`): `target.md`, `round1/*.json`, `round2/*.json`, `perspectives.md`. **Telegram completion ping** (shipped today) fires on done. Secret-scan the target before any cloud reviewer.

---

## 7. Roles, lenses & roster (bundle-general)

- **Configurable roster** (`--roster codex,gemini[,claude,cerebras]`); default `codex,gemini`.
- **Lenses** per reviewer (`--lenses`), default mapping: Codex → code-correctness / security / logic; Gemini → different-training / edge-cases / web-grounded facts; Claude → architecture / intent; Cerebras → fast independent 4th angle.
- **Adversarial framing:** each reviewer is red-team — "find concrete flaws, cite location, rate severity; passing silently is failure." (v2-falsify: a `file:line` *requirement* can suppress design-level findings → evidence is encouraged, not mandatory; design/architecture findings allowed without a line number.)

---

## 8. Invocation & triggering (the adoption fix)

- **`/sage <target>`** skill — target = `git diff`, a file/dir, `gh pr diff <n>`, a design doc, or pasted text. CC assembles the brief + runs `sage.sh`.
- **Proactive triggering** (Clay's ~nil-usage was *forgetting*, not rejection): a Delegation/Decision-Matrix nudge — CC **offers Sage Mode** at high-value moments (after producing a significant PR/design/decision/migration), so it surfaces when it'd help most instead of waiting to be remembered.

---

## 9. Bundle-readiness

- Clean config surface (roster, lenses, rounds, output format) → packageable.
- `perspectives.md` doubles as a **review record** (attach to a PR).
- Provider-agnostic (any `ask-*.sh`) → portable to a customer's model set.
- **Optional coverage-delta log** (`metrics.jsonl`): per run, did the council surface findings CC-alone missed? Builds the evidence that justifies the feature to a buyer (and to us). Not a gate.

---

## 10. MVP scope & deferred

**MVP = an EVAL GATE, not a product (the v3-falsify's verdict: "the burden is on the eval, not the design prose").** Build a *thin* `sage.sh`, then run a **seeded-defect eval** before any product polish:
- **Fixtures:** 2-3 diffs with *known planted defects* — a mix of shallow nits **and at least one deep/architectural bug** (the case that tests whether multi-model catches what one model misses, or whether all share the blind-spot — F3/F5).
- **Three conditions, FAIR + equal-budget (F13 — a starved baseline is rigged):**
  - **A. Claude-solo + self-critique** — the *honest* baseline (same token/time budget + an explicit self-review pass; NOT a zero-shot).
  - **B. R1-only** — independent codex+gemini fan (≈ `/multi:diff-review`).
  - **C. R1+R2** — adds the cross-exam round (the v3 differentiator under test).
- **Score (blind to condition where feasible):** true-positives caught (esp. the deep bug), false-positives generated, time-to-decision for the human.
- **DECISION RULE:**
  - **C > B** on true-positives without an FP blowup → the cross-exam **earns its keep**; build it out.
  - **C ≈ B** → **drop Round 2**; Sage Mode becomes better-triggered `/multi:diff-review` (smaller, still real).
  - **B ≤ A** → the *ensemble itself* doesn't beat one strong model → reconsider the whole premise (honest null result, cheaply bought).
- **No product / bundle work ships before this eval runs.** `/sage` skill + bundle config are deferred behind a passing gate.

**Deferred:** 3-4 reviewer rosters; the coverage-delta metrics log; auto-trigger hook; bundle config polish; PR-comment emission; a sovereign Ollama lens.

---

## 11. Open risks — *for a light re-`/multi:falsify` (focused, not full)*

- **Does the cross-exam round add signal, or just sycophantic Round-2 agreement?** (The core bet. Low blast-radius — human-adjudicated + the independent-vs-cross-exam guard makes a null result *visible* and cheap.)
- **Nitpick-flooding** (v2 finding) — adversarial role + severity rating + human filtering mitigate; watch for noise > signal.
- **Cost** ≈ 2× a multi-ask run (two rounds). Accepted (capability-framed); note it.
- **Beats `/multi:diff-review`?** The cross-exam + disagreement-surfacing is the differentiator; if it doesn't, Sage Mode collapses to "diff-review with better triggering" (still useful, smaller).
- **Adjudication load:** does the artifact *reduce* Clay's review effort or add to it? Must be skimmable (consensus-first, noise-last).
- ⚠️ agy/`ask-gemini.sh` + `ask-codex.sh` JSON-shape reliability for structured findings (retry/parse-tolerant).

---

## 12. Out of scope

Autonomous merge/decision (human adjudicates, always); quota-saving as a success criterion (secondary); the dead v1/v2 broker/channel/daemon; open-ended (>1 round) debate; the parallel-session GUI (that's wmux.app / a separate track).
