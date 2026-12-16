# Changes

## 0.2.0 (2026-12-16)

The store shows what each app's own pages hold, and the window fits narrower
screens.

### New

- A screenshot opens large, with arrows to the others. Escape or a click
  outside it closes it, and the page stays. Screenshots are sharp on a screen
  at 200%.
- An app's categories, icon and screenshots come from depot servers, as
  HaikuDepot's do: Haiku's for HaikuPorts, and pkg.getsente.io for Sente's.
- What is being done, as "Installing Ditty", is said at the window's foot,
  with how far it has got, whatever page is shown.
- The games of every repository are listed under Games, ready to install, as
  its store marks them. One played in Sente's Games is opened there.
- A package goes by its title in its store: "Caesar III", not "Julius".
- Bento offers to reopen once it has updated itself.
- The window narrows to one column of cards, and keeps its size and place
  between runs.
- A new icon, a bento: rice, salmon, egg and greens in a lacquer box.

### Fixed

- A package that several repositories have is the newest of them, whatever the
  repositories' priorities. An older one could hide an update.
- Stopping a download of an update of air/OS no longer ends Bento, as it could
  since air/OS's December versions; one that stalls is tried again after half
  a minute.
- The packages an update of air/OS changes are listed under its notes, not in
  a long column beside them.
- A search that finds nothing says so in the middle of the page, with what it
  looked for.

### Upgrading

- Remixes are gone: Bento no longer makes, opens or applies them. Those
  already made are left where Bento kept them.

## 0.1.0 (2026-12-13)

First public release.

### New

- Finds apps in your repositories as you type, and installs, updates or
  uninstalls them in the background while you browse.
- Updates, each chosen to install or not.
- On air/OS, the system's own updates, and a way back to an earlier one.
- Remixes: a file that installs and removes apps to make a system, made by
  search and applied as a whole.
