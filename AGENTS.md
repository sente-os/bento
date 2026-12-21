# AGENTS.md

Bento is in OCaml: a program for Haiku on guitype.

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
catalogue/      what the repositories offer: merged, searched, categories
depot/          what a store shows of them, from depot servers in HaikuDepot's
                format: Haiku's and pkg.getsente.io
decision/       what may be done with a package, and whether a change goes on
saved/          copies of what is uninstalled
system_update/  air/OS's releases; engine/ is System Updater's, in C++
views/          pictures, buttons and galleries its pages are made of
work/           what Bento does and what is going on, on any Computer
screens/        the window, which shows it
bin/            the program, and system_check, which confirms a start
tools/          changes from the shell
test/           tests; test_screens.mlx uses the window on a computer that is
                not there
package/        its package's build, icons and launch jobs;
                sente-os/packages builds it, on Linux
```

## Rules

- It changes packages through guitype's `Guitype_haiku.Package_kit`, which
  Games uses too: one change at a time, the solver's plan answered before
  anything changes.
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
- A `.mlx` file shows what is so and passes on what is asked for: it takes no
  lock, asks no server and touches no file. `work/` does that, and is tested
  with no window.
- In `work/`, nothing that waits for a server holds the turn changes take, but
  the change that needs its answer.
- Donations are asked for in one place, a link in the details of an installed
  package of Sente's, never by a prompt. It opens an address written in
  `work/packages.ml`, in the browser: Bento takes no payment, and no package or
  server says where money goes.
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
