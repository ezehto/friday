# Agent architecture

Covers request section 3. The runtime is hybrid (D12, ADR-13): a lean agent on the Claude Agent SDK (D1, ADR-1) answers quick requests and voice, one narrow subagent proves delegation, and work that needs the owner's own workflow is handed to Claude Code with his full setup.

## The three kinds of agent work

| Kind | What it is | Who controls it | MVP |
|---|---|---|---|
| Lean agent (the orchestrator agent) | A fresh SDK `query()` per request in the container, with Friday's system prompt and only Friday tools | Friday: prompt, tools, budgets, approvals, traces | yes (L4) |
| Subagent | Friday's own narrow agent, declared in a module manifest, run as a nested `query()` with read and draft tools only | Friday | one, `work-historian` (L9) |
| Full-setup run (handoff) | The owner's Claude Code with his settings, instruction files, skills, plugins, hooks, MCP servers and custom agents, working in an allowlisted repo | The owner's own settings and permission rules; Friday adds outer controls only (principle PR2) | yes (L10) |

A full-setup run is not a subagent. Friday gives it a brief, starts it after a one-click approval, watches it from outside and treats its output as untrusted text. It is never nested inside a lean request: `claude_handoff` returns as soon as the run has started, and the result arrives later as an event.

## Lean agent options

Per request (verified 2026-11-20 from the SDK docs; re-check against the pinned version before coding):

| Option | Value | Why |
|---|---|---|
| `system_prompt` | Friday prompt from `prompts/main.md` (replaces the default) | owned, versioned, budget-tested (1,500 tokens) |
| `setting_sources` | `[]` | no user or project settings, no project instruction files |
| `cwd` | `/data/sdk-cwd`, an empty directory | no repo files around the CLI |
| env | `CLAUDE_CODE_DISABLE_CLAUDE_MDS=1`, `CLAUDE_CODE_DISABLE_ATTACHMENTS=1`, `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1`, `ENABLE_CLAUDEAI_MCP_SERVERS=false`, `ENABLE_TOOL_SEARCH=false`, `CLAUDE_CODE_MAX_RETRIES=1` (set in L4; the L3 plan's `ISOLATION_ENV` is unchanged; ADR-025), config directory `/data/claude` (A28) | removes instruction files, skill and subagent listings, auto memory, claude.ai connectors, deferred tool loading |
| `tools` | `[]` | no Bash, Read, Write, Edit, WebFetch, no built-in agent tool |
| `mcp_servers` | `{"friday": create_sdk_mcp_server(tools of enabled modules)}` | only Friday tools |
| `allowed_tools` | exact `mcp__friday__<tool>` list | extra layer behind the wrapper gate |
| `can_use_tool` | deny anything outside the request's allowlist | extra layer; the SDK does not call it for tools already in `allowed_tools`, so it never sees an exposed tool |
| `model` | the `main` role, default `sonnet` (ADR-10), named as `provider:model` (ADR-026) | |
| `max_turns` | 12 | bounds runaway loops |
| `include_partial_messages` | true | stream text to the page |

The authoritative gate is not an SDK option. The execution wrapper refuses any tool outside the request's allowlist, whichever runtime called, and traces the refusal (ADR-025); it arrives in L6, and L4 exposes no tools. The options above are the Claude runtime's extra layers. The runtime sits behind the provider-neutral `AgentRuntime` contract (ADR-025), and the result of spike A29 is an input to it: if D27 applies, `ClaudeSdkRuntime` becomes a client of the host process that runs the loop.

Isolation is by construction since D19: the container has its own Claude Code config directory and only the owner's credentials file is mounted (D25), so his plugins, hooks, instruction files and claude-mem capture cannot load. L4 still checks it (A11): the SDK init message, the baseline token count of an empty request, no new claude-mem observation after a request, and the transcript files under the container's config directory. If a plugin or hook still loads, L4 stops and the cause is fixed before L6.

A6 is decided in L4, before L6: if CLI spawn plus first token is above 1.5 s at p50, the fallback is one warm `ClaudeSDKClient` per conversation, which is a redesign (options fixed per client) (ADR-11). The fallback is limited by the amendment to ADR-011: SQLite stays the source of truth, the warm client is a disposable cache rebuilt from SQLite on a model switch or a changed allowlist or prompt, and if that cannot hold, the slower start is accepted.

## Request handling steps

| Step | What happens | Where |
|---|---|---|
| Understand the request | The request (typed, transcript or CLI chat) enters the orchestrator with the conversation envelope: summary (at most 400 tokens), task state (at most 300), last 4 turns, all labelled with class and trust | orchestrator, `core/context/` |
| Choose a capability | The lean agent sees every tool of every enabled module (ADR-12) and module workflow prompt fragments. It picks tools by their one-line descriptions. A `decision` span records the tools exposed and whether delegation was chosen, with the reason | runtime, tracing |
| Delegate when it pays | Calls `delegate(agent, brief)` under the delegation rule below | core `delegate` tool |
| Hand off when the owner's workflow is needed | Calls `claude_handoff(repo, brief, mode, session_id?)`, which creates a proposal | `claude_code` module |
| Run multi-step work | Within one request: up to 12 turns of tool calls. Across requests: proposals, run rows and task state carry the state, and the owner drives each next step ([tasks-and-workflows.md](tasks-and-workflows.md)) | orchestrator |
| Collect and validate subagent results | The subagent's output is validated against its Pydantic `output_schema` before the main agent sees it. One retry with the validator's error; then "work-historian failed: <reason>" and the main agent continues without it | core `delegate` |
| Respond | The final text leads with a one-sentence answer. The server takes the first sentence (capped at 200 characters) as the spoken line; the rest is shown as text. Board changes go through the widget validator. The summary call runs after the response is sent | orchestrator, widgets |

The model is told: if an answer is better seen than heard, put it on the board and say one short line; never read the board out; never fill an empty card with invented data; label sample data as sample.

## Diagram: orchestrator and agents

```mermaid
flowchart TD
  Req["Request: text, voice transcript or CLI chat"] --> Orch["Orchestrator: queue and context"]
  Orch --> Lean["Lean agent: SDK query"]
  Lean -->|"answer"| Tools["Module tools via registry"]
  Lean -->|"delegate"| Sub["Subagent: work-historian"]
  Sub --> SubTools["Read tools only"]
  Sub -->|"validated output"| Lean
  Lean -->|"hand off"| Prop["Handoff proposal"]
  Prop --> Owner["Owner confirms on companion page"]
  Owner --> Run["Full-setup Claude Code run"]
  Run -->|"events, result excerpt"| Orch
  Lean --> Resp["Reply line and widgets"]
```

## Direct versus delegate versus hand off

Routing (Design call in the design, carried):

| Request class | Route | Tool | Example |
|---|---|---|---|
| Facts Friday tools hold (vault, claude-mem, work_state, git log, session status) | answer | module tools | "What did we decide about the project-a ports?" |
| Large read with a small answer | delegate | `delegate` | "What did I work on last week?" |
| Read or explain code, review a change | hand off, mode `ask` | `claude_handoff` | "Review the webhook retry change in repo-a" |
| Change code, run tests or commands, write a document in a repo, use the owner's skills and agents | hand off, mode `task` | `claude_handoff` | "Add the missing retry test in repo-a" |
| Talk to a session the owner has open | message proposal | `session_message_draft` | "Tell the repo-a session to rerun the tests" |
| Vault commands (triage, end-of-day commit and the like) | not routed | none | Friday tells the owner to run them in his terminal. The end-of-day command commits the vault, and the vault is not an allowed repo. Friday writes new notes itself. |
| Research on the public web | not in the MVP | `research` module (L18) | "Compare two web frameworks for websockets" |

Delegate only if at least one holds and the task is not a single lookup:

1. The work needs a large read whose useful conclusion is small (rule of thumb: over 6,000 tokens of source for under 1,500 tokens of answer).
2. A module declares an agent for this capability.
3. Parallel independent reads would cut latency (post-MVP).

Never delegate a single tool call, a question already answered by the summary, or anything that needs approval. Subagents never act.

Handoff rules:

- Every handoff is a proposal the owner confirms on the companion page, including a read-only `ask` run (D23). The model and voice can only propose.
- A handoff carries a brief written by the lean agent (at most 1,500 tokens), a repo key from `repos.toml`, the mode, and optionally a session id to continue.
- A work-class conversation cannot brief a run in a repo the allowlist marks personal or public.
- The lean agent never loads the full setup into its own context. It sees one-line run events and, when the owner asks, the result excerpt as untrusted data (`claude_run_result`).
- At most one handoff per request, and none once a run result is in the request's context (S23, S24).
- Routing prompts are their own category in the eval set, including knowledge questions that must not be handed off (S27).

## Subagent contract

`AgentSpec` fields, declared in a module manifest:

| Field | Meaning |
|---|---|
| `name`, `purpose` | shown to the main agent in one line |
| `prompt` | file path, budget-tested (at most 800 tokens) |
| `tools` | subset of the owning module's read or draft tools; write and destructive tools are refused at registration |
| `model` | default `sonnet`, named as `provider:model` (ADR-026); `haiku` only after the eval in ADR-10 |
| `max_turns`, `timeout_s` | defaults 8 and 60 |
| `token_budget` | measured after the run and flagged when exceeded, not enforced during the run. Enforcement trigger: over budget in more than 10 percent of its runs over two weeks; then lower `max_turns`, then a stream watchdog that interrupts the run (A24) |
| `output_schema` | Pydantic model; the result is validated before the main agent sees it |

Mechanism: the core tool `delegate(agent, brief)` runs a nested `query()` with the agent's own prompt, tools and model and the main loop's isolation options. Timeouts nest: 60 s subagent, inside the 75 s `delegate` timeout, inside the 120 s request limit. The nested call gives exact per-subagent usage, its own timeout and its own trace span. If A1 fails in the L9 spike, there is no delegation in the MVP; SDK `agents=` is not a fallback, because it needs the built-in agent tool (contradicting `tools=[]`).

Context: the subagent receives only the brief (at most 1,500 tokens) plus references its tools can resolve. No conversation history, no summary. Its output is untrusted data and carries the highest data class of what it read. Created per call, stateless, depth 1.

MVP subagent: `work-historian` (projects module). Tools: `memory_search`, `memory_get`, `git_log`. Output: a list of `{date, project, summary, source_ref, data_class}` items, at most 30.

## Candidate specialist agents

Each agent named in the owner's request maps to the cheapest Friday mechanism that does the job. A name is not a reason for a subagent; the delegation rule decides. Status follows the design's layers: MVP is L0 to L11, post-MVP is a numbered later layer, future is an idea with no layer.

| Candidate | In Friday | Why this form | Status | Trigger to become a subagent |
|---|---|---|---|---|
| Coding | handoff to Claude Code with the owner's setup (`ask` and `task`) | coding needs the owner's skills, agents and repo tools, which a Friday subagent must not have | MVP (L10) | none; coding stays a handoff |
| Email | `email` module tools, personal Gmail, read-only first | mailbox reads are small, filtered lookups | post-MVP (L17); work email never (D4) | summarizing a day of mail needs over 6,000 tokens of source per request |
| Jira | `jira` module tools over the Atlassian v2 MCP endpoint (A10), work-class | ticket lookups return small structured records | post-MVP (L14) | investigating one ticket regularly needs comments, links and docs together; then a `jira-investigator` with only Jira and knowledge read tools |
| Calendar | `calendar` module tools, personal Google Calendar | a week of events is a small read | post-MVP (L16); work calendar never (D4) | week planning across calendar, Jira and work_state passes the threshold |
| Project management | `projects` module tools (hubs, Handoff sections, work_state, git) | small reads | MVP (L9) | portfolio questions across many repos pass the threshold |
| Work history and reporting | `work-historian` subagent; cost, trace and outcome reports as SQL views and `friday report` | history is a large read with a small answer; reports are queries | MVP (L9) | already a subagent; none for reports |
| Career and learning | `career` module tools (career-roadmap repo, vault career notes) | the plan and notes are small | MVP (L9) | a learning plan that reads many notes and the roadmap together passes the threshold |
| Knowledge | `knowledge` module tools (vault, claude-mem) | layered retrieval already returns small slices | MVP (L7) | none planned |
| Research | `researcher` subagent in the research module, run as an approval-executed background job | web content must be read away from private data and other tools | post-MVP (L18) | already one |
| Automation | the automation scheduler and saved workflows (ADR-17) | runs saved steps; does not reason | post-MVP (L19) | none; automation is a workflow |
| Custom agents | an `AgentSpec` in a module manifest, subject to the delegation rule | | future | per the delegation rule |

The owner's request lists email, Jira and calendar agents. The design keeps them as module tools in post-MVP layers and out of the MVP, and this document carries that decision unchanged. No change is proposed; moving any of them into the MVP would need a new owner decision.
