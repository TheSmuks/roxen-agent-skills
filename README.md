# roxen-agent-skills

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Roxen](https://img.shields.io/badge/roxen-6.1_%7C_6.3_%7C_8.3-informational.svg)](https://www.roxen.com/)
[![Verified](https://img.shields.io/badge/checks-173_against_real_source-brightgreen.svg)](verify.sh)
[![Agents](https://img.shields.io/badge/agents-Copilot_%7C_Codex_%7C_Claude-8957e5.svg)](#install)

An agent skill for working in a [Roxen WebServer](https://www.roxen.com/) codebase: reading and
writing modules, RXML tags, settings, the order of a request, and starting a server.

[`verify.sh`](verify.sh) checks the text against Roxen's source in versions 8.3.806, 6.3.1779 and
6.1.248, and runs the modules printed in the skill with Roxen's own RXML and module code.

## Install

**Working with an agent?** Point it at [`INSTALL.md`](INSTALL.md) — *"read INSTALL.md and
install these skills"*. It detects the host, picks a method, and verifies discovery.

Doing it yourself:

```bash
./install.sh --help          # targets and options
./install.sh --dry-run       # see what would happen
./install.sh claude          # or: codex, copilot, agents-user, ...
./install.sh --list          # where is it installed, and from which commit
./install.sh --uninstall     # remove it again
```

The installer verifies after copying and records provenance, so `--list` tells you which
commit an install came from.

If your `gh` has the `skill` command, that is GitHub's own installer and handles target
directories, pinning and provenance:

```bash
gh skill install TheSmuks/roxen-agent-skills --pin v1.5.0
```

> `gh skill` is newer than gh 2.46.0, which does not have it. Check with
> `gh skill --help` first.

### install.sh

```bash
git clone https://github.com/TheSmuks/roxen-agent-skills
cd your-roxen-project
../roxen-agent-skills/install.sh          # auto-detects what you use
```

| Command | Installs to | For |
|---------|-------------|-----|
| `install.sh copilot` | `./.github/skills/` + `./.github/instructions/` | GitHub Copilot, this project |
| `install.sh copilot-user` | `~/.copilot/skills/` | Copilot, all projects |
| `install.sh claude` | `~/.claude/skills/` | Claude, all projects |
| `install.sh claude-project` | `./.claude/skills/` + `CLAUDE.md` | Claude, this project |
| `install.sh codex` | `./.agents/skills/` + `AGENTS.md` | Codex |
| `install.sh agents-user` | `~/.agents/skills/` | any agent, all projects |
| `install.sh agents` | `AGENTS.md` only | Cursor, Zed, Amp, anything AGENTS.md-aware |

The Copilot instructions file applies automatically to `.pike`, `.rxml`, and anything under
`modules/`. Re-running is safe.

`lab/` is a development harness, not part of the install — clone the repo to use it.

## Contents

| File | Covers |
|------|--------|
| [`SKILL.md`](skills/roxen-modules/SKILL.md) | What the server calls for each module type, the order of a request, `find_file`, RXML tags, settings, filters, caching |
| [`running-roxen.md`](skills/roxen-modules/references/running-roxen.md) | What Pike needs, MariaDB, adding a module without the interface, `--program` |
| [`AGENTS.md`](AGENTS.md) | The rules that go wrong most often, for agents that read only this file |

## Verify

```bash
./verify.sh                            # fetches the three pinned Roxen commits
ROXEN_SRC=/path/to/Roxen ./verify.sh   # checks your own tree instead
PIKE=/path/to/pike ./verify.sh         # the Pike that runs the modules; it needs Gz
```

It counts skipped checks too, so the total is the same on every machine. Without a Pike that has
`Gz`, the checks that run code are skipped and shown as such.

What it cannot check, because the source does not say it:

- Statements marked **Lab** in `running-roxen.md`. They were seen once in the container in
  [`lab/`](lab/), which needs Docker. `lab/provision.sh` and `lab/load-module.sh` repeat them.
- That the packages of Debian and Ubuntu lack `Regexp.PCRE`: from the build dependencies and file
  lists of Debian 13 and Ubuntu 24.04.
- That `offset` is reserved from MariaDB 10.6 and `mysql.user` a view from 10.4: from MariaDB's
  documentation.
- The headers a Pike build needs: from `lab/Dockerfile`.

## Does it help?

[`EVAL.md`](EVAL.md) has a task and a scorer. An agent writes four modules, and they are run and
scored. It also has the results so far.

## Related

- [pike-agent-skills](https://github.com/TheSmuks/pike-agent-skills) — the Pike language and
  toolchain skills. Roxen modules are Pike programs, so both are useful together.

## License

MIT
