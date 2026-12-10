# stella-agentic-workflow-sdlc — visual map

A visual overview of the [`stella-agentic-workflow-sdlc`](plugins/stella-agentic-workflow-sdlc/README.md)
plugin: what it ships, the workflow it defines, how that reaches a session and a repository,
and which plugins it requires. The plugin README remains the reference.

## 1. Inventory

Every kind of artifact a Claude Code plugin can ship, and what this one provides.

| Artifact type | Shipped | Path (under `plugins/stella-agentic-workflow-sdlc/`) |
| --- | --- | --- |
| Manifest | yes, with four `dependencies` | `.claude-plugin/plugin.json` |
| Hooks | `SessionStart` → `session-start.sh` | `hooks/hooks.json`, `hooks-handlers/` |
| Injected context | yes, about 70 words (budget 80) | `context/dev-workflow.md` |
| Templates | `workflow.md`, `config.md` | `templates/stella-agentic-workflow-sdlc/` |
| Scripts | `deploy-workflow.sh` | `scripts/` |
| Skills | none | — |
| Agents (subagents) | none | — |
| Slash commands | none | — |
| MCP servers | none | — |
| Output styles | none | — |

## 2. The workflow

What `workflow.md` tells a session to do. The same diagram is deployed into every consuming
repository.

```mermaid
flowchart TD
    R["Request that changes code"] --> T{"Propose a track,<br/>user confirms"}
    T -- Small --> SI["Implement directly"]
    T -- Feature --> FD
    T -- Large --> CH["Challenge the idea:<br/>needed? alternatives?<br/>smallest version?"]
    CH --> SP["docs-spec: draft the spec,<br/>user approves it"]
    SP --> FD["/feature-dev:feature-dev<br/>read ADRs, design,<br/>user approves the design"]
    FD --> PL["docs-plan: save the plan"]
    PL --> IM["Implement, ticking plan steps"]
    IM --> SM["/simplify"]
    SI --> TS["Run the affected tests"]
    TS --> CR["/code-review<br/>medium, high, xhigh by track"]
    SM --> CR
    CR --> FX["Fix the findings"]
    FX --> TA["Tests: affected (Small),<br/>build + all (Feature, Large)"]
    TA --> CM["Commit code and docs together"]
    CM --> CO["Close-out: CI green,<br/>plan done, spec implemented"]
    CM -. Large .-> SR["/security-review<br/>before the push"]
    SR --> CO
    SI -. "needs a design choice" .-> FD
    IM -. "meets a Large trigger" .-> SP
```

| Step | Driven by | From |
| --- | --- | --- |
| Challenge, then spec (Large only) | three questions to the user, then `docs-spec` | `stella-agentic-workflow-docs` |
| Design and build | `/feature-dev:feature-dev` | `feature-dev` |
| Plan record | `docs-plan` | `stella-agentic-workflow-docs` |
| Cleanup, review | `/simplify`, then `/code-review` at `medium` (Small), `high` (Feature), `xhigh` (Large) | built into Claude Code |
| Security review | `/security-review` on the Large track, after the commit and before the push | built into Claude Code |
| Commit | `/commit-commands:commit`, `commit-push-pr` | `commit-commands` |
| Tests, CI | the commands in `config.md` | the repository |

## 3. Session start: context and deployment

```mermaid
flowchart TD
    S["SessionStart"] --> H["hooks-handlers/session-start.sh"]
    H --> B{"docs framework set up?<br/>docs/README.md + adrs, specs,<br/>plans READMEs"}
    B -- no --> N["one line: run docs-init<br/>nothing created"]
    B -- yes --> C["print context/dev-workflow.md<br/>(pointer to workflow.md and config.md)"]
    C --> D["scripts/deploy-workflow.sh"]
    D --> W{"workflow.md"}
    W -- missing --> W1["create, report"]
    W -- "differs from the template<br/>(line endings ignored)" --> V{"stamped by a newer<br/>plugin version?"}
    V -- no --> W2["rewrite, report"]
    V -- yes --> W4["leave it, tell the user<br/>to update the plugin"]
    W -- same --> W3["nothing"]
    W -- "symbolic link, a folder,<br/>or inside a linked folder" --> W5["not written: deploy fails"]
    D --> G{"config.md"}
    G -- missing --> G1["create from the template, report,<br/>offer to fill it in from the repo<br/>and to link workflow.md from README.md"]
    G -- "exists (a link included)" --> G2["never touched"]
    G2 --> G3{"lacks a section<br/>the template has?"}
    G3 -- yes --> G4["name it, offer to add it"]
    G3 -- no --> G5["nothing"]
    D -- "fails" --> F["pointer kept (exit 0)<br/>+ NOTE: could not deploy"]
```

The template is the installed plugin's copy, except in the plugin's own source repository
(one that holds `plugins/stella-agentic-workflow-sdlc/templates/`): there the working tree's
templates are deployed, so a session start does not undo an unreleased template edit. Only
regular files count: templates that are symbolic links are not read.

## 4. What lands in a consuming repository

```mermaid
flowchart LR
    subgraph plugin["plugin (cache)"]
        TW["templates/…/workflow.md"]
        TC["templates/…/config.md"]
        CX["context/dev-workflow.md"]
    end
    subgraph repo["consuming repo: docs/stella-agentic-workflow-sdlc/"]
        RW["workflow.md<br/>plugin-owned"]
        RC["config.md<br/>repo-owned, wins"]
    end
    TW -- "every session,<br/>when different" --> RW
    TC -- "once" --> RC
    CX -- "injected every session" --> M["session context"]
    M -. "read before changing code" .-> RW & RC
```

The docs plugin's `docs-doctor` leaves `docs/stella-agentic-workflow-*/` folders alone.

## 5. Required plugins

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

## 6. What happens at install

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

## A page for people

[`stella-agentic-workflow-sdlc.html`](stella-agentic-workflow-sdlc.html) shows the same things
as one page to open in a browser: a session step by step, the exact text in context with
word counts, every hook, the track chains, and the repository settings. It is generated from
the plugins' files by `scripts/build-workflow-html.sh`; GitHub shows its source, so open the
file from a clone.

## Keeping this map current

This file must be updated in the same change as any change to the plugin's artifacts — see
the Conventions in [CLAUDE.md](CLAUDE.md). `scripts/checks.sh` fails when a skill, hook
handler, agent, or command exists in the plugin but is not mentioned here.
