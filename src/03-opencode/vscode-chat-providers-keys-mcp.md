# VS Code Chat: providers, keys and MCP configuration

Dec 19, 2026 · @Alex

## Overview

Configure VS Code Chat for the Copilot harness: model providers in the user file `chatLanguageModels.json`, MCP servers in `.mcp.json` with a top-level `mcpServers` object, customizations under `.github/`. This applies to VS Code 1.145.

- **Copilot harness:** default for new agent sessions since VS Code 1.143; runs in the Agent Host, shared with Copilot CLI.
- **Local harness:** deprecated, removed in February 2027. It reads `.vscode/mcp.json` with a `servers` object; do not use that format for new configuration.
- **Sign-in:** Copilot harness sessions use the same GitHub sign-in as VS Code chat. Only the Local harness runs your own models without a GitHub account.

## Model providers

Custom models live in the user file `chatLanguageModels.json`; there is no workspace-level provider configuration.

- **Location (Windows):** `%APPDATA%\Code\User\chatLanguageModels.json`
- **Setup:** Command Palette → **Chat: Manage Language Models** → **Add** → **Custom Endpoint**; enter group name, API key and API type. VS Code then opens the file.
- **Required setting for the Copilot harness:** `"chat.agentHost.byokModels.enabled": true` in `settings.json`.
- **Keys:** entered in the UI and kept in VS Code secret storage; the file holds only a reference such as `${input:chat.lm.secret.xxxxxx}`. Never paste a key into the file.

```json
[
  {
    "name": "Company LLM",
    "vendor": "customendpoint",
    "apiKey": "${input:chat.lm.secret.xxxxxx}",
    "apiType": "chat-completions",
    "url": "https://llm.company.example/v1",
    "models": [
      {
        "id": "model-a",
        "name": "Model A",
        "url": "https://llm.company.example/v1/chat/completions",
        "toolCalling": true,
        "vision": false,
        "maxInputTokens": 200000,
        "maxOutputTokens": 16000
      }
    ]
  }
]
```

### Provider keys

| Key | Value |
| --- | --- |
| `name` | Group name shown in the UI |
| `vendor` | `customendpoint`, or a built-in provider such as `azure`, `openai` |
| `apiKey` | Secret reference written by the UI (Custom Endpoint) |
| `apiType` | `chat-completions`, `responses` or `messages`; default for all models (Custom Endpoint) |
| `url` | Optional base URL for model discovery (Custom Endpoint) |
| `models` | Array of model entries |

### Model keys

| Key | Value |
| --- | --- |
| `id` | Model identifier sent to the API |
| `name` | Display name in the model picker |
| `url` | Full endpoint URL |
| `apiType` | Overrides the provider default |
| `toolCalling` | `true`, required for agent use |
| `vision` | Image input support |
| `maxInputTokens`, `maxOutputTokens` | Their sum counts as the context window |
| `contextWindow` | Alternative to `maxInputTokens` (Custom Endpoint) |
| `thinking` | Default `false` |
| `streaming` | Default `true` |
| `editTools` | `find-replace`, `multi-find-replace`, `apply-patch` or `code-rewrite` |
| `supportsReasoningEffort` | Effort levels; enables the Thinking Effort picker |
| `reasoningEffortFormat` | `chat-completions`, `responses` or `messages` |
| `requestHeaders` | Extra HTTP headers; reserved headers are ignored; `${apiKey}` is replaced with the key |
| `modelOptions` | Request options such as `temperature` (Custom Endpoint) |
| `statefulResponses` | Responses API only, default `true` (Custom Endpoint) |
| `zeroDataRetentionEnabled` | Default `false` |

The documentation names no environment-variable references and no proxy settings for this file.

## MCP servers

The Copilot harness reads the portable format: a top-level `mcpServers` object in a workspace or user file; it does not read `.vscode/mcp.json` directly.

- **Workspace:** `.mcp.json` at the workspace root (guided setup offers it only with the experimental `chat.mcp.workspaceRootConfig.enabled`)
- **User:** `~/.copilot/mcp-config.json`, or `$COPILOT_HOME/mcp-config.json` when `COPILOT_HOME` is set
- **Migration:** **Chat: Open Customizations** → **Migrations** → **MCP Servers** moves entries from `.vscode/mcp.json` and the profile `mcp.json`

```json
{
  "mcpServers": {
    "local-tool": {
      "type": "stdio",
      "command": "node",
      "args": ["./tools/mcp-server.js"],
      "env": { "API_TOKEN": "${COMPANY_TOKEN}" },
      "tools": ["*"]
    },
    "remote-tool": {
      "type": "http",
      "url": "https://mcp.company.example/mcp",
      "headers": { "Authorization": "Bearer ${COMPANY_TOKEN}" }
    }
  }
}
```

### Server keys

| Key | Server type | Value |
| --- | --- | --- |
| `type` | all | `stdio`, `http` (Streamable HTTP) or `sse` (legacy); prefer `http` |
| `command` | stdio | Executable on `PATH` or full path |
| `args` | stdio | Array of arguments |
| `env` | stdio | String values |
| `cwd` | stdio | User file only, not `.mcp.json` |
| `url` | http, sse | Server URL |
| `headers` | http, sse | HTTP headers |
| `oauthClientId` | http, sse | Pre-registered OAuth client |
| `tools` | all | Tool names to expose; `["*"]` = all; tool approvals still apply |

### Rules

- **Environment references:** `${NAME}` or `${NAME:-default}` in `command`, `args`, `env` and header values; bare `$NAME` stays literal. Values come from the environment of the host that runs the server.
- **Not supported in portable files:** `inputs` / `${input:...}`, `envFile`, `dev`, `sandboxEnabled`, `sandbox`, `${env:NAME}`. Do not commit secrets to shared files.
- **No `disabled` and no `timeout`:** turn servers on or off in the Manage MCP Servers view; that state is per user and is not stored in the file.

Copilot CLI examples for `mcp-config.json` use `"type": "local"`; the VS Code reference lists only `stdio`, `http` and `sse`. Use `stdio` in files read by both.

## Customizations

The Copilot harness reads customizations from `.github/` in the project and `~/.copilot/` for the user; VS Code profile storage is not used for these files.

| Type | Project | User |
| --- | --- | --- |
| Project instructions | `.github/copilot-instructions.md` or `AGENTS.md` | – |
| Targeted instructions | `.github/instructions/**/*.instructions.md` (with `applyTo`) or nested `AGENTS.md` | `~/.copilot/instructions/` |
| Custom agents | `.github/agents/*.agent.md` | `~/.copilot/agents/` |
| Skills | `.github/skills/<name>/SKILL.md` or `.agents/skills/` | `~/.copilot/skills/` or `~/.agents/skills/` |
| Hooks | `.github/hooks/*.json` | `~/.copilot/hooks/*.json` |
| MCP servers | `.mcp.json` | `~/.copilot/mcp-config.json` |

Prompt files (`*.prompt.md`) load only in the deprecated Local harness; convert them to skills.

## Differences to OpenCode

The main difference: OpenCode keeps providers and keys in the project configuration, VS Code keeps them per user, so a repository can carry MCP servers and customizations but not model providers.

| Item | OpenCode (file → key) | VS Code Copilot harness (file → key) |
| --- | --- | --- |
| Model provider | `opencode.json` → `provider.<id>` with `npm`, `options.baseURL`, `models` | user `chatLanguageModels.json` → group with `vendor: "customendpoint"`, `url`, `models[]` |
| API key | `options.apiKey`, `{env:VAR}` or stored credential | UI only; stored as `${input:chat.lm.secret.*}` |
| Enable custom models | always active | `chat.agentHost.byokModels.enabled: true` |
| MCP file | `opencode.json` → `mcp` | `.mcp.json` → `mcpServers` |
| MCP local server | `type: "local"`, `command: [cmd, ...args]`, `environment` | `type: "stdio"`, `command`, `args`, `env` |
| MCP remote server | `type: "remote"`, `url`, `headers` | `type: "http"` or `"sse"`, `url`, `headers` |
| MCP on/off | `enabled: false` in the file | Manage MCP Servers view, per user |
| MCP timeout | `timeout` in the file | no equivalent |
| Environment reference | `{env:VAR}` | `${VAR}` or `${VAR:-default}` |
| Project instructions | `AGENTS.md` | `AGENTS.md` or `.github/copilot-instructions.md` |
| Targeted instructions | `instructions: [...]` in the config | `.github/instructions/**/*.instructions.md` |
| Agents | `.opencode/agent/*.md` | `.github/agents/*.agent.md` |
| Commands | `.opencode/command/*.md` | skills; prompt files are Local-only |
| Skills | `.opencode/skill/<name>/SKILL.md` | `.github/skills/<name>/SKILL.md` |
| Permissions | `permission` in `opencode.json` | VS Code tool approval settings; no one-to-one mapping |

### Behaviour

- **Sign-in:** OpenCode runs your own models without any account; the VS Code Copilot harness uses the GitHub sign-in of VS Code chat.
- **Secrets:** OpenCode reads keys from environment variables; VS Code keeps model keys in secret storage and documents no environment references for them.
- **Sharing:** OpenCode providers can be committed with the project; VS Code providers must be added by each user through the UI.
- **MCP state:** OpenCode stores `enabled` and `timeout` in the file; VS Code stores enablement per user and has no timeout field.
- **Proxy:** the VS Code documentation for model providers and MCP names no proxy settings; test both behind the corporate proxy.

## Skills, agents and global instructions

Skills share one format in both tools; agents and global instructions use different folders and fields. OpenCode paths are taken from the source of `v1.19.4`; V2 reads the same folders.

### Locations

| Item | OpenCode project | OpenCode user | VS Code project | VS Code user |
| --- | --- | --- | --- | --- |
| Skills | `.opencode/skill(s)/<name>/SKILL.md`, `.claude/skills/`, `.agents/skills/`, extra folders via `skills.paths` | `~/.config/opencode/skill(s)/`, `~/.claude/skills/`, `~/.agents/skills/` | `.github/skills/<name>/SKILL.md` | `~/.copilot/skills/` |
| Agents | `.opencode/agent(s)/**/*.md`, or `agent` in `opencode.json` | `~/.config/opencode/agent(s)/` | `.github/agents/*.agent.md` (`.md` also accepted) | `~/.copilot/agents/` |
| Project instructions | `AGENTS.md` (first match from the working directory upwards), else `CLAUDE.md`; extra files via `instructions` | – | `AGENTS.md` (root and nested, combined) or `.github/copilot-instructions.md` | – |
| Targeted instructions | files listed in `instructions` (always loaded) | – | `.github/instructions/**/*.instructions.md` with `applyTo` | `~/.copilot/instructions/**/*.instructions.md` |
| Global instructions | – | `~/.config/opencode/AGENTS.md`, else `~/.claude/CLAUDE.md` | – | `~/.copilot/copilot-instructions.md` |

The VS Code migration guide also names `.agents/skills/` and `~/.agents/skills/` for Copilot; the skills reference lists only `.github/skills/` and `~/.copilot/skills/`. Use `.github/skills/` to be safe.

### Skill format (both tools)

```markdown
---
name: review-change
description: Review a change for correctness and missing tests. Use when asked to review a diff or pull request.
---

Steps the agent follows. Link resources relative to this file: [checklist](./checklist.md).
```

- **Folder:** `<name>/SKILL.md` plus optional scripts, templates and examples.
- **`name`:** lowercase letters, numbers and hyphens, max 64 characters, equal to the folder name. VS Code skips an invalid skill without a message.
- **`description`:** what the skill does and when to use it, max 1,024 characters.
- **VS Code only:** `argument-hint`, `user-invocable` (default `true`), `disable-model-invocation` (default `false`), `context: fork` (experimental).

### Agent format

```markdown
---
# OpenCode: .opencode/agents/reviewer.md
description: Reviews changes without editing files
mode: subagent
model: company/model-a
tools:
  write: false
  edit: false
---

Review the supplied changes for correctness and missing tests.
```

```markdown
---
# VS Code: .github/agents/reviewer.agent.md
name: reviewer
description: Reviews changes without editing files
tools: [read, search]
model: Model A
---

Review the supplied changes for correctness and missing tests.
```

| Field | OpenCode | VS Code (Copilot harness) |
| --- | --- | --- |
| Name | file path (`reviewer`) | `name`, default: file name |
| `description` | optional | required |
| Role | `mode`: `primary`, `subagent` or `all` | `user-invocable`, `disable-model-invocation` |
| Model | `model`: `provider/model` | `model`: model name or ordered fallback list |
| Tools | `tools`: map of tool → `true`/`false`; `permission` | `tools`: list of aliases (`execute`, `read`, `edit`, `search`, `agent`, `web`, `todo`), `*`, `<server>/*` |
| Other | `temperature`, `top_p`, `steps`, `hidden`, `color`, `disable` | `target`, `hooks`, `skills`, `reasoning-effort` |
| Body | system prompt | instructions, placed after custom instructions |

## Shared workspace for OpenCode and VS Code

Keep instructions and skills in VS Code’s native locations and point OpenCode at them through `opencode.json`; agents, MCP servers and model providers need one file per tool.

```jsonc
// opencode.json in the workspace root
{
  "instructions": [".github/instructions/*.instructions.md"],
  "skills": { "paths": [".github/skills"] }
}
```

| Item | Use for both | OpenCode setup | Limits |
| --- | --- | --- | --- |
| Project instructions | `AGENTS.md` in the root | none, read natively | VS Code combines nested `AGENTS.md` files; OpenCode uses the first match from the working directory upwards. Copilot does not read `CLAUDE.md`. |
| Targeted instructions | `.github/instructions/*.instructions.md` | `instructions` glob | OpenCode ignores `applyTo` and loads every file in every session; the frontmatter is passed on as text. |
| Skills | `.github/skills/<name>/SKILL.md` | `skills.paths: [".github/skills"]` | OpenCode ignores VS Code-only fields (`argument-hint`, `user-invocable`, `disable-model-invocation`, `context`). Tool names in skill text differ. |
| Agents | not shareable | `.opencode/agents/<name>.md` | Different folders, model references and tool fields; keep the body identical in both files. |
| Commands | skills | skills or `.opencode/commands/` | VS Code prompt files work only in the deprecated Local harness. |
| MCP servers | not shareable | `mcp` in `opencode.json` | VS Code needs `.mcp.json`: other type names (`local`/`stdio`), `command` as array vs string, `{env:VAR}` vs `${VAR}`, no `enabled` or `timeout`. |
| Model providers | not shareable | `provider` in `opencode.json` | VS Code providers are per user in `chatLanguageModels.json` and cannot be committed. |
| Permissions | not shareable | `permission` in `opencode.json` | VS Code uses its tool approval settings. |
| Global instructions | not shareable | `~/.config/opencode/AGENTS.md` | VS Code reads `~/.copilot/copilot-instructions.md`; a symbolic link can keep both identical. |

- **Keep the instruction set small.** OpenCode loads all targeted instruction files at once, so every file costs context in every OpenCode session.
- **Write tool-neutral text.** Name actions (“run the tests”, “search the codebase”) rather than tool IDs, since tool names differ between the tools.
- **Avoid `.claude/` folders for shared content.** OpenCode reads them, but VS Code treats them as the Claude harness format.

## Schema references

Only OpenCode publishes `$schema` URLs; for VS Code files no schema URL is documented, so leave the key out.

| File | `$schema` |
| --- | --- |
| `opencode.json` / `opencode.jsonc` (V1 and V2) | `https://opencode.ai/config.json` |
| OpenCode V2 terminal settings `cli.json` | `https://opencode.ai/v2/cli.json` |
| OpenCode V1 terminal settings `tui.json` | `https://opencode.ai/tui.json` |
| `chatLanguageModels.json`, `.vscode/mcp.json`, `settings.json` | none; VS Code validates these files itself |
| `.mcp.json`, `~/.copilot/mcp-config.json` | none documented; Copilot CLI reads the same files, so add no extra top-level keys |
| `SKILL.md`, `*.agent.md`, `*.instructions.md`, `AGENTS.md` | none; Markdown with YAML frontmatter |

V1 and V2 share the OpenCode URL. Whether the published schema still accepts V1 field names without warnings is not verified; editor warnings on V1 keys come from the schema, not from the file.

## References

- [Model providers and configuration reference](https://code.visualstudio.com/docs/agent-customization/model-providers)
- [MCP configuration reference (portable format)](https://code.visualstudio.com/docs/agents/reference/mcp-configuration)
- [MCP configuration reference (Local harness format)](https://code.visualstudio.com/docs/copilot/reference/mcp-configuration)
- [Migrate Copilot customizations](https://code.visualstudio.com/docs/agent-customization/migrate-customizations)
- [Choose an agent harness](https://code.visualstudio.com/docs/agents/run/agent-harnesses)
- [VS Code retires the Local harness in February 2027](https://github.blog/changelog/2026-11-16-vs-code-retires-the-local-harness-in-february-2027)
- [microsoft/vscode#329545: Custom Endpoint models need chat.agentHost.byokModels.enabled](https://github.com/microsoft/vscode/issues/329545)

* [Custom agent file reference](https://code.visualstudio.com/docs/agents/reference/custom-agent-file-reference)
* [Agent Skills reference](https://code.visualstudio.com/docs/agents/reference/agent-skills-reference)
* [Custom instructions reference](https://code.visualstudio.com/docs/agents/reference/custom-instructions-reference)
* [OpenCode source, v1.19.4](https://github.com/anomalyco/opencode/tree/v1.19.4): `skill/index.ts`, `config/agent.ts`, `session/instruction.ts`
