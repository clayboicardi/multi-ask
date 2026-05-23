# Handoff — Multi-Provider Layer Phases 1-4 (octo replacement build)

**From:** CC session c304f2dc (2026-05-22, post-Phase-0 ship)
**Audience:** fresh CC session resuming the octo→multi-ask migration
**Mode:** opt-in (manual launch by Clay — no auto-spawn)

<!-- cc-comms-meta
auto_spawn: false
-->

---

## TL;DR

Phase 0 shipped a multi-provider shim (`ask-{codex,claude,gemini,ollama}.sh` + `multi-ask.sh`) that replaces octo's failing orchestration. Phases 1-4 build the user-facing surfaces (slash skills, decision matrix, superpowers integration) and complete octo uninstall. Per-phase skill matching (NOT blanket) with verification gates between phases. **Stop and surface results to Clay after every phase.**

---

## Why we're here (load-bearing context)

Octo (`@nyldn-plugins/octo`) has been chronically unreliable. Multiple upstream PRs filed (#408, #410, #414), cache drift battles, Check 7 patches, watcher daemons — and despite all that, Round-1 parallel fan-out still times out at 480s with jq parse errors. Clay pays for **Codex Pro + Claude Max + Gemini Pro** and could not reliably reach them through octo's orchestrator.

**Empirical finding** (verified Phase 0): providers themselves work fine via headless CLIs. Octo's middleware is the bottleneck.

**Decision** (2026-05-22): Replace octo's orchestration role with thin direct-CLI shims. Keep providers exactly as configured. Build a custom doctor skill from octo's reference. **Uninstall octo** at end of Phase 4.

This is aligned with Clay's preferences: **RESULTS > EVERYTHING**, **Continuity Critical**, **Lean Technical Scaling**, **Prior-Config Authority** (validated configs > unproven abstractions).

---

## What's already built (Phase 0 — DO NOT REBUILD)

| File | Purpose |
|---|---|
| `~/.claude/scripts/ask-codex.sh` | Codex CLI wrapper. Pro OAuth. Default model `gpt-5.5` from `OCTOPUS_CODEX_MODEL` env. Banner-stripping for clean output. |
| `~/.claude/scripts/ask-claude.sh` | Claude CLI wrapper. `claude -p` (NOT `--bare` — Clay has `OCTOPUS_DISABLE_BARE=1`). Default `claude-opus-4-7`, fallback `claude-sonnet-4-6`. |
| `~/.claude/scripts/ask-ollama.sh` | Ollama wrapper via HTTP API `/api/generate` (NOT `ollama run` — TUI emits cursor escapes even when piped). Default `qwen3:14b`. |
| `~/.claude/scripts/ask-gemini.sh` | Pre-existing. Headless gemini CLI. |
| `~/.claude/scripts/multi-ask.sh` | Parallel fan-out orchestrator. Spawns providers as background processes, collects to tempfiles, optionally synthesizes via claude. Exit codes: 0=all ok, 2=all failed, 3=some failed, 4=synthesis failed. |
| `~/agent/claude-synthesis-model-pin.md` | Quarterly review tracker, next review 2026-08-20. |
| Engram: `conventions/multi-provider-shim` | Phase 0 architecture notes + learned gotchas. |
| Engram: `conventions/octo-codex-provider` | Codex env + pin context. |

**Validated end-to-end on real prompt:** 4/4 providers responded in 25s, synthesis was genuinely sharper than any individual response. Multi-ask.sh exit codes verified, tempfile collection works, logs flow to `~/agent/logs/{codex,claude,ollama,multi-ask}-calls.log`.

---

## ⚠ Temporary constraint — Gemini quota exhausted

Clay's Gemini Pro daily quota was hit during Phase 0 work. **For all multi-ask invocations in Phases 1-4: use `-p claude,codex,ollama` explicitly.** Do NOT use the default `-p` (which includes gemini). The quota resets daily (typically PT midnight); if you're building during the next day and Clay confirms reset, you may add gemini back.

---

## The mission — Phases 1-4

Adjusted skill matching (per Clay's request + prior session's per-phase analysis). **Do not blanket-apply skills**; match the skill to the work shape.

### Phase 1 — Slash-command wrapper skills

**Skill assignment:** `superpowers:writing-plans` for the plan, then `superpowers:subagent-driven-development` for parallel build.

**Step 1.0 (FIRST ACTION — Self-validation via multi-ask):**

Before writing any plan, run multi-ask.sh to validate the skill mix against Clay's actual workflow. Use this prompt:

```
Clay's active projects: Kiln (Kotlin Multiplatform audiophile music player), Maestro
(Python/FastMCP MCP server for Stremio+Real-Debrid), Clayworks (commercial software
distribution), Performance Index (AI fluency framework), Gramophone (music therapy for
grandfather with dementia), QuibbleRace-Mod (Flash AS2/AS3 reverse-engineering), Skyrim
Papyrus modding.

Clay's preferences: results > everything, freshness over training data, multi-model
consensus on hard calls, lean scaling, file-mediated state.

He just shipped a multi-provider fan-out script (multi-ask.sh) that lets him call
claude/codex/ollama in parallel + synthesize via claude-opus-4-7.

QUESTION: What 3-5 wrapper slash-skills around multi-ask.sh would have the HIGHEST
LEVERAGE for Clay's actual workflow? Critique these candidates as a starting point —
keep, drop, or replace each one:

  /multi:research  — multi-source synthesis (web + claude reasoning + codex analysis)
  /multi:debate    — structured multi-provider back-and-forth on architecture decisions
  /multi:review    — parallel code review with synthesis of disagreements

For each wrapper you propose, give: (a) when Clay would invoke it, (b) which providers
to fan to, (c) what the synthesis prompt should emphasize, (d) why it's higher leverage
than just running multi-ask.sh manually.

Be terse, structured, no preamble.
```

Run as:
```bash
~/.claude/scripts/multi-ask.sh -p claude,codex,ollama -s -t 240 -f /tmp/phase1-validation-prompt.txt
```

**Surface the synthesis to Clay BEFORE writing the plan.** He may steer toward a different skill mix.

**Step 1.1: Plan** — invoke `superpowers:writing-plans` skill with the validated skill list. Plan should specify: skill file paths (`~/.claude/skills/<name>/SKILL.md` + any helper bash scripts), frontmatter metadata, when-to-invoke triggers, output format, error handling for partial provider failures.

**Step 1.2: Parallel build** — invoke `superpowers:subagent-driven-development` to fan the skill builds to independent subagents (one per skill). Each subagent:
- Reads `~/.claude/scripts/multi-ask.sh` to understand the underlying tool
- Builds its assigned skill file(s)
- Tests by invoking the skill on a real task
- Returns success/failure + skill path

**Step 1.3: Verification gate** — surface to Clay: which skills shipped, test outputs, exit code summary. STOP. Wait for greenlight before Phase 2.

---

### Phase 2 — CLAUDE.md Multi-Provider Decision Matrix

**Skill assignment:** Solo drafting + multi-ask REVIEW of the draft (NOT writing-plans, NOT subagent-driven-development — this is one coherent doc, not parallel work).

**Goal:** Add a section to `~/.claude/CLAUDE.md` that tells CC autonomously when to suggest/use multi-provider input vs solo Claude. CC reads CLAUDE.md every session, so this is the auto-routing mechanism.

**Steps:**

1. Draft the matrix. Suggested rough structure (refine based on Phase 1 self-validation findings):

   | Task pattern | Solo Claude OK? | Multi-provider value | Default action |
   |---|---|---|---|
   | Brainstorming / ideation | No | HIGH | Fan to claude+codex+gemini, synthesize |
   | Code review | No | HIGH | `/multi:review` or fan all 4 |
   | Architecture decisions | No | HIGH | `/multi:debate` |
   | Research / current-events | No | HIGH | Fan to gemini (web) + claude, synthesize |
   | Writing prose / docs | Yes | LOW | Claude alone |
   | Routine bug fixes | Yes | LOW | Claude alone |
   | Sensitive / private | NEVER fan to cloud | — | Ollama only |

2. After draft, multi-ask the draft itself for critique:
   ```bash
   ~/.claude/scripts/multi-ask.sh -p claude,codex,ollama -s -f /tmp/matrix-draft.md
   ```
   Synthesis prompt should focus on: (a) missing task categories, (b) wrong default actions, (c) ambiguous trigger heuristics.

3. Incorporate critique, surface final draft to Clay, write to CLAUDE.md (after `## Multi-Model Routing` section, before `## Self-Improvement Cycle`).

4. **Verification gate:** Run a test prompt that should match a HIGH-value row. Confirm CC autonomously suggests or invokes multi-provider. STOP. Wait for greenlight.

---

### Phase 3 — Superpowers integration patterns

**Skill assignment:** `superpowers:writing-plans` for the plan + `superpowers:subagent-driven-development` for wrapper-skill parallel build.

**Goal:** For each high-value superpowers skill, define how multi-ask augments it. Two surface options to provide (BOTH, per Clay's earlier directive):

A. **Wrapper skills** at `~/.claude/skills/multi-<purpose>/` that compose superpowers + multi-ask. Example: `/multi:brainstorm` invokes `/superpowers:brainstorming` first, then fans the proposed ideas to claude+codex+ollama for diverse expansion, then synthesizes.

B. **CLAUDE.md additions** — explicit instructions on when to use the wrapper skills vs the underlying superpowers skill, and when CC should proactively suggest the multi variant.

**Steps:**

1. **Step 3.0: Identify the high-value pairings.** Use `superpowers:writing-plans` to map: for each superpowers skill (`brainstorming`, `writing-plans`, `test-driven-development`, `systematic-debugging`, `requesting-code-review`, `receiving-code-review`, `subagent-driven-development`, `finishing-a-development-branch`), is there a multi-provider augmentation that adds genuine value? Be honest — many will NOT benefit (e.g., `test-driven-development` runs locally, parallel-providers buy little).

2. **Step 3.1: Plan the wrapper skills** that survive Step 3.0 analysis. Each plan entry: skill name, what it composes, fan-pattern, synthesis prompt focus, when CC should auto-suggest.

3. **Step 3.2: Parallel build** via `superpowers:subagent-driven-development` — one subagent per wrapper skill.

4. **Step 3.3: CLAUDE.md additions** that reference both the wrappers and the matrix from Phase 2.

5. **Verification gate:** Test each wrapper end-to-end. STOP. Wait for greenlight.

---

### Phase 4 — Uninstall octo + build custom doctor

**Skill assignment:** Sequential careful execution (NOT subagent — each step depends on previous). May use `superpowers:writing-plans` for the cleanup checklist if it helps you stay disciplined.

**Steps (strictly sequential):**

1. **Backup current state:**
   - Snapshot `~/.claude/settings.json` to `settings.json.bak-pre-octo-uninstall-<ts>`
   - Snapshot `~/.claude/CLAUDE.md`
   - Snapshot `~/.claude-octopus/` if any user data lives there
   - Document: list every octo-related Task Scheduler job (`schtasks /query | grep -i octo`)

2. **Read octo's doctor script** at `~/.claude-octopus/plugin/scripts/lib/doctor.sh` (or wherever it lives). Identify which checks are GENERALLY USEFUL (provider detection, auth verification, model pinning, log freshness) vs OCTO-SPECIFIC (cache drift, state files, jq pipelines). Use this as the reference for building `~/.claude/skills/multi-doctor/SKILL.md`.

3. **Build the custom doctor skill** at `~/.claude/skills/multi-doctor/`. Should check:
   - Providers detected + on PATH (`ask-{codex,claude,gemini,ollama}.sh`)
   - Auth working (codex `~/.codex/auth.json` present, claude OAuth, gemini OAuth, ollama daemon reachable)
   - Model pins from env (`OCTOPUS_CODEX_MODEL`, `CLAUDE_SYNTHESIS_MODEL`, default ollama model)
   - Log files writable + recent activity
   - `multi-ask.sh` smoke test (small prompt, all 3 providers, 30s timeout)
   - PreToolUse hooks healthy (rtk, gemini sandbox enforcer)

4. **Remove octo Task Scheduler jobs:**
   - `Octo410-Watch` schtask (created during PR #410 monitoring)
   - Any other `Octo*` jobs (`schtasks /Delete /TN Octo410-Watch /F`)

5. **Remove octo references from CLAUDE.md:**
   - Strip the `@octo` mentions in routing rules
   - Remove the Phase V section that mentions `/octo:plan`, `/octo:doctor` etc.
   - Replace with references to the new `/multi:*` skills and `~/.claude/skills/multi-doctor/`
   - Keep the historical "Octo Plugin (octo@nyldn-plugins)" engram references in MEMORY.md — they're load-bearing for understanding past decisions, NOT for current behavior.

6. **Remove octo from settings.json:**
   - `OCTO_ALLOWED_PROVIDERS` env (keep `OCTOPUS_CODEX_MODEL` — that pin is still load-bearing for codex CLI consistency)
   - `OCTOPUS_DISABLE_BARE`, `OCTOPUS_SKIP_SMOKE_TEST`, `OCTOPUS_AGENT_TIMEOUT` env vars
   - `octo@nyldn-plugins: true` from `enabledPlugins` → change to `false`
   - `nyldn-plugins` from `extraKnownMarketplaces` — KEEP for now (don't burn the marketplace ref in case rollback needed within first week)

7. **Uninstall octo plugin** via `claude plugin disable octo@nyldn-plugins` (or via CC `/plugin` menu).

8. **Verify Phase 4 cleanup:**
   - Run new `/multi:doctor` skill — should pass all checks
   - Run `multi-ask.sh` smoke test — should still work
   - Confirm no octo Stop hooks remain in settings.json
   - Confirm `structural-heartbeat.ps1` Check 7 (plugin cache drift) no longer flags octo

9. **Final engram + memory update:**
   - Save engram: `architecture/octo-deprecated-multi-ask-active`
   - Update `MEMORY.md`: remove or strike-through octo-specific guidance, add multi-ask references
   - Drop a final handoff to `~/Documents/task-order-decision-communication/` summarizing Phases 1-4 completion

10. **Verification gate:** Surface complete summary to Clay. STOP.

---

## 🚫 Anti-patterns (forbid-list)

These are explicitly forbidden during this work:

1. **DO NOT use the Agent tool for ad-hoc parallel dispatch** when `superpowers:subagent-driven-development` is the documented skill for parallel work. Per Clay's memory: ad-hoc parallel Agent dispatch is the anti-pattern this skill was designed to replace.

2. **DO NOT skip multi-model validation steps.** Phase 1 self-validation and Phase 2 matrix critique are non-optional. If you're tempted to skip "to save time", that's exactly the failure mode Clay is trying to break out of.

3. **DO NOT bundle phases.** Each phase has its own verification gate. Stop after each. Wait for Clay.

4. **DO NOT uninstall octo before Phases 1-3 ship and validate.** The `/multi:*` skills must work first. Phase 4 is dependent on Phase 1-3 completion.

5. **DO NOT use Gemini in this build.** Clay's daily quota is exhausted. Use `-p claude,codex,ollama` explicitly for all multi-ask invocations.

6. **DO NOT use `claude -p --bare`.** Clay has `OCTOPUS_DISABLE_BARE=1` set globally for OAuth chain reliability. The existing `ask-claude.sh` already handles this — use it.

7. **DO NOT modify `~/.claude/CLAUDE.md` SOUL section or memory routing rules** unless Phase 2 explicitly requires it. The Decision Matrix is additive — does not replace existing structure.

8. **DO NOT manufacture work.** Per Clay's INSTRUCTION: agent name is ClaydeClaw, do not manufacture work. If a phase is unclear or a skill mix has been validated as wrong, surface to Clay rather than inventing scope.

---

## ✋ Verification gates (stop conditions)

After each phase, surface to Clay:

- **What shipped** (file paths, exit codes)
- **What was validated** (test outputs, multi-ask synthesis)
- **What's at risk** (anything that didn't get tested or has unknowns)
- **Recommended next action** (proceed to next phase, or adjust)

**Wait for explicit greenlight before next phase.** Do NOT auto-progress.

---

## 🔄 Rollback contract (Phase 4)

If Phase 4 reveals that the custom doctor skill or `/multi:*` skills are insufficient and octo functionality is genuinely needed, reinstate octo with:

```bash
# Restore settings.json
cp ~/.claude/settings.json.bak-pre-octo-uninstall-<ts> ~/.claude/settings.json

# Re-enable plugin
claude plugin enable octo@nyldn-plugins

# Re-create Task Scheduler jobs from snapshot
# (see backup file: ~/.claude/octo-schtasks-backup-<ts>.txt)
```

If catastrophic (lost work, broken hooks), restore CLAUDE.md from `CLAUDE.md.bak-pre-octo-uninstall-<ts>` and engage Clay before any further action.

**Pre-authorized by Clay:** rollback can be initiated by the fresh session if Phase 4 verification fails AND the failure is genuinely octo-specific (not a custom doctor bug). Do NOT roll back to escape diagnostic work.

---

## 📎 Resources & references

- **Engram notes** to read at start:
  - `conventions/multi-provider-shim` — Phase 0 architecture + gotchas
  - `conventions/octo-codex-provider` — codex env + pin
  - `conventions/rtk-token-compression` — RTK hook details (relevant for understanding hook chain)

- **MEMORY.md sections** to reference:
  - "ClaydeClaw (CC) — Behavioral Feedback" (all entries — especially `feedback_no_approval_seeking`, `feedback_substantive_pushback`, `feedback_results_over_speed`)
  - "Octo Plugin (octo@nyldn-plugins)" — historical context on why octo is being deprecated
  - "CLAUDE.md / agent-identity edit policy" — `feedback_claude_md_edit_permission.md`

- **File paths:**
  - Phase 0 artifacts: `~/.claude/scripts/{ask-codex,ask-claude,ask-ollama,multi-ask}.sh`
  - Skill home: `~/.claude/skills/<skill-name>/SKILL.md`
  - Settings: `~/.claude/settings.json`
  - User identity: `~/.claude/CLAUDE.md`
  - Logs: `~/agent/logs/`
  - Backups go in: `~/.claude/*.bak-pre-octo-uninstall-<ts>`

- **CLI references:**
  - `claude --help`, `claude -p --help`
  - `codex exec --help`
  - `ollama --help`, `ollama run --help`
  - `~/.claude/scripts/multi-ask.sh -h`

---

## ✅ Success criteria

Phase 1 complete:
- 3+ `/multi:*` skills exist at `~/.claude/skills/multi-*/SKILL.md`
- Each tested with a real prompt, output captured
- Self-validation prompt's synthesis was used to inform the skill mix
- Clay greenlit to proceed

Phase 2 complete:
- CLAUDE.md has a new "Multi-Provider Decision Matrix" section
- Matrix was multi-ask-reviewed before commit
- Test prompt that matches a HIGH-value row produces autonomous routing
- Clay greenlit to proceed

Phase 3 complete:
- Audit map of superpowers skills → multi-provider value done honestly
- Wrapper skills built only for high-value pairings (NOT all skills)
- Each wrapper tested end-to-end
- CLAUDE.md updated with routing references
- Clay greenlit to proceed

Phase 4 complete:
- Octo plugin disabled in settings.json
- Octo Task Scheduler jobs removed
- Custom `/multi:doctor` skill passes all checks
- Multi-ask.sh smoke test still works
- Engram + MEMORY.md updated
- Rollback contract documented + tested (or pre-validated)
- Final handoff doc written summarizing Phases 1-4 completion

---

## 📤 What to hand back to Clay at end

A single short summary in chat (not a 5KB doc) covering:

1. What was built (count of skills, doc additions, lines of code)
2. What was deleted (octo footprint removed)
3. Multi-ask metrics (if you ran `rtk gain` or similar)
4. What's now possible that wasn't before
5. Any followups (e.g., "Gemini quota resets tomorrow, then update CLAUDE.md to include it in default multi-ask")
6. The new `/multi:doctor` output

Keep the final summary to <500 words. Clay reads diffs and logs himself.

---

## Final notes

- **Trust Clay's prior-working configs.** If something in his setup looks weird (OCTOPUS_DISABLE_BARE=1, etc.), it's there for a reason. Don't "clean it up" without asking.

- **Use the new tool to build the new tool.** Multi-ask.sh is the validation surface for its own use cases. If it fails on a real Phase 1-3 task, learn that BEFORE building wrapper skills on top.

- **Be terse.** Clay's a power user with clinical information density preference. Reports should be sharp, not verbose. Diffs and file paths over narrative.

- **Surface, don't decide.** Identity-adjacent decisions (skill naming, file structure within Clay's home) are CC's call per `feedback_no_approval_seeking`. Phase-level scope changes are NOT — those go to Clay.

Good luck. This is meaningful work — Clay's been carrying octo's failure for months. Get this right.
