# stella-agentic-workflow-sdlc — visual map

A visual overview of the [`stella-agentic-workflow-sdlc`](plugins/stella-agentic-workflow-sdlc/README.md)
plugin: what it ships and which plugins it requires. The plugin README remains the reference.

## 1. Inventory

Every kind of artifact a Claude Code plugin can ship, and what this one provides.

| Artifact type | Shipped | Path (under `plugins/stella-agentic-workflow-sdlc/`) |
| --- | --- | --- |
| Manifest | yes, with four `dependencies` | `.claude-plugin/plugin.json` |
| Hooks | none | — |
| Injected context | none | — |
| Skills | none | — |
| Scripts | none | — |
| Agents (subagents) | none | — |
| Slash commands | none | — |
| MCP servers | none | — |
| Output styles | none | — |

## 2. Required plugins

The dependencies are declared twice, identically: in `plugin.json` and in the plugin's
`marketplace.json` entry. The three from `claude-plugins-official` install only because
`marketplace.json` lists that marketplace in `allowCrossMarketplaceDependenciesOn`.

```mermaid
flowchart LR
    MP[".claude-plugin/marketplace.json<br/>stella-agentic marketplace<br/>allowCrossMarketplaceDependenciesOn:<br/>claude-plugins-official"] --> PJ["stella-agentic-workflow-sdlc<br/>plugin.json: dependencies"]

    subgraph own["stella-agentic"]
        DOCS["stella-agentic-workflow-docs<br/>specs, plans, ADRs,<br/>memories, learnings"]
    end
    subgraph official["claude-plugins-official"]
        FD["feature-dev<br/>build"]
        CC["commit-commands<br/>commit, push, PR"]
        CM["claude-md-management<br/>maintain CLAUDE.md"]
    end

    PJ -- requires --> DOCS
    PJ -- requires --> FD
    PJ -- requires --> CC
    PJ -- requires --> CM
```

## 3. What happens at install

```mermaid
flowchart TD
    I["claude plugin install<br/>stella-agentic-workflow-sdlc@stella-agentic"] --> A{"dependency's marketplace<br/>on the allowlist<br/>(or the plugin's own)?"}
    A -- no --> R["install refused:<br/>'… is not in the allowlist'"]
    A -- yes --> D["missing dependencies<br/>installed and enabled"]
    D --> L["plugin loads"]
    L --> X{"a dependency later<br/>uninstalled or disabled?"}
    X -- yes --> E["plugin does not load:<br/>'Dependency … is not installed / is disabled'<br/>in claude plugin list"]
    X -- no --> OK["session has all five plugins"]
```

## Keeping this map current

This file must be updated in the same change as any change to the plugin's artifacts — see
the Conventions in [CLAUDE.md](CLAUDE.md). `scripts/checks.sh` fails when a skill, hook
handler, agent, or command exists in the plugin but is not mentioned here.
