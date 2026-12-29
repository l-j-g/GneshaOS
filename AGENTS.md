# Repository Guidelines

GneshaOS is a declarative NixOS and Home Manager configuration. Keep changes
small, reviewable, reproducible, and safe to evaluate without changing the
running machine.

## Project Structure

- `flake.nix` is the entry point and exposes the `cf-fv1` NixOS and Home
  Manager configurations.
- `hosts/cf-fv1/` contains host services and hardware integration.
  `hardware-configuration.nix` is generated; do not edit it manually.
- `modules/` contains reusable NixOS modules, while `home/` contains the
  user environment. Home layers use `default.nix` entry points and focused
  modules such as `home/programs/ncdu.nix`.
- `system-parameters.nix` stores stable machine/account values;
  `home/variables.nix` stores editable desktop preferences.
- `wallpapers/` contains visual assets and `docs/` contains user-facing
  documentation. There is no separate application source or test directory.

## Working in a Worktree

Do not make source changes in the main checkout. Start every task in its own
worktree so two agents can work in this repository at the same time without
overwriting each other:

```sh
git worktree add -b <topic> .worktrees/<topic> HEAD
```

Work inside `.worktrees/<topic>/`, and run every `nix` command from there so the
flake resolves to that worktree. `.worktrees/` is ignored, so nothing extra lands
in the index. When the work is validated, commit on the topic branch.

- If an integrating agent created or assigned the task, return the branch name
  to that agent for merging; do not merge or push it yourself.
- If a human user requested the task directly, merge your validated topic branch
  into the main branch and push it to the configured upstream. You are responsible
  for integration; do not leave it pending for another agent. The main checkout
  may be used for the merge, while preserving unrelated staged and unstaged work.

Never force-push, never `git checkout` a path that another worktree owns, and
never reset the main
checkout's index — leave unrelated staged and unstaged work alone.

## Supplemental NixOS Management Reference

For broader NixOS tasks such as installation, remote deployment, image building,
impermanence, LUKS, or monitoring, consult `skills/nixos-managing/SKILL.md` and
its linked references. The repository instructions here and the
`gneshaos-maintenance` skill take precedence over that supplemental reference.
See `skills/nixos-managing/PROVENANCE.md` for its source, license, and local
adaptations. Agents delegated tasks by an integrating agent return changes for
integration and do not push; agents handling direct human requests follow the
merge and push policy above.

## Validation

Validate by parsing and evaluation by default. The user runs rebuilds separately;
run builds only when explicitly requested. Run commands from the task worktree.

- For every change, run `git diff --check` and review the diff.
- For documentation-only changes, diff review is sufficient; skip Nix checks.
- Parse every changed Nix file with `nix-instantiate --parse <file>`.
- Syntax-check changed scripts with their language's non-mutating syntax check.
- For evaluated configuration changes, run `nix flake check --no-build --show-trace`.
- Evaluate the affected configuration's derivation (both for shared changes):

```sh
nix eval --raw '.#nixosConfigurations.cf-fv1.config.system.build.toplevel.drvPath'
nix eval --raw '.#homeConfigurations."lg@cf-fv1".activationPackage.drvPath'
```

Parsing and evaluation catch configuration errors but do not prove builds or
runtime behavior. `--no-build` skips building flake checks; evaluation can still
fetch inputs or trigger import-from-derivation builds. Do not trigger further
builds to validate routine changes. If evaluation requires a build, report the
limitation rather than starting a separate build.

Passing the applicable default checks is sufficient to commit, merge, and push.
For configuration changes, report "evaluation passed; build and runtime
verification pending". Report skipped or failed checks accurately. Use
`nixos-rebuild build`, `nix build`, or flake checks without `--no-build` only
when the user explicitly requests build validation. Activation still requires
explicit approval.

## Coupling

Do not tightly couple code, checks, or configuration to incidental values,
ordering, or copies of data owned elsewhere. Every value has one source of
truth; derive references from it instead of restating it.

- Never copy a literal from `home/variables.nix`, a schema, a package list, or
  another module into a check or consumer. Reference the owner (for example
  `base.idleDimSec`, or a value derived from the owning list itself such as
  one more than its maximum) so changing the source updates the dependent
  code automatically.
- Tests and checks must assert relationships and invariants (ordering, ranges
  relative to a base, membership) rather than magic numbers that silently
  assume current values. A literal is acceptable only when the literal itself
  is the rule under test (for example the schema boundary `65536` for ports,
  `101` for a percent) — say so in a comment.
- When adding or renaming a variable, option, file, or package, update its
  schema/registration and every consumer in the same change; search for the
  old name or value (`grep -R`) rather than relying on memory.
- Prefer importing or referencing the owning module over duplicating its
  lists, paths, or strings. If duplication is unavoidable, keep it in one
  clearly named place and note what it mirrors.

## Style and Naming

Follow [the Nix style guide](docs/nix-style.md) when writing or reviewing
repository-owned Nix. It adapts upstream best practices to this flake; repository
instructions take precedence over examples in external guides or bundled skills.

Use two-space indentation and existing Nix formatting. Prefer declarative
options and packaged tools over embedded shell code. Name module directories
by concern (`programs/`, `desktop/`, `services/`) and use `default.nix` as
their entry point. Keep stable values in `system-parameters.nix` and user
tweaks in `home/variables.nix`, which stays a plain file of literals: every
preference gets a comment above it, and that comment is the description the
Gnesha Settings editor shows, so preferences are catalogued nowhere else.

Avoid `with` expressions in repository-owned Nix code. Use explicit attribute
paths such as `pkgs.rustup`, `pkgs.vimPlugins.nvim-lspconfig`, and
`config.boot.kernelPackages.acpi_call`. For repeated names, a narrowly scoped
`let` with `inherit (pkgs) name;` is acceptable. Qualify callback attributes too
(for example, `p: [ p.tree-sitter-nix ]`). This keeps name origins visible to
readers and static analysis. Preserve list order when refactoring; do not
replace ordered lists with `builtins.attrValues`.

## Commits and Pull Requests

Use concise imperative commit subjects, for example `Add ncdu defaults` or
`Organize Home Manager layers`. A pull request should explain the behavior
changed, list validation commands and results, link related issues when
applicable, and include screenshots for visible desktop changes.

After each logical generation of changes is complete and validated, create a
focused commit and push it to the configured upstream. Include only work for
that generation; preserve unrelated staged and unstaged changes. Do not
force-push. If validation or pushing is blocked, report the reason rather than
claiming the generation is complete.

## Safety and Configuration

Inspect `git status --short` first and preserve unrelated work. Never commit
passwords, tokens, private keys, or machine secrets. Do not modify
`flake.lock`, generated hardware configuration, or machine-local ignored files
unless explicitly requested. Do not run `sudo`, `nixos-rebuild switch/boot`,
installation, disk, or destructive store commands without explicit approval.
