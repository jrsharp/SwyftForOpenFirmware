Where this could go
====

Notes, not promises.  The editor runs today on Apple's Open Firmware
(three PowerBook G4s) and on OpenBIOS under qemu.  Nothing below has
been tried.

What it needs from a firmware
----

  - a Forth that can evaluate text, and some way to read the files
  - a frame buffer whose address it will give
  - a clock, and a few megabytes of memory
  - a way to see keys held down; without one LEAP is sticky, as it is
    on a serial console

It also assumes, as the Cat's 68000 did, cells of 32 bits and the high
byte first.  The source has not been gone through for either.

Other firmwares, nearest first
----

  - The other New World Macs, 1998 to 2006: the same firmware family,
    with each machine's own keyboard, screen depth, and undocumented
    words for the battery, the backlight and resting the processor.
    A Power Mac G5 is the next to try.
  - The beige Power Macintosh G3, the target of most interest: an Old
    World Mac, whose Open Firmware (1995 to 1998) is earlier, has
    faults of its own, and talks to a serial port unless told
    otherwise.  src/probe.fth is where to start.
  - OpenBIOS for SPARC under qemu: no hardware needed, and it would
    show that nothing in the core is Apple's.
  - Sun's OpenBoot on 32-bit SPARCstations, the firmware the standard
    came from: a new keyboard and screen layer, and files loaded some
    other way, probably over the network.
  - SmartFirmware (Pegasos, Efika): PowerPC, but another implementation,
    so another dialect.
  - Firmwares with 64-bit cells (UltraSPARC, IBM's SLOF): everything
    that takes a cell to be four bytes.
  - The OLPC XO laptops: low byte first, so every place the Cat's code
    takes a number apart by bytes.  The most work here, and perhaps the
    most fitting home.

Systems that keep only the device tree and have no Forth are out of
reach.

FCode
----

The standard's own portable form.  One build in FCode could be loaded
by several of the firmwares above without each having to read our text
files.

The phone
----

The Cat had a modem.  PHONE dialled the number highlighted in the text;
SEND sent what was highlighted; and whatever came back down the line was
put into the text, as if someone else were typing there.  There was no
terminal: no screen of its own for the call, no cursor that the far end
could move.  The call was more text, to LEAP through, change and keep.

On connecting, the Cat asked whether the other end was a Cat.  If it
answered, the two exchanged text with its formats, page and document
breaks and calculations; if not, the Cat simply took in the characters
that arrived, so any service that spoke plain ASCII would do.

Here the line is a network connection (README.md, "The phone"):

  - A dial string in place of a number: highlight  tcp!host!port  (the
    form Plan 9 uses) and press PHONE.
  - Under the Cat's own SEND and receive code, a stream of bytes, as
    its disk code now has sectors under it.
  - What carries the bytes.  Done, for Ethernet: the network stack of
    FirmWorks' Open Firmware (ARP, IP, DHCP, DNS, TCP; MIT licence) is
    loaded as it is, over the raw frames that an Open Firmware Ethernet
    device reads and writes, with a small file of the words it expects
    of its own kernel.  A PowerBook G4 12" has called out with it.
    Apple's own firmware TCP could not be used: it can be called but
    cannot call.  Each new firmware needs only a card (three words:
    start it, read a frame, send a frame), and whatever of FirmWorks'
    kernel it lacks.  A USB serial adapter, driven as the floppy drive
    is, is another way to a line.
  - Gopher is the first thing built on it (README.md, "Gopher"): a
    document whose first line is a gopher address, its pages replacing
    one another there, links followed by number.  Finger and a plain
    line-at-a-time shell would go the same way.
  - Pictures in a document are done (src/picture.fth, README.md
    "Pictures").  Still to do: a better thinning of wide ones in
    the editor (swyftdisk's way, shrinking and dotting afresh), and keeping the original's
    shape so that it suits any screen.
  - Still to do on the line itself: a network with no DHCP (an address
    given by hand), a call that drops, a long session, and something
    on the screen while PHONE is waiting.
  - What suits it is anything that converses in lines: a shell that
    expects no terminal, a MUD, IRC, finger, gopher.  A Plan 9 machine
    is a natural far end: its windows, like the Cat, have no cursor
    addressing and let any text be edited and sent, and it will serve
    a shell on a plain connection.  What paints a screen (most of the
    BBSes that can still be reached by telnet) does not suit it, and
    would be shown with its escape codes left out, not obeyed.
  - Cat to Cat again: two machines running this editor, speaking the
    Cat's own protocol over the network in place of copper.
  - The firmware can do no encryption.  The far end has to be on one's
    own network, or a machine there has to place the call onward.

Of the Cat itself
----

See "What works and what does not" in README.md.  Still to come over:
PRINT, LEARN, SETUP, spelling, and SEND and the phone (above).
