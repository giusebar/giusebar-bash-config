## Commit signature

Any commit an AI agent creates must include these git trailers in the commit
message, each on its own line, with the actual model name substituted in:

```
model: <model-name>
Co-authored-by: OpenCode
```

## Commit message conciseness

Keep commit messages short: a one-line summary plus, if needed, a few bullet
points on *what* changed and *why*. Don't narrate verification details,
caveats, or test results in the commit message.

## Infeasible work

When part of a task can't be done (missing credentials, store-dashboard-only
settings, no safe licensed asset, needs a real device, etc.), don't leave a
"follow-up"/"not done here"/TODO note about it in the README or in code
comments. State it only in your reply to the user (and, if the task tracker
is reachable, as a ticket/issue). Code and docs should describe the shipped
result, not a list of things that are missing from it.
