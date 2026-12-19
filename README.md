# Bento

**A software centre for [Haiku](https://www.haiku-os.org).**

Bento finds, installs and updates software from every repository you have.
Search as you type or browse by category, and see each package's details,
licence and screenshots. Installs and removals run in the background while you
browse, and each update is yours to take or to leave.

[![ci](https://img.shields.io/github/actions/workflow/status/sente-os/bento/ci.yml?branch=main&label=ci)](https://github.com/sente-os/bento/actions/workflows/ci.yml)
[![release](https://img.shields.io/github/v/release/sente-os/bento?label=release)](https://github.com/sente-os/bento/releases)
[![licence](https://img.shields.io/badge/licence-MIT-blue)](LICENSE)
![For Haiku](https://img.shields.io/badge/for-Haiku-f2cb5c)

<p align="center"><img src="https://raw.githubusercontent.com/sente-os/packages/main/registry/bento/screenshot-1.png" width="820" alt="Bento, showing the apps there are by category"></p>

## Features

- **Search as you type**: apps and tools, in every repository you have.
- **In the background**: installs, updates and uninstalls while you go on browsing.
- **Updates you choose**: each is yours to take or to leave.
- **air/OS itself**: the system's own updates, and a way back to an earlier one.
- **A page for each app**: what it is, its version, its licence and its screenshots.

<p align="center"><img src="https://raw.githubusercontent.com/sente-os/packages/main/registry/bento/screenshot-2.png" width="820" alt="Ditty's page in Bento, with a button to install it"></p>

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
