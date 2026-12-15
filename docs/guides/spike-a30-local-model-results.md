# Spike A30 results: a local model on this PC

- Date: 2026-12-16
- Audience: the owner and whoever builds layer L22 (local models).
- Spec: the pass values are in the [model provider assessment](../specs/2026-12-15-friday-model-provider-assessment.md), section 10, phase 0, and in [implementation-checklist.md](../architecture/implementation-checklist.md) (spike table, A30).
- Data: all prompts and tools were synthetic. Figures are from the spike's report. Only one first-load timing (43.98 s) is saved in the raw output; the restart file also holds an unlabelled second value of 3.03 s. From the report only: the Ollama version, the image's default user, the empty `/tmp`, the generated key, the mmap log line and the 44 to 50 s range over three runs. The 3,800 and 9,000 token reads are target sizes, not measured.

## Verdict

The owner accepted A30 as a pass on 2026-12-16, **on two conditions**. It was not a clean pass: the first load after a server start took 44.0 s, over the 30 s limit.

1. Friday preloads the model when the local-models stack starts.
2. L22 retests the first load after a server start.

Only candidate 1 (`qwen3.5:4b-q4_K_M`, as shipped) ran. Candidate 2 and the text-only build were not needed and not run.

## Setup

| Item | Value |
|---|---|
| Ollama | 0.40.22 |
| Image | `ollama/ollama@sha256:d7edb5650ebf7affccf385e66c64dd65c73bb4d49b8d56f9d1250f5873ffcc06` |
| Model id | `d8b0f5e9760c` (`qwen3.5:4b-q4_K_M`) |
| Context | 16,384 tokens, set per request |
| Settings | `OLLAMA_NO_CLOUD=1`, `OLLAMA_NUM_PARALLEL=1`, `OLLAMA_MAX_LOADED_MODELS=1`, `OLLAMA_MAX_QUEUE=8` |
| Container | 8 GB memory limit, internal network, no published port |

## Results against the pass values

| Check | Pass value | Result | Met |
|---|---|---|---|
| GPU | 100% GPU at 16K with the desktop running | Passthrough works. 100% GPU in 259 of 259 loaded samples. About 1,156 MiB VRAM free at the lowest reading; the model cost about 4.2 GiB. The predicted CPU spill did not happen. | yes |
| Tool choice | at least 18 of 20, none printed as text | 18 of 20, exactly the minimum; 0 printed as text. Misses: one omitted `project` argument, one wrong tool (`vault_search` instead of `show_widget`). The first tool prompt took 23.98 s against about 1 s for the other 19; cause unknown. | yes, at the limit |
| Schema output | 10 of 10 with one retry | 10 of 10 valid against the schema, one retry allowed. With thinking off, 2 of the 10 accepted outputs had corrupt values, which the check did not test (for example `},{` instead of 20 min, and `{int}40` instead of 40). First try: 8 with thinking off, 7 with it on. With thinking on, 3 of 10 first tries used the whole 2,048-token output budget and returned empty content. | yes |
| 12,000-token prompt | warm first token at most 5 s (p50); cold at most 30 s | 12,014 tokens. Warm p50 3.96 s, max 4.27 s (n=8). After a model unload p50 6.3 s, max 8.9 s (n=5). | yes |
| First load after a server start | at most 30 s | **44.0 s** on a very short prompt. The 44 to 50 s range over three runs is from the report only; one timing (43.98 s) is saved. | **no** |
| Multi-turn tool run | p50 at most 60 s, none over 120 s | p50 3.5 s, max 4.7 s, 10 of 10 complete. | yes |
| Cold summary | under 25 s | p50 8.7 s, max 9.0 s (n=5, after an unload). Speed only; quality not assessed. | yes |
| `work-historian` shape | under its 60 s limit | p50 4.9 s (target read of about 3,800 tokens) and 6.4 s (about 9,000, a target size, not measured); max 10.9 s. | yes on time |
| Oversized prompt | an error, never a silent cut | HTTP 400 with `truncate: false` and `shift: false`. With the default flags the old turn of a 19.9k history was dropped silently (gap G5 confirmed). | yes |
| Non-root | hard pass (D19) | The image defaults to root but runs as uid 10001 with a read-only root, all capabilities dropped and `no-new-privileges`. Writable: the models volume and `~/.ollama` (a generated key). A tmpfs `/tmp` was mounted and stayed empty; running without it is untested. | yes |

## Findings that change the plan

- **First load.** The cause is unknown. Candidates to test in L22: Docker Desktop disk reads, and the 8 GB container memory limit (the log reported mmap disabled because of host memory pressure). This is why the owner's conditions exist.
- **Counting.** The `work-historian` run named the right top ticket 10 of 10 times, but every commit count that can be read in the saved answers was wrong (for example 43 against a true 74, and 53 against 180). The check scored only time and the ticket. Consequence: `work-historian` and anything that counts stay on Claude unless the phase 4 eval shows otherwise, and numbers should come from tools, not from the model.
- **Thinking.** With thinking on, a turn can spend its whole output budget on thinking and return nothing. Thinking is off by default, and an empty reply that ends with `length` is a failed turn, not an answer (ADR-027).
- **Values.** Schema validation alone does not catch wrong values: the accepted outputs included corrupt numbers, and some generated notes were invented or wrong ("approximately 7 seconds" for four steps that add up to 685 s, and "production deployment requires manual approval", which the prompt never said). Structured output needs a value-correctness check as well.
- **Slow first tool prompt.** The first tool prompt took 23.98 s against about 1 s for the other 19. The cause is unknown and the first real tool request needs testing in L22.
- **Margin.** Tool choice sits exactly on the pass value, so the phase 4 eval, not this spike, decides whether any default changes.

## Not tested

Quality against Claude, voice contention, heavier desktop VRAM use, other Ollama versions, candidate 2, the text-only build, and the container without a tmpfs `/tmp`.
