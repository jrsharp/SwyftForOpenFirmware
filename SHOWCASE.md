What it does
====

Each of these is the editor itself, recorded under qemu
(`tools/showcase.sh`).  The strip under the screen shows which keys are
held.  The pace is ours: qemu is slow, and a PowerBook is not.

On a Mac the two command keys are the LEAP keys, and option is USE FRONT.

LEAP
----

There is no mouse.  To go somewhere, hold a LEAP key and type what you
see there.

![LEAPing to a word, and on to the next one](docs/showcase/leap.gif)

Highlight, ERASE, UNDO
----

LEAP to one end, LEAP to the other, press both LEAP keys.  UNDO takes
back the last thing you did, and UNDO again takes that back.

![Highlighting some words, erasing them and bringing them back](docs/showcase/editing.gif)

Formatting
----

Bold, underline, justification, line spacing, and margins set on the
ruler.

![A heading made bold and centred, and a paragraph justified and indented](docs/showcase/formatting.gif)

CALC
----

A sum is worked out where you wrote it, and one can use another by name.

![Three sums in a text, the last adding up the others](docs/showcase/calc.gif)

SORT
----

![A shopping list, highlighted and sorted](docs/showcase/sort.gif)

The boot menu
----

The first thing the Mac shows is a page of text.  Some of its lines end
in a firmware command, and ANSWER carries out the one the cursor is on:
Mac OS X, OpenBSD, or anything else the firmware can start.

![LEAPing to a line of the boot menu and carrying it out](docs/showcase/boot.gif)

Forth
----

The firmware is a Forth system, so the text is a place to program it.

![A Forth word written in the text, compiled and run](docs/showcase/forth.gif)

Programs
----

A program asks its questions in the text.  While it waits you have the
whole editor, and ANSWER sends it your reply.  That is how the Cat's own
manual said programs should be.

![A program asking for a name, and greeting it](docs/showcase/program.gif)

Gopher
----

PHONE on a gopher address, anywhere in your text, brings the page into a
document of its own: menus, text, searches, and pictures too.

![Opening frstcomputer.com from an address in some notes](docs/showcase/gopher.gif)

What these can't show
----

  - Real floppies, written and read on a USB drive, and the tool that
    turns them into RTF on Mac OS X and back
  - The battery gauge, and the backlight keys
  - A PowerBook starting straight into all this, with no operating system

See [README.md](README.md) for how to install it, and for everything
else.
