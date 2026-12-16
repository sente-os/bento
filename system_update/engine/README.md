# air/OS's System Updater, without its window

From airos-works/haiku at 66d07a1e07c6bad188c51b62f5e1e443494ab4e2,
`src/apps/systemupdater/` and `src/system/libroot/posix/crypt/SHA256.cpp`,
under the MIT License. What differs is marked `Sente:`: an update leaves out
what the installed release had and this system removed, and renews the copies
Bento kept of those; and a transfer is ended by its own thread alone. It
shares the files in `/boot/system/packages/administrative/airos/` with
air/OS's boot loader and kernel (`airos_boot_control.h`, one of air/OS's
headers). Haiku has no such header, and there every file here compiles to
nothing.
