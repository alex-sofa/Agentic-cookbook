# OpenCode V1 and V2: Providers, Keys and Migration

V1 and V2 read the same configuration files but interpret providers, API keys and the network environment differently, so a setup that works in V1 can behave differently in V2. This chapter shows both formats, the precedence rules for keys, the V2 background service, and a migration path that keeps V1 working.

Findings are based on the source code of `v1.19.4` and V2 `dev` (December 2026). Statements marked *tested* were verified with Bun 1.4.4, the runtime OpenCode ships with.

- [Configuration files](#configuration-files)
- [Provider format](#provider-format)
- [API keys and credentials](#api-keys-and-credentials)
- [The V2 background service](#the-v2-background-service)
- [Proxy behaviour](#proxy-behaviour)
- [Schema references](#schema-references)
- [Known issue: Desktop on restricted Windows PCs](#known-issue-desktop-on-restricted-windows-pcs)
- [Migration checklist](#migration-checklist)
- [References](#references)

## Configuration files

Both versions read the same locations, but the set of sources differs.

| Source | V1 | V2 |
|---|---|---|
| Global `opencode.json` / `opencode.jsonc` | both, merged (`.jsonc` last) | both, merged |
| Global legacy `config.json` | read | **not read** |
| Project `opencode.json` / `.jsonc`, `.opencode/` | read | read |
| `.claude/` and `.agents/` (project and home) | – | **read** |
| System directory (`C:\ProgramData\opencode`) and Windows Group Policy (`HKLM\SOFTWARE\Policies\opencode`) | – | read |
| Terminal UI settings | in `opencode.json` | separate `cli.json`, not loaded by the service |
| Explicit file via `OPENCODE_CONFIG` | supported | supported |

Both versions parse every file with a JSONC parser, so comments and trailing commas work in `.json` files too. If a `.jsonc` seems ignored, check for parse errors, the directory, or a second file that sets the same key.

## Provider format

V1 uses the key `provider`; V2 adds the native key `providers` with different field names.

```jsonc
// V1 format: understood by V1 and V2
{
  "provider": {
    "company": {
      "npm": "@ai-sdk/openai-compatible",
      "options": {
        "baseURL": "https://llm.company.example/v1",
        "apiKey": "{env:COMPANY_LLM_KEY}"
      },
      "models": { "model-a": { "name": "Model A" } }
    }
  }
}
```

```jsonc
// V2 native format: understood by V2 only
{
  "providers": {
    "company": {
      "package": "@opencode/ai/providers/openai-compatible",
      "settings": {
        "baseURL": "https://llm.company.example/v1",
        "apiKey": "{env:COMPANY_LLM_KEY}"
      },
      "models": { "model-a": { "name": "Model A" } }
    }
  }
}
```

How each version handles the two keys:

- **V1 ignores `providers`.** Its compatibility layer drops the key with the diagnostic "Omitted native setting that cannot be represented in V1".
- **V2 reads both.** It converts `provider` entries in memory without rewriting the file, then merges them with `providers`.
- **The native entry replaces the legacy entry as a whole.** For the same provider ID, V2 does not merge fields; it records a conflict and keeps the native entry (`config/normalize.ts`, `mergeMaps`).

The last rule is the trap. A V1 entry with a working `apiKey` plus a V2 test entry with the same ID and no key gives V2 a provider without a key, while V1 keeps working because it never sees the V2 entry.

**Rule:** keep shared files in V1 format only. Do not mix V1 and V2 field names in one file.

## API keys and credentials

A key can come from the configuration (`apiKey`, often via `{env:VAR}`) or from a stored credential created with `/connect` or `opencode auth login`. The two versions apply the opposite precedence.

| | V1 | V2 |
|---|---|---|
| Storage | `auth.json` in the data directory | credential database |
| Commands | `opencode auth login / list / logout` | `opencode auth list / login / logout / export / import / switch` |
| Precedence | **configuration wins**; stored key used only if no `apiKey` is configured | **stored credential wins**; configured `apiKey`, `authToken` and `accessToken` are dropped |
| Legacy import | – | imports V1 `auth.json` once into the database |

V1 (`provider/provider.ts`):

```ts
if (options["apiKey"] === undefined && provider.key) options["apiKey"] = provider.key
```

V2 (`model-resolver.ts`):

```ts
...(credential ? ["accessToken", "apiKey", "authToken"] : [])   // omitted from settings
```

Consequence: an old key in `auth.json` that V1 never used becomes the active key in V2.

### Missing environment variables

`{env:VAR}` resolves to an empty string when the variable is not set; there is no warning (`config/variable.ts`):

```ts
const value = (env?.[name] ?? process.env[name]) || ""
```

An empty `apiKey` makes V2 treat the provider as keyless, so it sends requests without a key. This happens easily in V2, because the background service does not inherit the variables of your shell.

## The V2 background service

In V2 the terminal, desktop and web clients talk to one background service, and the service sends the model requests. Its environment is separate from your shell.

- Shell exports reach the service only if the service was started from that shell.
- Persist variables for the service with `opencode service set env`; changing a variable stops the service, `opencode service start` restarts it with the new values.
- The service applies saved variables at startup with `Object.assign(process.env, ...)`, so a saved value overrides an inherited one.
- `--standalone` and `serve` use the environment of their own process; `service set env` does not affect them.

```text
opencode service set env COMPANY_LLM_KEY <value>
opencode service set env NO_PROXY localhost,127.0.0.1,::1,llm.company.example
opencode service start
opencode service get env      # shows values, including secrets
```

## Proxy behaviour

V2 follows `HTTP_PROXY`, `HTTPS_PROXY` and `NO_PROXY`; in practice V1 connected directly. A system-wide `HTTP_PROXY` that V1 never used therefore sends V2 traffic to the corporate proxy.

- **`HTTP_PROXY` applies to `http://` targets, `HTTPS_PROXY` to `https://` targets.**
- **PAC files are not evaluated.** Bun ignores the Windows system (WinINET) proxy; only the environment variables count.
- **NTLM or Kerberos proxies are not supported.** Use a local NTLM-capable proxy such as Px, or bypass the proxy for internal targets.
- **The CLI always bypasses loopback.** It adds `127.0.0.1`, `localhost` and `::1` to `NO_PROXY` and `no_proxy`.

### Disabling the proxy for the service

An empty value disables the proxy (*tested*):

| Case | Result |
|---|---|
| `HTTP_PROXY=<proxy>` | via proxy |
| `HTTP_PROXY=""` inherited | direct |
| `HTTP_PROXY=<proxy>` inherited, set to `""` at runtime (as the service does) | direct |
| lowercase `http_proxy=""`, uppercase `HTTP_PROXY=<proxy>` | via proxy (irrelevant on Windows, where names are case-insensitive) |

The WebSocket code path treats an empty value as "no proxy" as well and does not fall back to `ALL_PROXY`.

Set empty values from `cmd.exe`:

```text
opencode service set env HTTP_PROXY ""
opencode service set env HTTPS_PROXY ""
opencode service start
```

Windows PowerShell 5.1 drops empty arguments to native programs, so the command fails with a usage error; use `cmd /c 'opencode service set env HTTP_PROXY ""'` or PowerShell 7.3 or later. Do not use `'""'`: it stores two quote characters, which Bun ignores but the WebSocket code uses as a proxy URL.

Prefer `NO_PROXY` with your internal hosts when tools started by the service (shells, git, MCP servers) still need the proxy for external targets.

## Schema references

Both versions use the same `$schema` URL for the main configuration; terminal settings have their own schema per version.

| File | `$schema` |
|---|---|
| `opencode.json` / `opencode.jsonc` (V1 and V2) | `https://opencode.ai/config.json` |
| V2 terminal settings `cli.json` | `https://opencode.ai/v2/cli.json` |
| V1 terminal settings `tui.json` | `https://opencode.ai/tui.json` |

V2 writes `https://opencode.ai/v2/cli.json` itself when it migrates old terminal settings. Whether the published `config.json` schema still accepts V1 field names without warnings is not verified; editor warnings on V1 keys in a shared file come from the schema, not from the file.

## Known issue: Desktop on restricted Windows PCs

OpenCode Desktop may fail to start on Windows machines that block programs in `%APPDATA%`. Desktop copies the bundled `opencode-cli.exe` into a versioned folder under `%APPDATA%` and launches the background service from that copy; where that location cannot execute programs, the service never starts and Desktop reports "failed to start server". The original executable in the install folder runs fine, and V1 is not affected.

- Issue: [#56016](https://github.com/anomalyco/opencode/issues/56016), reported for Desktop 2.0.30 on Windows 11
- Proposed fix: stage the copy next to the app by default and keep the `%APPDATA%` location behind an environment variable

## Migration checklist

1. **Keep V1 running.** V1 stays on the 1.x line; its update check never offers a 2.x build.
2. **Keep shared files in V1 format.** V2 reads them fully.
3. **Put V2-native settings in a separate file** and point the service at it:
   ```text
   opencode service set env OPENCODE_CONFIG C:\path\opencode-v2.jsonc
   opencode service start
   ```
4. **Check stored credentials** with `opencode auth list`. Remove stale entries with `opencode auth logout`, or store the correct key with `opencode login`.
5. **Give the service its environment:** key variables, `NO_PROXY`, `NODE_EXTRA_CA_CERTS`, and proxy settings.
6. **Verify:**
   ```text
   opencode debug config        # sources read; look for "conflict"
   opencode api get /api/info   # CLI reaches the service
   ```
7. **Port V1 plugins.** V2 does not load them.

## References

- OpenCode V2 network docs: <https://opencode.ai/docs/network/>
- OpenCode V1 network docs: <https://opencode.ai/v1/docs/network.md>
- Migrate from V1: <https://opencode.ai/docs/migrate-v1/>
- Changelog v1.19.2/v1.19.3, 1.x release line: <https://opencode.ai/changelog/v1.19.3>
- Issue #56016, Desktop fails to start when `%APPDATA%` cannot execute programs: <https://github.com/anomalyco/opencode/issues/56016>
- Source: <https://github.com/anomalyco/opencode>
  - V1 (`v1.19.4`): `packages/opencode/src/config/config.ts`, `config/v2-compat.ts`, `provider/provider.ts`
  - V2 (`dev`): `packages/core/src/config/discovery.ts`, `config/normalize.ts`, `config/variable.ts`, `model-resolver.ts`, `packages/cli/src/services/service-config.ts`, `packages/cli/src/server-process.ts`
- Px, NTLM proxy for Windows: <https://github.com/genotrance/px>
