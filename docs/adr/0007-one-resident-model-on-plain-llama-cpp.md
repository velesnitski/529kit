# ADR 0007: One resident model on plain llama.cpp; a swap guard; a third engine for the lane script

Date: 2026-12-07
Status: accepted

## Context

Since ADR 0006 the kit has recommended two resident models, one per lane, because no model passed
both the Claude Code and the Hermes test. Qwen4-35B-A3B was released on 2026-12-03. The llama.cpp
bundled with Unsloth and with Ollama on the reference machine predates it, and Ollama's only
practical tag for it does not fit 24 GB.

We ran it through the kit's existing tests on a plain `llama-server` build and measured swap for
all three models (`docs/qwen4-one-model.md`).

- It passes every lane: 8/8 on the L1 bench, 7/10 strict on Claude Code extraction, 8/10 strict
  under Hermes, with the same scores on a second pass.
- Fully on the GPU it is the fastest of the three and costs 2 to 4 GB of swap under a desktop
  load. With part of its expert weights off the GPU, swap is flat and it is two to four times
  slower than the old models.
- The widely published low-memory flags disabled llama.cpp's own fitting and were the slow path.
- Disabling thinking on the server made every Claude Code request fail.

## Decisions

1. **`KIT529_ENGINE=llamacpp` in `lane-claude.sh`.** A plain `llama-server` on the usual port, no
   key, thinking capped with `--reasoning-budget`, extra flags from `KIT529_LLAMA_FLAGS`. It serves
   Claude Code and Hermes from one process. Unsloth stays the default engine so existing setups do
   not change.
2. **`bench/swap-guard.sh`.** Stops a model server when swap grows past a limit. It joins the
   drill: an unmeasured placement is run under the guard first.
3. **The reference machine moves to one resident model**, Qwen4 with `--n-cpu-moe 20` by default
   and the full-GPU setting as an explicit choice. The README's model table says what that costs.
4. **The two-model advice stays documented.** gpt-oss remains the fast option with no swap cost,
   gemma the faster one under Hermes. Readers with other hardware or priorities should still be
   able to pick them.

## Consequences

- Three engines for lane 2b. The new one has the fewest moving parts (no key, no variant) and the
  most manual setup (bring your own binary and GGUF).
- The kit now recommends a model that is days old. The doc says so and lists what was not tested.
- On the reference machine agent tasks get slower by default in exchange for one lane to maintain.
  That is a preference, recorded as one, not a measured win.
- `install.sh` and `doctor.sh` still set up and check the Ollama path only.
