# boomi-marketplace Skill

Search and install Boomi Marketplace recipes as reference samples for AI-assisted integration development. The intended audience of this README.md document is humans seeking to understand the skill.

> **Important:** Boomi Companion is an open source offering, provided as-is and outside the scope of Boomi Support agreements and SLAs. Boomi maintains it on a best-effort basis, and Boomi may update or discontinue it at any time.

This project is licensed under the [BSD-2-Clause License](LICENSE). If you fork or modify this code, you should not use the name "Boomi" for your version.

## Feedback & Issues

Found a bug or have a feature idea? Email developer-offerings@boomi.com with a clear description, steps to reproduce, and any relevant error messages.

## Documentation

For a full overview of Boomi Companion, including concepts, usage guidance, and additional resources, see the [Boomi Companion overview](https://developer.boomi.com/docs/BoomiCompanion/Boomi_companion_overview) on the Boomi Developer Portal.

## Related Plugins & Skills

This skill is also part of [Boomi Companion](https://github.com/OfficialBoomi/boomi-companion), which includes the following AI agent plugins:

| Plugin | Description |
|--------|-------------|
| [bc-integration](https://github.com/OfficialBoomi/bc-integration) | Skills, commands, and agents for building Boomi integrations |
| [bc-marketplace](https://github.com/OfficialBoomi/bc-marketplace) | Skill for searching and installing Boomi Marketplace recipes |

Other skills available as standalone packages for use with other AI agents:

| Skill | Description |
|--------|-------------|
| [boomi-integration](https://github.com/OfficialBoomi/boomi-integration) | Skill for building Boomi integrations |

## What is this?

A distributable skill that provides AI coding agents with knowledge and tooling for working with the Boomi Marketplace catalog. It enables:

- Searching the public Boomi Marketplace for published recipes matching an app or use case
- Installing recipe bundles into a target Boomi account as reference samples
- Downloading supporting documents (setup guides, PDFs) bundled with a recipe
- Activity logging for all install and supporting materials attempts

Recipes are reference patterns, not production-ready components. Use them for structure and approach when building integrations.

## Prerequisites

- `curl` (universally available)
- `jq` (install via `brew install jq` on macOS or `apt install jq` on Linux)

### For installs and supporting materials only

- `unzip` (supporting materials only; preinstalled on macOS and most Linux distributions)
- The `bc-integration` plugin must be installed and its skill loaded — the install and supporting materials scripts source `boomi-common.sh` from bc-integration for authentication, credential validation, and activity logging.
- A configured `.env` file in your project root with Boomi platform API credentials (see the boomi-integration skill README for details).

## Installation

Clone or copy this skill directory into the location your platform uses for agent skills. Consult your platform's documentation for the correct skill directory path.

## Usage

### Workflow

1. **Search** — Describe what you're building. The agent runs the search script to find matching recipes (no authentication required).
2. **Install** — The agent creates a `marketplace-imports` subfolder inside a project folder and runs the install script to deploy the recipe bundle there.
3. **Read** — The agent uses bc-integration's component pulling workflow to fetch the installed process XML and its dependencies locally for review.
4. **Supporting materials** — The agent runs the supporting materials script to save any documents bundled with the recipe locally and reads them alongside the components.

### Example Workflow

```
You: "Find a marketplace recipe for Salesforce to NetSuite integration"

Agent: [Runs the search script]
       [Presents matching recipes with descriptions]

You: "Install that one as a reference"

Agent: [Creates marketplace-imports folder]
       [Runs install script with the recipe's bundle ID]
       [Pulls installed components locally via bc-integration]
       [Reviews the process structure to inform the build]
```

## Tools Overview

The skill makes the following CLI tools available to the agent:

- `boomi-marketplace-search.sh` — Searches published, installable recipes by tag (app, function, use case, service type, creator) and keyword. No credentials or other plugins required.

```
bash <skill-path>/scripts/boomi-marketplace-search.sh [--app <name>]... [--usecase <name>]... [--term <text>]
```

- `boomi-marketplace-install.sh` — Installs a marketplace recipe bundle into a target folder. Handles authentication via bc-integration's shared infrastructure, validates credentials before calling the API, and logs all activity.

```
BOOMI_COMMON_SH=<path/to/boomi-common.sh> bash <skill-path>/scripts/boomi-marketplace-install.sh --bundle-id <artifactSourceId> --folder-id <numeric_folder_id>
```

Optional: `--target-account-id <ID>` overrides the install target (defaults to `BOOMI_ACCOUNT_ID` from `.env`).

- `boomi-marketplace-supporting-materials.sh` — Downloads a recipe bundle and extracts its supporting documents into a local folder. Read-only; nothing is written to the Boomi account. Definition files (YAML, XML, JSON) are not extracted.

```
BOOMI_COMMON_SH=<path/to/boomi-common.sh> bash <skill-path>/scripts/boomi-marketplace-supporting-materials.sh --bundle-id <artifactSourceId> --output-dir <dir>
```

## Documentation Structure

The skill includes the following reference documentation:

- [Bundle API](references/bundle_api.md) — Authenticated recipe installation and supporting materials download via the Bundle Service API
