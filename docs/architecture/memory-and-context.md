# Memory and context

Covers request section 5. Friday has no long-term memory of its own. It manages the owner's: the Obsidian vault and claude-mem are the long-term stores, read in layers and written only through approved proposals. Friday's SQLite holds working memory and operational history only (principle PR4, D2).

## Kinds of memory

| Kind | Where it lives | Lifetime | Who writes it |
|---|---|---|---|
| Short-term conversation | Friday SQLite: `turns` (last 4 verbatim are used), `summaries` (rolling, at most 400 tokens), `task_state` (at most 300 tokens) | until the owner purges conversations (`friday conversations purge`) | core code; the summary by a separate `haiku` call |
| Long-term memory | the vault (decisions, lessons, project state, career notes) and claude-mem (what happened in AI sessions) | owned by those systems | the owner and his tools; Friday only through approved proposals |
| Project context | vault hubs (status, Handoff, `repos:`), git logs, claude-mem `work_state` | owned by those systems | Friday never writes `work_state` or commits |
| Preferences | process settings, `module_settings`, the owner's preferences store (proposed, ADR-020) | until changed | the owner only |
| Task history | `task_state` per conversation; proposals and run rows | proposals and conversations until purged; traces by D17 | core code from tool calls and proposals, never from model prose |
| Agent execution history | `traces`, `spans`, `payloads`; run rows; `audit_log` | payloads 7 days work, 30 days personal (D17); metadata indefinitely; audit append-only | the trace recorder, approval service, bridge |

## Working memory

- Each request is a fresh `query()` (ADR-11). Friday owns conversation memory and does not use SDK `resume`.
- Input order: system prompt, then one `<data source="conversation">` envelope holding the rolling summary, the task state and the last 4 turns, then the new message.
- The summary is written after each turn by one small `query()` on the `summary` role's model (default `haiku`, from the request's snapshot, ADR-026) with no tools, after the response has been sent, so it stays off the latency path. The next request of the conversation waits in the queue until it is written. Its tokens are traced and counted in the request total. A summary that times out (30 s) keeps the previous summary and marks it stale.
- Task state rows (`open`, `done`, `waiting_approval`) are updated by core code from tool calls and proposals.
- Older turns live only in the summary and the trace store.
- Trust (built in L4): every summary, task-state row and turn stores the highest data class and the lowest trust level of what went into it. The envelope carries those labels. The conversation's data class is the highest class it ever contained, and the work-to-Personal write refusal checks that class (D11).

### Context budget for a local model (L22, ADR-027)

Planned. The local window is 16,384 tokens, set per request. The budget is for the largest single turn; the 12,000-token typical request is a total over all turns and does not apply here. The values are a Design call.

| Item | Claude | Local |
|---|---|---|
| System prompt | 1,500 | 1,500 |
| Tool schemas | 2,500 | 2,500 |
| Summary and task state | 700 | 700 |
| Last 4 turns | no cap today | 1,500, oldest trimmed first |
| New message | no cap today | 500 expected |
| Tool results | 6,000 | 4,000 |
| Reserved output, including any thinking | provider default | 2,048 |
| Total | | 12,748, leaving 3,636 for intermediate turns and estimate error |

The estimate (characters divided by 3.5) runs before every local turn. When the prompt does not fit, tool results are trimmed first, then old turns; the system prompt and the new message are never trimmed; if it still does not fit, the request ends with "too long for the local model". A turn that ends because the output budget ran out is shown as cut off, and a tool call in it is never run.

## Integration with the Obsidian vault

Read path (ADR-6): read-only file access through `VaultReader` (`vault_fs`) over a read-only bind mount at `/vault`, in four layers:

1. Metadata: the generated `INDEX.md` and frontmatter of candidate notes (`type`, `id`, `status`, `created`, `tags`, project or area links, `repos:` on hubs).
2. Summary: first paragraph plus the heading list.
3. Sections: the requested headings only (for example `## Handoff`).
4. Full note: only with `full=true`, still capped by `max_result_chars`.

`knowledge_search(query, types?, project?)` ranks by title, tag and frontmatter match (no embeddings at the current vault size). `knowledge_read(path, layer, sections?)` returns one layer. Paths are canonicalized, kept under the vault root, never `.git` or `.obsidian`. Personal and Work folders are both readable (D4). Each note is labelled by `vault_git.py is-work <path>` through the companion, cached per path. Inbox captures never appear in `INDEX.md`, so `knowledge_search` also lists the inbox folder directly.

Write path (D7, D16): new notes only in the MVP (capture, decision, lesson), through the companion's `vault_scan` and `vault_write` operations. The flow is in [tasks-and-workflows.md](tasks-and-workflows.md) (approval-required tasks). After a verified write of a decision or lesson, the same execute step runs `vault_git.py index`. Commits stay with the owner's end-of-day command. Edits to existing notes arrive with knowledge write-back (L13).

Hub lookup: `vault_git.py hub-for <repo path>` maps a repo to its hub; `is-work <path>` decides the data class.

## Integration with claude-mem

Access path (ADR-7): a `ClaudeMemClient` adapter over the local worker on `127.0.0.1:37700`, reached only through the companion, which proxies a fixed set of read routes (`mem_search`, `mem_timeline`, `mem_get`, `work_state_read`, `mem_health`). The claude-mem MCP server is not passed to the SDK, because that would expose all its tool schemas and skip the envelope and the class labels.

Retrieval follows claude-mem's own three steps: `memory_search(query, project?)` returns ids and titles, `memory_timeline(anchor)` gives context around one hit, `memory_get(ids)` fetches chosen records, at most 10 per call. Each record is labelled by `is-work` on its project path (A4); a record without a usable project field is labelled work.

`work_state` lives in one place, the projects module (L9), and is read through the MCP endpoint, because the listed HTTP routes do not expose it (unverified, checked in L9).

Writes (D9): no claude-mem writes in the MVP. From L13 Friday proposes one short outcome record for `/api/memory/save`, built from server templates over structured fields, redacted by Friday first, and every save needs approval. Full-setup runs load the owner's claude-mem plugin and record like his normal sessions, so Friday saves nothing for them (A16).

Contract checks (D8): CI uses synthetic fixtures written to the shapes observed locally; `make contract` (local only) parses live responses into the same models (A3).

## Diagram: memory and context flow

```mermaid
flowchart TD
  Msg["New message"] --> Asm["Context assembly"]
  Sum[("summaries")] --> Asm
  TS[("task_state")] --> Asm
  Turns[("last 4 turns")] --> Asm
  Asm -->|"data envelope with class and trust"| Lean["Lean agent"]
  Lean -->|"tool calls"| VaultT["Vault tools: 4 layers"]
  Lean -->|"tool calls"| MemT["claude-mem tools: 3 steps"]
  VaultT -->|"untrusted, labelled"| Lean
  MemT -->|"untrusted, labelled"| Lean
  Lean --> Reply["Reply and widgets"]
  Reply --> SumCall["Summary call on haiku"]
  SumCall --> Sum
  Lean -->|"proposal only"| Write["Approved vault write"]
```

## Where each kind of information belongs

| Information | Conversation context | Long-term memory (claude-mem) | Obsidian vault | Project and task tracking | Friday app storage (SQLite) |
|---|---|---|---|---|---|
| The current request and last 4 turns | yes, verbatim | no | no | no | `turns` |
| Rolling summary of older turns | yes, in the envelope | no | no | no | `summaries` |
| Open actions of this conversation | yes, task state | no | no | no | `task_state` |
| Decisions, lessons, project state, career notes | only the retrieved slice, labelled | no | yes, source of truth | no | reference cache only, disposable |
| What happened in past AI sessions | only the retrieved slice | yes, source of truth | no | no | reference cache only |
| Open development tasks | only the retrieved slice | `work_state` is the source | no | `work_state`, Jira from L14 | nothing |
| Code and commits | only the retrieved slice | no | no | git is the source | nothing (live `git log`) |
| Tickets (L14) | only the retrieved slice | no | no | Jira is the source | reference cache, TTL 2 min |
| Calendar and email (L16, L17) | only the retrieved slice | no | no | the provider | reference cache, TTL 5 min |
| Claude Code session state | status lines only, never permission content | no | no | no | session rows and hook-event log (allowlisted fields, 7 days) |
| Run output | excerpt only when the owner asks, untrusted | the run records itself (A16) | through a proposal if worth keeping | no | run row with a redacted excerpt, at most 4,000 characters |
| Traces, approvals, audit, boards, settings | no | no | no | no | yes, Friday is the owner |
| Owner preferences | applied as settings, not as prompt text | no | stable facts about the owner may live in vault notes | no | settings (ADR-020, proposed) |
| Links between decisions, tasks, runs, commits, tickets (L13) | references only | no | durable links in a note's `## Links` section, by approved edit | no | derived `links` index, rebuildable |

The reference cache is operational state: disposable, never authoritative, never shown without its source stamp, safe to delete at any time. If a source is unreachable, a cached item is shown only with "stale, from <time>".

Work note content never leaves the vault except into the model request, Friday's SQLite on the `friday-data` volume (traces, cache, conversations, boards, proposals) and the lean agent's transcripts on the same volume, under the retention rule (D17). Friday adds no copy that would sync.

## Stale, conflicting and duplicate information

- Stale: a vault note with `status: superseded`, a hub whose Handoff is older than 14 days while its repos have newer commits, a cache entry whose source version changed. Stale items are flagged on the widget.
- Conflicts between the vault and claude-mem are out of the MVP (D9) and arrive in L13. Until then Friday shows both records with their dates and does not judge.
- Duplicates: before drafting a new note, `knowledge_search` runs on the title. If a note exists, Friday shows it and drafts the dated `## Update` text in the conversation for the owner to apply himself.

## Linking (L13)

References are typed strings: `vault:<note id>`, `git:<repo>@<sha>`, `run:<run_id>`, `jira:<key>`, `work_state:<list>/<item>`. Links come from evidence Friday already sees (a brief that cites a decision id, a commit message naming a note id or ticket key, a run whose result lists its commits, a work_state item mapped to a hub through `hub-for`). They are kept in a derived `links` table that can be rebuilt and deleted at any time. A durable link is proposed as an approved edit of the note's own `## Links` section. In the MVP only a run's `brief_sha256`, conversation and request trace are linked.
