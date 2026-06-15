---
name: multi-prior-art
description: Pre-build discovery — "has anyone already solved this?" Fans the problem statement to gemini (web search for existing solutions) + claude (synthesis of approaches) + codex (code-search bias for libraries). Synthesis ranks existing solutions by maturity and stack fit, then estimates NIH risk. Use BEFORE starting implementation of a new feature to avoid reinvention. Triggers on "what should I use for X", "is there a library that does Y", "should I build or buy Z", or when the operator describes a feature they are about to build.
---

# multi:prior-art — Pre-build discovery

## When to use this skill

- The operator is about to build a feature and you want to surface existing alternatives first
- "What should I use for X?" / "Is there a library for Y?" / "Has anyone solved Z?"
- NIH-risk audits before greenfield work (e.g. a Kotlin Multiplatform app, a Python MCP server, a distribution/packaging tool, a caregiver-UX app, obscure game-mod scripting, legacy bytecode decompilation)
- NOT for: open research without a specific build target (use `multi:research`), architectural decisions where alternatives are already known (use `multi:decide`)

## Fan pattern

Providers: **claude + gemini + codex** (3-way). Each provider gets the same problem statement but with different framing emphasis.

If gemini quota exhausted, fall back to `-p claude,codex` (note: weaker discovery — flag in output).

## Synthesis instructions

```
Synthesize prior-art discovery from multiple providers.

1. EXISTING SOLUTIONS: List each by name with URL/repo + 1-line description. Group by maturity: PRODUCTION-READY / EXPERIMENTAL / ABANDONED.
2. STACK FIT: For each, evaluate fit against your stack — e.g. Kotlin Multiplatform, Python+FastMCP, PowerShell (automation), Flash AS2 (obscure game-mod scripting), Papyrus (game scripting). Only mention stacks relevant to the problem.
3. NIH RISK: Estimate cost-gap between "adopt existing" vs "build from scratch". HIGH NIH-RISK = small gap (adoption clearly better). LOW NIH-RISK = large gap (custom build defensible).
4. RECOMMENDED PATH: One of {adopt-X, fork-X, learn-from-X-then-build, build-from-scratch}. One-line rationale.
5. RED FLAGS: License issues, abandoned maintenance, unmaintained dependencies, security history.

Be terse. No preamble. Markdown headers.
```

## Invocation pattern

```bash
echo "<PROBLEM STATEMENT: what you are about to build>" > /tmp/multi-prior-art-prompt.txt

cat > /tmp/multi-prior-art-synth.txt <<'EOF'
Synthesize prior-art discovery from multiple providers.
... (full block from above) ...
EOF

bash ~/.claude/scripts/multi-ask.sh \
    -p claude,gemini,codex \
    -s \
    -P /tmp/multi-prior-art-synth.txt \
    -t 240 \
    -f /tmp/multi-prior-art-prompt.txt
```

## Output shape

Lead with RECOMMENDED PATH (the actionable answer). Then EXISTING SOLUTIONS table. Then RED FLAGS if any. Synthesis run ID at bottom for audit.

## Exit code handling

Same as `multi:research` (see that skill's Exit code handling section).
