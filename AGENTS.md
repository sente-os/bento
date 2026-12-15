# AGENTS.md

Bento is in OCaml: a program for Haiku and air/OS on guitype.

## Commands

```sh
make setup    # once
make test
make lint
dune exec tools/change.exe -- install|uninstall|update [--plan|--only] NAME...
             # on Haiku: a change made from the shell; --plan only prints it
```

They run on any system: what only Haiku has is stubs elsewhere
(`elsewhere_stubs.c`).

## Layout

```
package_kit/    Package Kit for OCaml: repositories, installed packages,
                changes; Games keeps a copy
catalogue/      what the repositories offer: merged, searched, categories
depot/          what a store shows of them, from depot servers in HaikuDepot's
                format: Haiku's and pkg.getsente.io
net/            fetching, with Haiku's network kit
decision/       whether a change goes on
saved/          copies of what is uninstalled
system_update/  air/OS's releases; engine/ is System Updater's, in C++
views/          pictures, buttons and galleries its pages are made of
screens/        the window, on any Computer
bin/            the program, and system_check, which confirms a start
tools/          changes from the shell
test/           tests; test_screens.mlx uses the window on a computer that is
                not there
package/        its package's build, icons and launch jobs;
                sente-os/packages builds it on Haiku
```

## Rules

- It changes packages through Package Kit's `BPackageManager`, a private
  header, as pkgman does: one change at a time, on a thread of its own, the
  solver's plan answered before anything changes.
- `haiku`, `haiku_loader`, Bento and what these need are never uninstalled,
  nor taken or replaced by another change.
- A package several repositories have is offered, and installed, at its newest
  version, whatever their priorities.
- It updates itself as any package, then offers to reopen.
- What is uninstalled has a copy kept first, whole, in
  `/boot/system/non-packaged/data/Bento/Saved`, unless a repository on this
  computer offers it. Nothing deletes a copy.
- Until a change of air/OS has been restarted into, Bento changes no package.
- It runs on Haiku as on air/OS. What only air/OS has, its updates and its
  record of what it came with, is absent on Haiku, and what it says there names
  no air/OS.
- Our changes to air/OS's engine are marked `Sente:`
  (`system_update/engine/README.md`). An update of air/OS is tried on a copy
  of a disk, in a VM of its own.
- What people should not need is kept off the window, in its menus.
- The program follows Haiku's Human Interface Guidelines, through guitype's
  components.

## Releasing

A release is made by hand, *Release Bento* in its Actions, at the version
`package/build.sh` names: semantic, `0.2.0`, and new, the About's too.
`CHANGES.md` has an entry for it, which is its notes: a sentence saying what
the release is, then `### New`, `### Fixed` or `### Upgrading`. A change a
user meets adds its line there in the same commit, under `## Unreleased`
until the version is set.
