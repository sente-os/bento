# Changes

## 0.3.6 (2026-12-24)

Sente's apps are in Bento from the start.

### Added

- Bento adds Sente's repository the first time it opens, so that every app of
  Sente's is there to install. Disabled or deleted, it stays so.

### Fixed

- Bento installs, updates and uninstalls on the newest air/OS, where it crashed.
  It needs air/OS of 24 December 2026 or newer.
- Repositories… brings its window to the front when it is open already, behind
  another or minimised.

## 0.3.5 (2026-12-24)

The sidebar can be dragged, and the search says what it is for.

### Changed

- The sidebar can be made wider or narrower by the dotted line beside it. Made
  too narrow for names, it folds to its icons, with a button on top to open it
  again. It is as tall as the window, with the bar over the page alone.
- The search has a magnifying glass and a hint in it, in place of a label.
- The signs to install, update and remove a package are drawn as in the other
  apps.
- Its description in Bento and HaikuDepot is the one on its page at
  getsente.io.

### Fixed

- On Haiku, Bento opens and closes in moments. It took minutes, as it made a
  card for each of thousands of packages before it showed any.

## 0.3.4 (2026-12-22)

A package's screenshots fill its page, and none moves as they load.

### Changed

- Bento's link in HaikuDepot opens its page on GitHub, where its source is.

### Fixed

- Screenshots on a package's page grow and shrink with the window and fill the
  width they are given, where they kept one size and left a gap beside them.
  Each appears in its place, and moves none of the others.

## 0.3.3 (2026-12-21)

A package's page shows its size, and keeps to one line what can be done with it.

### New

- A package's page shows its size: what it is to download, or what its file
  takes once installed.
- The details of an installed app of Sente's have a link to donate on Ko-fi,
  which opens Sente's page there in the browser.

### Fixed

- What a package is and what can be done with it stay on one line, however
  narrow the window and however many buttons there are.
- A package's page no longer shows its website, which was text that opened
  nothing.

## 0.3.2 (2026-12-21)

Updates and changes go ahead while a server does not answer.

### Fixed

- Updates and changes of packages no longer wait for the look for updates: a
  server that did not answer held them up, "Waiting for another change to
  finish".
- A list of repositories that cannot be read is told of and left as it is: it
  was taken for an empty one, and written over.
- The window no longer stands still while the stores' icons are unpacked.
- About names the version it is: 0.3.1 called itself 0.3.0.

## 0.3.1 (2026-12-21)

Text stands in the middle of buttons and fields, whatever its font.

### Fixed

- Text stands in the middle of its buttons and fields, whatever its font.
- Bento says so and stops when the system names no folder for its settings, and
  no longer goes on without one.

## 0.3.0 (2026-12-19)

An update of air/OS can be discarded, and its page holds still while it works.

### New

- A paused update of air/OS can be discarded: Discard, beside Resume,
  deletes what it had downloaded, and the update is there to begin again.

### Fixed

- The picture at the head of an app's page shows whole, whatever the window's
  width: its top and bottom were cut in a wide one.
- A game its store has no icon of shows a program's, where it showed none.
- The games played in Sente's Games are found and installed there alone, as
  its emulators are, and no longer listed here as apps.
- air/OS's page keeps its buttons in place while it works, disabled: they
  went and came back, and what is under them jumped up and down.
- air/OS unticked among the updates stays unticked, and Update leaves it
  out: it was ticked again at once, and updated with the rest.
- air/OS's update says how far it has got once, at the window's foot, not
  on its page too.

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
