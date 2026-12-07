# One resident model for both lanes: Qwen4-35B-A3B on plain llama.cpp

Until now the kit's advice was per lane: `gpt-oss:20b` for Claude Code and direct questions,
`gemma-4-26B` for Hermes with MCP tools, never both in memory. Qwen4-35B-A3B (Apache 2.0, released
2026-12-03) is the first model we measured that passes every lane's test. This page records what it
took to run it on 24 GB, what it costs in memory, and where it is slower than the models it
replaces.

Measured 2026-12-07 on the reference machine (M4 Pro, 24 GB), four days after the model's release,
with llama.cpp build `b13045`. Most tests ran twice; treat the numbers as one machine on one day.

## Results

`UD-IQ3_XXS` GGUF (16.0 GiB of weights, plus a 10.7 GiB lookup table that stays on disk). The
machine was under a normal desktop load: an IDE, a chat client and a dozen-plus agent sessions.

| Test | Qwen4, fully on GPU | Qwen4, `--n-cpu-moe 20` | gpt-oss:20b | gemma-4-26B |
|---|---|---|---|---|
| `bench/l1bench.py` | 8/8 in 24 s | 8/8 in 114 s | 8/8 in 68–74 s | 7/8 in 191–203 s |
| Claude Code, three-step tool task | correct, 86 s | not run | correct, 61 s | not run |
| Claude Code, 10-field extraction | 7/10 in 118 s | 7/10 in 472 s | 9/10 in 213 s | 7/10 in 226 s |
| Hermes, 10-field extraction | did not finish (swap) | 8/10 in 385 s and 639 s | 0/10 | 10/10 in 336 s |
| Swap growth while loaded | +2.0 to +4.2 GB | flat to +0.3 GB | none seen (4K context) | +1.3 GB |

- Extraction scores are strict. Every Qwen4 miss was a wording difference with the right value,
  the same pattern gemma shows on this bench.
- The scores reproduced exactly on the second pass (8/8, 7/10, 8/10). The times did not: the
  Hermes run took 385 s and then 639 s on the same setting.
- The L1 run on the GPU had thinking off; the `--n-cpu-moe 20` run had thinking capped at 400
  tokens, which accounts for part of that gap.
- gpt-oss and gemma extraction numbers are from the earlier benches (2026-09-14, 2026-10-14).

## The trade-off

On 24 GB there is no setting that is both fast and gentle on memory.

- **Fully on the GPU** it is the fastest of the three models: about 30 tokens per second out,
  85–310 in. Loading it cost 2 GB of swap on a quiet desktop and 4.2 GB with a browser open.
  The guard below stopped two Hermes runs for that reason.
- **With the experts of 20 of 40 layers kept off the GPU** swap stays flat, and it is two to four
  times slower than the old models on agent tasks.

In a real outage the cloud agent sessions that fill the machine are idle and can be closed, which
gives the fast setting more room than it had in these tests. That is an argument, not a
measurement.

## Three things that cost time

**1. The published low-memory flags were the slow path here.** The usual advice for this model is
`--load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU`. With `-ot` set, llama.cpp skips its
own fitting of the model to free memory (the log says so: `tensor_buft_overrides already set by
user`). On this machine those flags gave about 30 tokens per second of prompt reading whatever
else we changed. Claude Code's system prompt is about 12,900 tokens, so the first answer took eight
minutes. With no memory flags at all, llama.cpp kept the lookup table on disk by itself and read
prompts at 230–310 tokens per second. Start with the defaults; add `--n-cpu-moe N` if swap moves.

**2. "Thinking off" breaks Claude Code.** Claude Code asks for maximum reasoning effort. Qwen4's
chat template raises an error when thinking is disabled and an effort is requested, so with
`--reasoning off` every request returned HTTP 500 and Claude Code retried in silence. Disabling
thinking on the client side did not stop the request. `--reasoning-budget 400` works: thinking
stays on and is capped.

**3. A model that does not fit does not fail.** It loads, answers, and pushes everything else into
swap. `bench/swap-guard.sh` watches swap and stops the server at a limit you choose. Run it next to
any placement you have not measured.

## Run it

```bash
# a llama.cpp build from 2026-12-04 or later, and the GGUF (two files, keep them together)
KIT529_ENGINE=llamacpp \
KIT529_LLAMA_SERVER=/path/to/llama-server \
KIT529_GGUF=/path/to/Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf \
KIT529_LLAMA_FLAGS="--n-cpu-moe 20" \
./lane-claude.sh                    # add --server-only for the Hermes lane

./bench/swap-guard.sh 1500 &        # in another terminal, before the first load
```

- No key: llama-server accepts any bearer value. If Hermes already points at
  `http://localhost:8888/v1`, it works unchanged.
- Drop `KIT529_LLAMA_FLAGS` for the fast setting, after closing what you can.
- Context is 32K by default (`KIT529_LLAMA_CTX`). Claude Code's prompt plus a 32 KB document used
  about 21K.
- Neither Ollama nor Unsloth is involved. Ollama's own tag for this model is a 37 GB 4-bit build,
  which is too large for 24 GB.

## What this does not show

- Hermes driving real MCP tools. The Hermes test here is file extraction.
- Anything about the model at higher precision, or on a machine with more memory.
- Stability over time. The model, its llama.cpp support and the build used are days old.
- A fair swap figure for gpt-oss: Ollama ran it at a 4K context, the others at 32K.

## Disk

One model does not save space: 27 GB for Qwen4 against 13 GB + 14 GB for the two it replaces. The
gain is one launcher, one set of flags and one thing to drill.
