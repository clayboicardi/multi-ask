---
name: multi-research
description: Multi-source current-facts research. Fan a question to web-grounded gemini + reasoning-strong claude + code-search-biased codex; synthesis enforces citation discipline, dates, version numbers, and "what changed recently" flags. Use for ecosystem/library/API questions where freshness matters more than depth. Triggers on user requests like "research X", "what's the SOTA library for Y", "did the API for Z change recently", or any current-facts query where training-data staleness is a risk.
---

# multi:research — Multi-source current-facts research

## When to use this skill

- User asks "research X", "what's the current state of Y", "what library should I use for Z"
- Ecosystem/library/framework comparisons where versions matter (e.g., Kotlin Multiplatform audio libs, Stremio SDK options for an MCP server, Flash decompiler options for legacy bytecode work)
- Any current-facts query where Claude's training cutoff might be stale
- NOT for: open-ended brainstorming (use `superpowers:brainstorming`), code review (use `multi:diff-review`), pre-build "has anyone solved this" (use `multi:prior-art`)

## Fan pattern

Providers: **claude + gemini + codex** (3-way). Ollama excluded: no web, training cutoff irrelevant for current-facts work.

If gemini quota exhausted, fall back to `-p claude,codex` (note: weaker freshness — flag staleness risk in output).

## Synthesis instructions

Write these to a tmpfile and pass via `-P`:

```
Synthesize current-facts research from multiple providers.

1. SOURCED FACTS: List facts with explicit sources (URLs, dates, version numbers). Group by topic. Mark source as [web], [training-data], or [inferred].
2. INFERENCE: Provider claims without explicit sourcing. Flag as inference. Include reasoning.
3. DISAGREEMENTS: Provider claims that contradict each other. Surface with ⚠ and list all positions.
4. STALENESS RISK: For each non-web-sourced claim, note training cutoff vs claim recency. Flag claims about post-2025 events sourced only from training data.
5. SYNTHESIS: Unified position with confidence level (high/medium/low) per major claim.

Be terse. No preamble. Markdown headers.
```

## Invocation pattern

CC constructs this command for the user's research query:

```bash
# 1. Write the user's research question to a tmpfile
echo "<USER QUESTION HERE>" > /tmp/multi-research-prompt.txt

# 2. Write synthesis instructions to a tmpfile (the block above)
cat <<'EOF' > /tmp/multi-research-synth.txt
Synthesize current-facts research from multiple providers.
... (full block from above) ...
EOF

# 3. Fan + synthesize
bash ~/.claude/scripts/multi-ask.sh \
    -p claude,gemini,codex \
    -s \
    -P /tmp/multi-research-synth.txt \
    -t 240 \
    -f /tmp/multi-research-prompt.txt
```

If gemini quota exhausted today, swap `-p claude,gemini,codex` → `-p claude,codex` and prepend the staleness-risk caveat to the output.

## Output shape

Present the synthesis directly. Lead with SOURCED FACTS, then DISAGREEMENTS (if any), then SYNTHESIS recommendation. Cite the multi-ask run ID and output directory at the bottom for the audit trail.

## Exit code handling

- `0` → present synthesis as-is
- `3` → partial provider success: present synthesis, prepend a `⚠ Partial fan` note listing which providers failed
- `4` → synthesis failed: present the concatenated raw responses with a `⚠ Synthesis failed` header
- `2` → all providers failed: report failure to the operator with the log path for debugging
