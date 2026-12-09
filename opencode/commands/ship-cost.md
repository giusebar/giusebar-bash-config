---
description: Show the token/cost breakdown for a /ship pipeline run
---

Present this as a table with one row per session (step), columns: agent,
model, input tokens, output tokens, reasoning tokens, cache read, cache
write, cost (USD). Add a final totals row summing tokens and cost across
every row. If a session has no cost/tokens, show zeros rather than
omitting it. Amounts are already in USD; don't convert anything.

Parent session (the orchestrator):
!`opencode api get /api/session/$1 | jq '.data | {id, agent, model: .model.id, tokens, cost}'`

Subagent sessions it launched:
!`opencode api get "/api/session?parentID=$1" | jq '[.data[] | {id, agent, model: .model.id, tokens, cost}]'`
