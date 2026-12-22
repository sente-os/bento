# Bento

**A software centre for [Haiku](https://www.haiku-os.org).**

Bento helps you find new apps and keeps the ones you have up to date. Search, or
browse by category, and see what an app looks like before you install it. You
can go on browsing while it works, and you choose which updates to take.

[![ci](https://img.shields.io/github/actions/workflow/status/sente-os/bento/ci.yml?branch=main&label=ci)](https://github.com/sente-os/bento/actions/workflows/ci.yml)
[![release](https://img.shields.io/github/v/release/sente-os/bento?label=release)](https://github.com/sente-os/bento/releases)
[![licence](https://img.shields.io/badge/licence-MIT-blue)](LICENSE)
![For Haiku](https://img.shields.io/badge/for-Haiku-f2cb5c)

<p align="center"><img src="https://raw.githubusercontent.com/sente-os/packages/main/registry/bento/screenshot-1.png" width="820" alt="Bento's apps as cards, with the categories beside them"></p>

## Features

- **See before you install**: a page for each app, with its screenshots, what it does and how large it is.
- **No waiting about**: apps install, update and uninstall in the background while you go on browsing.
- **Updates on your terms**: take them all, or only the ones you tick.
- **air/OS system update**: the system's own updates in the same place, and a way back to an earlier version.
- **Every source in one place**: add a repository by its address, and its apps join the rest.

<p align="center"><img src="https://raw.githubusercontent.com/sente-os/packages/main/registry/bento/screenshot-2.png" width="820" alt="Updates waiting in Bento, each with a tick to take it or leave it"></p>

## Install

On Haiku, 64-bit Intel or AMD:

```sh
pkgman add-repo https://pkg.getsente.io/haiku/x86_64
pkgman install bento
```

On [air/OS](https://airos.works), 64-bit ARM:

```sh
pkgman add-repo https://pkg.getsente.io/airos/arm64
pkgman install bento
```

## Contributing

See [AGENTS.md](AGENTS.md).

## Licence

MIT, copyright Sente. See [LICENSE](LICENSE).
