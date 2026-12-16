# Bento

Finds, installs and updates apps on [Haiku](https://www.haiku-os.org) and
[air/OS](https://airos.works).

![Bento on the desktop](https://raw.githubusercontent.com/sente-os/packages/main/registry/bento/screenshot-1.png)

It shows what your repositories offer as you type, and installs, updates or
uninstalls it in the background while you browse. On air/OS it also installs the
system's own updates, and goes back to an earlier one.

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
