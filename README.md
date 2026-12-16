# Bento

Finds, installs and updates apps on [Haiku](https://www.haiku-os.org) and [air/OS](https://airos.works).
Every app one click away, from every repository you have.

[![ci](https://img.shields.io/github/actions/workflow/status/sente-os/bento/ci.yml?branch=main&label=ci)](https://github.com/sente-os/bento/actions/workflows/ci.yml)
[![release](https://img.shields.io/github/v/release/sente-os/bento?label=release)](https://github.com/sente-os/bento/releases)
[![licence](https://img.shields.io/badge/licence-MIT-blue)](LICENSE)
![Haiku and air/OS](https://img.shields.io/badge/for-Haiku%20%C2%B7%20air%2FOS-f2cb5c)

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

On air/OS, 64-bit ARM:

```sh
pkgman add-repo https://pkg.getsente.io/airos/arm64
pkgman install bento
```

## Contributing

See [AGENTS.md](AGENTS.md).

## Licence

MIT, copyright Sente. See [LICENSE](LICENSE).
