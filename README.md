# 529kit

> When the cloud says 529, your machine keeps working.

A local AI **fallback kit**: [Ollama](https://ollama.com) + a small open-weights model + the [Hermes agent harness](https://github.com/NousResearch/hermes-agent), pre-wired, pre-drilled — and honest about what a 20B model can and cannot do.

`529` is the HTTP status Anthropic returns when it's overloaded. It has become shorthand for *"my AI assistant is down and half my workflow with it."* This kit is the plan for that moment — and for planes, blackouts, and networks where the cloud can't reach you at all.

**Core philosophy: a fallback you haven't drilled is a hope, not a plan.**

## Quickstart

```bash
git clone https://github.com/velesnitski/529kit && cd 529kit
./install.sh     # ollama + model + hermes (each step skipped if already present)
./doctor.sh      # health check: server, model, RAM, context, harness
./drill.sh       # rehearse the outage NOW, while the cloud is still up
```

When the cloud actually goes down:

```bash
hermes --in <your-project-dir>       # interactive agent, fully local
hermes -z "your question" --in <dir> # one-shot
```

## What's inside

| File | Purpose |
|------|---------|
| `install.sh` | Idempotent setup: Ollama, model pull, Hermes |
| `doctor.sh` | 30-second health check you can run any time |
| `drill.sh` | The differentiator: timed cold-start + warm run + end-to-end agent test, **before** you need it |
| `runbook.template.md` | Fill-in outage runbook — keep it on disk, not in the cloud |
| `mcp/` | Wire your MCP servers into the local agent without leaking secrets |
| `prompts/` | Prompt scaffolding that small models actually need |
| `lane-claude.sh` | Lane 2b in one command: local server up, key caught, Claude Code launched |
| `docs/claude-code-local.md` | Lane 2b: keep using Claude Code itself, on a local model; Unsloth or Ollama |
| `bench/l1bench.py` | Eight outage-grade tasks graded by code, for any OpenAI-compatible endpoint; run it per candidate model |
| `docs/qwen4-one-model.md` | One resident model for both lanes on plain llama.cpp: scores, the speed-against-swap trade-off, three traps |
| `bench/swap-guard.sh` | Stops a model server when swap grows past a limit (macOS); run it next to any unmeasured load |
| `docs/decision-models.md` | Lane 3: local decision models (`/v1/systemone`), measured: where they pay and where they don't |
| `bench/systemone_test.py`, `hooks/shadow-gate.sh` | The 25-case smoke test and the shadow gate from that doc |

## Pick a model for your RAM

| RAM | Model | What to expect |
|-----|-------|----------------|
| 8 GB | `llama3.2:3b`, `qwen3:4b` | drafts and one-liners only |
| 16 GB | `qwen3:14b` | decent drafts, light tool use |
| 24 GB | `gpt-oss:20b` *(default, reference setup)* | solid L1 work, verified below |
| 48 GB+ | `gpt-oss:120b`, `qwen3:32b` | approaching junior-cloud quality |

*(Model names as of 2026-09; check `ollama search` for current tags.)*

Measured on the reference machine with `bench/l1bench.py` (2026-10-14): `gpt-oss:20b` 8/8 in 74 s,
`gemma-4-26B` 7/8 in 191 s at the same tokens per second. But gemma is the one that survives Hermes
with MCP tools (10/10 against gpt-oss's 0/10), so pick by lane, not by score:
gpt-oss for Claude Code and direct questions, gemma for the Hermes lane. Details in
`docs/claude-code-local.md`.

**One model for both lanes (2026-12-07).** `Qwen4-35B-A3B` at 3-bit on plain llama.cpp is the first
model we measured that passes every lane: 8/8 on the L1 bench, 7/10 strict on Claude Code
extraction, 8/10 strict under Hermes. On 24 GB it has no setting that is both fast and gentle on
memory: fully on the GPU it is the fastest of the three and costs 2 to 4 GB of swap; with part of
its weights off the GPU, swap stays flat and it is two to four times slower than the two above. The
reference machine now runs it alone, in the slower setting by default. Numbers, flags and what was
not tested: `docs/qwen4-one-model.md`.

## The honest ceiling

This section is the part most local-AI guides skip. Field-tested on `gpt-oss:20b` (M4 Pro, 24 GB), driving real MCP tools:

**Reliably works:**
- Drafts, translations, summaries, shell one-liners, single-file edits
- Fixed tool-calling scenarios **with scaffolded prompts** (see `prompts/`)
- Extracting and organizing facts returned by tools — accurately

**Reliably fails:**
- Unscaffolded tool calls — it invents argument names, hits a validation error, and dies without recovering
- Noticing that data contradicts itself (it trusts tool output literally)
- Making a follow-up call the task didn't explicitly ask for — i.e. actual investigation

Treat it as a **capable L1 operator, not a detective**. Scope your outage plans accordingly: triage locally, investigate when the cloud is back.

## The three-tier plan

1. **Tier 0 — don't switch yet.** Check the provider status page; most 529 windows are minutes. Try a smaller cloud model tier first.
2. **Tier 1 — a second cloud.** An Anthropic outage is not an internet outage. A single OpenRouter key in `hermes fallback add` gets you frontier-class quality from other providers. Cheap, ten minutes, do it once. Two lessons from field-testing this tier:
   - **Reputation is not availability.** Our on-paper favorite `:free` model returned HTTP 429 on every attempt while an unhyped one answered correctly in 3.5 s. Pick your fallback model by drilling it (`KIT529_CLOUD_MODEL=<model> ./drill.sh`), not by leaderboard.
   - **`:free` endpoints may log and train on your prompts.** Anything sensitive stays on the local tier or paid models; the free tier is for drafts and generic code.
3. **Tier 2 — this kit.** Works when *every* cloud is gone: total outage, air travel, blackout, network cutoff. Two local lanes:
   - **Hermes** (reference): the MCP lane — wire a read-only server, drilled scaffolds.
   - **Claude Code on a local model** (`docs/claude-code-local.md`): your daily harness, unchanged, over an [Unsloth](https://unsloth.ai) server, or over Ollama alone with the context raised. Why it earned a lane: on our fixed extraction bench the *same* 20B scored **0/10 through Hermes (15 attempts) and 9/10 through Claude Code** at the same ~15–16k tokens of harness context. Harness quality, not weight, is what sinks small models — the lane doc has the numbers and the gotchas (disable MCP, one slot, attribution header off).

   - **Decision models** (`docs/decision-models.md`): a third kind of lane, for triage rather than text. Measured: mail and alert labels in about a second each, offline; a negative result on code review, where the pre-filter saved 2 % and lost 60 % of the findings.

## Ground rules learned the hard way

- **Drill before the jump.** Every component must fail closed, and you want the cold-start number (a 13 GB model takes ~a minute to load) *before* the incident.
- **The runbook must survive the outage it describes.** Keep it as a plain file on disk. If your only copy of "what to do when the AI is down" lives in the AI — you don't have a runbook.
- **Small models get scaffolding, not trust.** Exact tool names, exact argument names, explicit output format — in the prompt, every time.
- **Security gates live server-side.** Read-only enforcement belongs in the MCP server (env flag), never in the model's good intentions. See `mcp/README.md`.

## FAQ

**Why Hermes?** It's the reference harness for the MCP lane — self-contained installer, MCP support, works against any OpenAI-compatible endpoint. But the harness is a *choice with measurable consequences*: the same 20B model scored 0/10 through Hermes and 9/10 through Claude Code on an identical agentic task (see `docs/claude-code-local.md`). The kit's ideas (drill, scaffold, server-side gates) are harness-agnostic; your harness pick is not.

**Why not just use a bigger model?** RAM math. The table above is what actually fits next to your browser and IDE.

**Verified reference setup:** Ollama 0.32.x, Hermes 0.20.x, `gpt-oss:20b`, macOS (Apple Silicon, 24 GB). Linux should work; scripts print what they're doing so drift is debuggable. The one-model setup in `docs/qwen4-one-model.md` was verified on the same machine with llama.cpp build `b13045` and Hermes 0.20.x.

## License

MIT
