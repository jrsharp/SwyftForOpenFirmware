Swyft for Open Firmware
====

The Canon Cat's editor, running in the Open Firmware of a PowerPC
Macintosh, or of a PC started from a USB stick, with no operating system
started.

![The editor on its start-up text, which is also a boot menu](docs/welcome.png)

![LEAPing: hold a key, type what you see, and you are there](docs/showcase/leap.gif)

**[SHOWCASE.md](SHOWCASE.md) shows the rest of what it does.**

Jef Raskin began the Macintosh project at Apple; the Canon Cat (1987) is
the computer he went on to design with the engineers of Information
Appliance Inc., the company he founded.  It has no files, no applications
and no modes.  There is one text; you type into it, and you move through
it by LEAPing: holding a key and typing a few letters of where you want to
be.  Information Appliance's programmers wrote its software in Forth, and
their source has survived.

New World Macs have a Forth of their own: Open Firmware, the program in
ROM that runs before any operating system does.  This project gives
that Forth the Cat's original v2.40 source text, unmodified, and has it
compile the editor at start-up.  A small layer of new Forth stands in for
the Cat's screen, keyboard, timer and disk.

The two command keys beside the space bar are the LEAP keys; the Cat had
its two LEAP keys just below the space bar.

It is also a working boot loader.  The text the editor starts with is a
boot menu: LEAP to a line, press a key, and Mac OS X (or anything else the
firmware can start) boots.  The PowerBook it was developed on is set up
this way: it starts in the editor, and Mac OS X and OpenBSD are booted
from its menu.  Or stay, and write.

It runs on PowerBook G4s (12", 15" and 17") and under qemu's OpenBIOS.
It also runs on x86 qemu and has been confirmed on the Dell Latitude D610.
The editor's core and the calculator have been brought over so far: about
12,200 of the 33,300 lines of the Cat's source, a little over a third,
are compiled.  See "What works and what does not" below.

The name is from the Swyft, the machine Information Appliance developed
before licensing the design to Canon, who produced it as the Cat.

Installing on a Mac (from Mac OS X)
----

    sh install.sh

fetches the Cat's source from the Internet Archive, copies everything
to /swyft on the startup disk, and prints the command to type.  Then
restart holding command-option-O-F and, at the firmware's prompt, type
that command:

    boot hd:3,\swyft\apple.fth        (your partition number may differ)

It compiles quickly and the editor appears.  ctrl-C goes back
to the firmware prompt; from there  `boot hd:,\\:tbxi`  starts Mac OS X.

If an old Mac OS X cannot manage the download, install.sh says which seven
files to fetch on another machine.

To make the Mac start in the editor every time:

    sh install.sh --autoboot       (sets boot-device, and boot-command to boot)
    sh install.sh --uninstall      (puts boot-command back)

Holding option at power-on still brings up Apple's own boot picker, and
command-option-P-R resets the firmware's settings entirely.  Choosing a
disk in System Preferences > Startup Disk undoes --autoboot.

install.sh --autoboot has been run on a PowerBook G4, which then started
in the editor and asked for its keys there.  Still, treat --autoboot with
care until you have seen the manual boot work on your machine.

Keys
----

    command (either side)   LEAP backward (left) / forward (right): hold it,
                            type a few letters of where you want to be, let go
    option while LEAPing    LEAP AGAIN: on to the next match
    tap a command key       creep one character
    both command keys       highlight everything between your last two places
    delete                  ERASE
    option-Z                UNDO (again to undo the undo)
    cursor keys             left and right creep; up and down move a line
    the PAGE key you chose  a page break; with shift, a document break
                            (ctrl-L and ctrl-K do the same).  LEAP to one
                            as to any character: hold LEAP, press PAGE
    F1, F2                  the backlight, down and up (where the
                            firmware has a way to set it)
    ctrl-C                  leave the editor for the firmware prompt (on a
                            PC, the prompt comes up over the text, and
                            bye  or ctrl-C goes back to it)

Option is the Cat's USE FRONT key: hold it and press a key for the command
the Cat had printed on the front of that key.  The pairings are the Cat's
own, taken from the command table in its source.

    option-   Cat command              here
    Q         UNDERLINE                works    (on highlighted text)
    W         BOLD                     works    (on highlighted text)
    E         CAPS                     works    (on highlighted text)
    T         JUSTIFY                  works    (left, centre, right, both)
    U         LINE SPACING             works    (1, 1 1/2, 2)
    [         LEFT MARGIN              works    (see "Margins", below)
    -         INDENT                   works    (see "Margins", below)
    =         RIGHT MARGIN             works    (see "Margins", below)
    ,         SORT                     works    (highlighted lines; with
                                                shift, descending)
    N         EXPLAIN                  works    (hold it: says why the Cat
                                                last beeped)
    L         DISK                     works    (see "Saving", below;
                                                with shift, erases a disk)
    delete    ANSWER                   works    (hands text to the firmware)
    A         COPY                     works    (see "Moving and
                                                copying", below)
    X         LOCAL LEAP               compiled, untried
    tab       SET/CLEAR TAB            compiled, untried
    \         DOCUMENT LOCK            compiled, untried
    ctrl-L    TITLES (on PAGE)         compiled, untried
    /         KEYBOARD I/II            compiled, untried
    `         SETUP                    not there yet
    G         CALC                     works    (see "Calc", below; only
                                                under qemu so far)
    J         PRINT                    not there yet
    V         LEARN                    not there yet
    O         ADD SPELLING             not there yet
    return    SEND                     over the network (see "The phone")
    '         PHONE                    over the network (see "The phone")
    D         SEND CONTROL             not there yet
    0 to 9    the LEARN strings        not there yet

A command that is not there yet flashes the screen and does nothing else.

Moving and copying.  There is no paste, because nothing is kept out of
sight: the text itself is moved.  Highlight it (LEAP to one end, LEAP to
the other, both command keys), then LEAP to where it should go; when you
let go of the command key the highlighted text is put there, and it
stays highlighted, so another LEAP carries it further.  Nothing moves
until you let go, so LEAP AGAIN (option), or more letters, can be used
to find the place first.  A tap on a command key does not move the
text: it drops the highlight.  So does a LEAP that ends inside the
highlight.  To copy, press COPY (option-A) with the text highlighted:
a second one appears, highlighted, to be moved in the same way.  UNDO
puts a moved text back.

Margins.  The left margin, indent, right margin and tabs are set on the
ruler: hold option, press the command's key, and keep option held; a
marker appears on the ruler.  Tap the command keys to move it left or
right, then let go of option.  The setting applies to the paragraph the
cursor is in (or the highlighted paragraphs).  Shift with the command's
key puts the default back instead.

What differs from the Cat, because the keyboard does: ERASE and UNDO were
keys of their own (UNDO is USE FRONT-Z, which the Cat left unused: the
Mac's firmware takes ctrl-Z for itself and drops to its prompt; on a
serial console ctrl-Z is UNDO as well); the cursor keys are an addition;
and three commands sat on keys a Mac does not have, so they are on keys
the Cat left unused: LEFT MARGIN on [ (the Cat's plus/minus key), SETUP
on ` (its 1/2 key) and DOCUMENT LOCK on \ (its lock key).

The keyboard table is US only.  The first time it starts on a machine
the editor comes up with an empty text and asks there, as a program
does (see "Programs"), for you to hold, in turn, the keys you want for
LEAP backward, LEAP forward and USE FRONT, and then to press one for
PAGE.  It keeps the answer in NVRAM (as a comment line in nvramrc;
nothing else there is touched), and then reads the disk as at any other
start.  (It used to ask at the firmware's console, before the editor;
a Mac set to start in the editor shows nothing printed there, and sat
with a black screen.)  Any key the firmware can see held will do: a PowerBook G4 12"
does not tell its two command keys apart, so there the small enter key
serves as LEAP forward.  The Cat had a key of its own for PAGE, and
LEAPing to page breaks was how one moved through a long text, so pick
one that is easy to reach and that you do not type with: esc, a function
key, the second option key if the firmware tells it from the first.  To
choose again, type  keys  on a line of its own and press ANSWER (or
stop the start-up with a key and type it at the prompt).  Keys chosen
before there was a PAGE key are kept, without one.  Asking in the text
has been seen working on a PowerBook G4 that starts in the editor, and
the keys are still there after it is switched off: the firmware keeps
its settings in memory until it restarts or shuts down, so it is told to
write them to NVRAM at once.

The gauge at the right of the ruler, E to F, showed on the Cat how much
of its memory the text had filled, which was also how much of a disk it
would fill; it shows the same here.  On a Mac with a battery it can be a
fuel gauge for the battery instead, F being full: after the keys, the
start-up asks which you want, and keeps that answer with them.  (A Mac
whose keys were chosen before the gauge was asked about is asked that
one question the next time it starts.)  The battery is read through a
word of the firmware that Apple does not document, and which the 17" has
under another name than the 12"; where both are missing the question is
not asked.  A battery that is flat and one that has been taken out both
read as empty.

Saving the battery.  Open Firmware does nothing to save power, and a
PowerBook G4 12" sitting in the editor drew 17.4 W.  Three things are
done about it on that machine.  While no key is waiting the processor
is rested until the next tick of the firmware's clock, a thousandth of a
second, which brought the 17.4 W to 13.7 W.  After two minutes with no
key the backlight goes to half, and the next key brings it back; the
backlight at full was 3.8 W of the total.  And F1 and F2 step the
backlight down and up (the level is not kept when the Mac restarts).
Each uses words of Apple's firmware that are not documented and is left
out where they are missing; the processor is rested only on the kind
that was measured (a 7447A).  To try it on another G4, stop the start-up
with a key and type  `nap? on`  before  `swyft` ; if the editor then
stands still, that Mac cannot do it.

Calc
----

Type a calculation into the text, highlight it (LEAP to one end, LEAP
to the other, press both LEAP keys) and press USE FRONT-G.  The
calculation is replaced by its answer, which is shown with a dotted
underline and keeps the calculation behind it.

    3+4             7.00
    10/4            2.50
    9-12            -3.00
    sqrt(16)        4.00
    total:3+4       7.00    ( a name, then a colon: the answer has a name )
    total*2         14.00   ( and can be used in another calculation )

A calculation that cannot be worked out is left as it was, with the
cursor on the character at fault, and EXPLAIN says why.  These have been
seen working under qemu; none has been tried on a Mac yet.  Not tried at
all: the other functions ( sum, avg, abs, int, use ), getting the
calculation back from an answer, answers that change when a value they
use changes, and texts with calculations read from a disk (which is not
written: such a text loads, but its answers are not live).

Saving
----

It saves to a standard USB floppy drive: tested with a TEAC FD-05PU on
a PowerBook G4 12"; other drives should work, and reports are welcome.
With the drive plugged into the Mac (not into a hub) and a 1.44 MB disk
in it, the disk works as the Cat's did.  USE FRONT-L
(DISK) saves the text if you have changed it; if you have not, or the
text is empty, it reads the disk's text in.  At start-up, a disk that
holds a text is read and the editor opens on it, in place of the
start-up disk (below).  Only the tracks the text needs are read or written, about
a second each.

The firmware has no driver for such drives; src/apple-ufi.fth is one.
It knows a drive by its USB class (UFI, which nearly all USB floppy
drives speak) and takes the endpoints from the drive's own descriptor,
so nothing in it is particular to the TEAC.  It does need the drive to
report status on an interrupt endpoint, and it uses words of the USB
controller node that Apple does not document: they are there on the
12", and have not been looked for on other Macs.  A drive it does not
know is left alone, and the editor runs as it does with no drive.

The disk is not one a Canon Cat could read, and a Cat's own disks
cannot be read: the Cat put ten sectors on a track, which these drives
cannot do.  The Cat's 1600 sectors are kept in the first 1600 of the
disk's 2880.

A new disk needs no preparing, on the Cat or here: DISK with a blank
disk in the drive records the text on it.  As on the Cat, a disk that
is neither blank nor one of the editor's own is never written to: DISK
beeps (EXPLAIN says why).  To use such a disk, erase it: hold USE FRONT
and shift, press L (DISK), and when the screen asks, press ERASE (delete)
with USE FRONT still held; letting go of USE FRONT instead leaves the
disk alone.  The same keys erase one of the editor's own disks.  A disk
counts as blank when its first track is one byte repeated, which is
what erasing does to it; the rest of the disk is not wiped.  Floppies
sold formatted for a PC are not blank, so each needs erasing once.  A
disk that was never formatted at all cannot be used: these drives,
unlike the Cat's, cannot write to one, and formatting is not written.

As on the Cat, a changed text is only recorded over the disk it came
from.  With another of the editor's disks in the drive, DISK does nothing
but blink, and EXPLAIN says what the choices are: put in the text's own
disk or a blank one, or erase the text and press DISK to read this one.

Taking a text to another computer, and back
----

tools/swyftdisk.c turns a disk the editor has saved into RTF, which
TextEdit, AppleWorks, Pages and Word all open, or into plain text; and
it makes a disk the editor reads out of RTF, RTFD, plain text, PNG and
PBM files.  It is
one file of plain C:

    cc -o swyftdisk tools/swyftdisk.c
    swyftdisk /dev/rdisk2 > text.rtf        (-t for plain text)
    swyftdisk -d letter /dev/rdisk2         (a file for each document:
                                             letter1.rtf, letter2.rtf ...)
    swyftdisk -b letter /dev/rdisk2         (the same, as RTFD: use this
                                             for TextEdit if there are
                                             pictures)
    swyftdisk -w /dev/rdisk2 a.rtf b.png    (make the disk: a document
                                             for each file)

On Mac OS X, put the disk in, answer Ignore when the Finder says it
cannot read it, and give the drive's raw device ( diskutil list  names
it); or work on a copy of the disk in a file, made and written back
with dd.

Reading, the RTF keeps bold and underline, page breaks, and each
paragraph's margins, indent, line spacing, alignment and tab stops
(decimal ones too), in Courier at ten to the inch, as the Cat printed.
A document break starts a new file with -d, and is a page break
without.  Pictures come out as PNG: inside the file in RTF, which Word
and LibreOffice show, or as files in the RTFD, which is what TextEdit
wants; -t says only that there was one.  One with text beside it on the
screen has that text after it in the same paragraph.  Characters outside ASCII come out as "?".

Writing, the same things are taken from the RTF, and everything else
in it (fonts, sizes, colours, tables, headers) is left out.
PNG pictures are taken too, from RTF and RTFD or as files by
themselves, as are PBM files: colours and greys become dots, and one
wider than the screen is shrunk to it.  One that swyftdisk wrote goes
back dot for dot.  Text after a picture in the same paragraph goes beside
it, level with its middle.  They are fitted to the 12" and 15" screens.  JPEG,
TIFF and the rest are left out, and it says so.
Margins are rounded to whole characters of the Cat's 80, curly quotes
and dashes become plain ones, and any other character outside ASCII
becomes "?".  The editor opens such a disk with the cursor at the end
of the text.  Like the editor, -w will not write on a disk that is
neither blank nor new: -f makes it, and then whatever was on the disk
is lost.

What has been tried: disks made by the editor under qemu and read by
swyftdisk; those written back by swyftdisk -w and opened by the editor
under qemu, with bold, underline, a centred paragraph, line spacing, a
page break and two documents all as they were; and plain text.  Pictures,
saved by the editor under qemu, in an RTF opened by LibreOffice.  A real
floppy, written by swyftdisk -w and opened by the editor, on a PowerBook
G4 17".  RTF that LibreOffice wrote has been read, but not yet Word's.

The phone
----

The Cat had a modem: PHONE dialled the highlighted number, SEND sent the
highlighted text, and what came back was put into the text.  Here the
line is a network connection, over the machine's Ethernet:

  - Type where to call on a line of its own, in the form Plan 9 uses:
    `tcp!host!port`, or just a host for port 23 (telnet).  The host is a
    name or an address: `tcp!192.168.1.20!5555`, `telehack.com`.
  - With the cursor on that line (or the text highlighted), press
    USE FRONT-' (PHONE).  The editor stands still while it gets an
    address from the network (DHCP), looks the name up and connects;
    a message says so if any of that fails.
  - What arrives is put into the text at the cursor, whenever you are
    not typing: letters and line ends only.  There is no terminal here,
    so the codes with which the far end would move a cursor or colour
    its text are left out, and a telnet server's questions about the
    terminal are all refused.
  - USE FRONT-return (SEND) sends the highlighted text, or the line the
    cursor is on, with a return after it.
  - PHONE again hangs up.
  - As on the Cat, a light on the ruler shows the phone: a telephone
    with WAIT while the call is being placed, and with TCP (where the
    Cat showed its modem's speed) for as long as the call is up.  Through
    a WaveLAN card it is the speed again: 11M, 5.5M, 2M or 1M; and
    that stays, without the telephone, while the card is joined.  A
    PowerBook's Ethernet and the Dell's own show 10M, 100M or 1G, from
    the first call on.
  - On a PC the machine stays on the network after the first call (or
    after  wifi ), keeps its address, and answers pings while the
    editor is waiting for a key.

The TCP/IP underneath is not ours.  It is the network stack of
FirmWorks' Open Firmware (the ofw/inet directory of
github.com/MitchBradley/openfirmware, MIT licence, Copyright 2006
FirmWorks), loaded as it is; install.sh and tools/fetch-ref.sh fetch it, and
src/ofw-shim.fth supplies the words of FirmWorks' Forth kernel that
Apple's firmware and OpenBIOS lack.  Without those files the editor
starts as before and PHONE says there is no line.  It adds to the time
the editor takes to start.

Nothing is encrypted, so the far end should be on your own network or
a machine there should place the call onward.  The Cat's own SEND and
receive code is not what is running.  Tried so far: a PowerBook G4 12"
calling a listener on the same network, a gopher page on a Dell Latitude
D610, and under qemu; ROADMAP.md says where it is meant to go.

A terminal
----

A bulletin board does not send lines of text to be kept; it draws on a
screen it takes to be its own, and what it sends, put into a text, is a
litter of cursor movements.  For a far end like that there is a
terminal, and it is the one place here that leaves the single text
behind, on purpose and only for as long as the call lasts.  Type

    vt bbs.example.org            (or  vt bbs.example.org!6800 , with a port)

on a line and press ANSWER.  The text gives way to a screen of 24 lines
of 80 characters, in the Cat's own type, that the far end writes on as
on a VT100; what you type goes to the far end and nowhere else.  PHONE
(USE FRONT-') hangs up and the text is back as it was.  On a serial
console that is ctrl-U and then ' , and ctrl-U twice sends one ctrl-U.
If the far end hangs up first, its last screen stays until a key is
pressed.

It does what a VT100 did with the cursor, erasing, the scrolling region,
bold, underline and reverse, and a VT102's inserting and deleting; it
tells a telnet host that it is a VT100 of 80 by 24.  There is no
colour.  Line-drawing characters, and an IBM PC's characters above 127,
are shown as the nearest of  + - | #  so that boxes keep their shape.
Nothing of the call is kept: to keep something, it has to be a far end
PHONE can call, into the text.  Tried so far: under qemu against a
test of our own, and on a PowerBook G4 calling telehack.com.

Gopher
----

Gopher suits the Cat: its menus and files are plain text, and here a
page of it is plain text in the document, to LEAP in, copy from and
keep.  It runs over the phone's line.

  - Make a new document (shift with the PAGE key) and type a gopher
    address as its only line: `gopher://gopher.floodgap.com/`, or
    with a port, a kind and a selector, `gopher://host:70/0/about.txt`.
  - With the cursor on that line, press USE FRONT-' (PHONE).  The page
    is fetched and takes the place of the rest of that document, and
    only of that document: what you keep elsewhere is not touched, and
    the text does not grow with every page read.  The document is
    given the full width of the page, since gopher is laid out for
    eighty columns.
  - In a menu, the lines that lead somewhere begin with a number, as
    the boot menu's do: `12/` is another menu, `12?` a search, `12*` a
    picture, `12>` a telnet call, a bare `12` a text file.  LEAP to one
    and press PHONE.  Line 0 goes back.
  - A telnet call (kind `8`) is not a page: the terminal takes the
    screen (see "A terminal"), and PHONE again hangs up and brings the
    menu back as it was.  If the menu gave a name to log in with, it is
    not typed for you.
  - A `gopher://` address in any other document can be PHONEd too, with
    the cursor on it: the page opens in a new document, after the one
    the address is in.  (In a gopher document it is followed in place.)
    So a page's first line, copied into your notes, is a bookmark.
  - A `12?` line wants something typed: words to search for, or
    whatever else its menu asks (it is gopher's only way to ask).  The
    page shows what the line said; type your reply after the question
    mark it leaves you at, and press USE FRONT-return (SEND).
  - A picture (a menu line of kind `p`: a raw PBM file, one bit to a
    pixel) is shown in the document, centred, and moves with the
    text.  See "Pictures", below.
  - To keep something, copy it into another document before going on.
  - A gopher document saved on a disk is taken up again where it was
    left: where each line leads, and the pages come from, are kept
    in the text with it.
  - If something fails, hold EXPLAIN for the reason.

Kinds other than menus, text, searches, telnet calls and PBM pictures
(other pictures, programs, links to the web) are listed but lead
nowhere.  A page is cut off at
about 24,000 characters.  Tried on a PowerBook G4 12" and under qemu.

`net.` typed on a line and given to the firmware with ANSWER says how
the network line stands: whether the card is on, how many frames it
has sent and heard, and the addresses in use.

Pictures
----

A picture got by gopher is part of the text: highlight it, with LEAP,
and it can be copied into any document, erased, brought back with UNDO
and saved on a disk like anything else.  On the screen each line of it is a
blank and a return, with fourteen rows of the picture laid over them;
erase one of those lines and that strip of the picture goes.

The Cat hid a paragraph's format and a calc formula in its text as bytes
that nothing shows or searches, and a picture is kept the same way
(src/picture.fth).  It costs two bytes of text for eight pixels: a
picture 561 by 420 is about 46,000 to 60,000 bytes, and there is room for
about 260,000 in all, pictures and text together, with some left free
to work in.  A picture too long for the room is cut off at the bottom.

One wider than the screen is thinned to fit, roughly.  A picture is
kept as it was fitted to the screen it was got on, so on a Mac whose
screen has another shape it is a little squashed or stretched.

The boot menu, and talking to the firmware
----

The editor starts from a floppy, if there is one in the drive with a text
on it.  If not, it starts from the file floppy.bin in the /swyft folder: a
disk that is always there.  The firmware cannot write to it, so it is a
write-protected one, and to keep what you change you need a floppy (put a
blank one in and press DISK).

The boot menu is on that start-up disk.  It is made from an ordinary
document, disk/welcome.rtfd, which opens in TextEdit.  To make your own,
change a copy of it and turn that into a disk:

    tools/mkfloppy.sh mine.rtfd         (makes build/floppy.bin)

and put that in /swyft.  If you call your copy disk/welcome.local.rtfd,
tools/mkdist.sh uses it every time it makes build/swyft/, and git leaves
it alone.  RTF, plain text and PNG pictures will do too, and several files
make several documents.

Each menu line is an icon, if you like, a label, a tab, and a firmware
command.  An icon is a picture with the line's text after it: in black and
white, 64 dots across at most if the labels are to line up.

ANSWER hands the line the cursor is on (the part after its last tab) to
the firmware, and puts whatever the firmware prints in reply into the
text.  Highlight something first and only that is sent, which is how the
Cat itself talked to its Forth.  So any firmware command can be typed and
run from the text:  printenv ,  devalias ,  words .  A highlighted text may
run over several lines, with  \  comments, so Forth definitions can be
written in the document and sent whole.  (The firmware counts in hex
unless told  decimal .)

The firmware's  words  and  sifting TEXT  list its dictionary, which our
own words are in too.  The Cat's words are kept in a dictionary apart:
cwords  lists that, and  csifting TEXT  the names in it with TEXT in
them ( csifting gauge ); a number of the Cat's is shown with its value.

Programs.  A program here is what it was on the Cat: a word, started by
giving its name to the firmware with ANSWER.  Its questions and results
are put into the text.  To ask for something it uses the Cat's own
word for that,  query ( -- addr len ) :

    : greet  ." What is your name?"  query  ." Hello, " type ;

While it waits the whole editor is there to use.  ANSWER sends it the
highlighted text, or the line the cursor is on, and it carries on.
ctrl-C stops it.  say ( -- )  puts what it has printed so far into the
text at once, without waiting for anything.  Tried only under qemu so far.

What works and what does not
----

Works: typing with word wrap, the ruler, LEAP and LEAP AGAIN, highlighting,
ERASE, UNDO, moving and copying, page and document breaks, bold, underline and capitals,
justification, line spacing, margins and indent, sorting, EXPLAIN, the
display scaled to the panel, starting from a disk image, ANSWER, booting
Mac OS X and OpenBSD from the menu, starting as the boot device.  The
table under "Keys" says which of these have been seen working; some only
under qemu so far.

Not yet:
  - It has run on three machines, PowerBook G4s of 12", 15" and 17".  The 17"
    has not run a build with Calc or with the choosing of keys; the 12"
    has, and starts in the editor.  Other New World Macs may need
    work; src/probe.fth reports what a firmware provides, and  `keys` ,
    `diag`  and  `keylog`  at the prompt show what the keyboard is doing.
  - Saving to a USB floppy drive (see "Saving") works on a PowerBook
    G4 12" with one drive, a TEAC FD-05PU: saving, starting again from
    the saved disk, no disk in the drive and no drive at all.  No other
    drive and no other Mac has been tried, nor a 720 K disk.  If the
    drive stops answering in the middle of a transfer the machine
    hangs.  Refusing a disk that is not the editor's, and erasing one,
    have been tried only under qemu.
  - Resting the processor has been measured on one machine, a
    PowerBook G4 12", and is off on any other kind of processor.  The
    dimming level is that machine's too.
  - Without a floppy drive nothing you type is kept: the firmware cannot
    write files.  A raw device can be named as the disk instead
    ( " usb1:" set-disk  before  swyft ), which the save code then
    overwrites whole; that has not been tried on hardware.
  - The phone (see "The phone") has made only short calls on one
    machine; long sessions, a lost connection and a network without
    DHCP have not been tried.
  - PRINT, SEND CONTROL, LEARN, SETUP and spelling are not compiled.
    CALC is, but only its simplest uses have been tried, and those only
    under qemu.
  - Local LEAP, tabs, document lock and titles are compiled but
    have not been tried.
  - The screen flashes instead of beeping.  EXPLAIN shows a short message
    for the last error, but the Cat's own help texts are not included.
  - Reading genuine Cat disk images is written but untried.
  - The menu entries other than Mac OS X have not all been tried.

Under qemu
----

    tools/fetch-ref.sh        # fetch the Cat source and manuals into ref/
    tools/run.sh -i           # boot qemu-system-ppc; type  swyft  at the prompt
                              # (no window: WINDOW=1 tools/run.sh -i shows the
                              # screen, and the keys still go in the terminal)
    tools/mkdist.sh           # gather what a real machine needs in build/swyft/
    tools/showcase.sh leap    # record one of the pictures in SHOWCASE.md

On a serial console no key can be held, so LEAP is sticky: ctrl-F / ctrl-B
to LEAP forward / backward, type the pattern, ESC to let go (the same key
again is LEAP AGAIN, the other one highlights); ctrl-N / ctrl-P creep;
ctrl-U then a key is USE FRONT with that key; ctrl-O holds USE FRONT down
until ctrl-O again.

On a PC's Open Firmware
----

    tools/pc-rom.sh           # build FirmWorks' Open Firmware for a PC
    tools/run-pc.sh -i        # boot qemu-system-i386; type  swyft  at the prompt
    tools/pc-stick.sh         # a disk image that starts it on a PC with a BIOS:
                              # build/pc/swyft-stick.img, to write over a USB stick
    tools/pc-stick.sh -q -i   # ... and try that image under qemu
    CPU=486 tools/pc-stick.sh # the same for a 486: build/pc/swyft-486.img (CPU=486
                              # goes before pc-rom.sh and the pc-linux scripts too)

The same editor on FirmWorks' own Open Firmware, the one the network
stack comes from, on an x86 processor.  Under qemu the files come from a
pack put in memory, not from a volume; tried there are the editor and its
start-up disk, Calc, Sort, ANSWER, and gopher over the firmware's own TCP.

The stick is for a real machine, one whose BIOS can start from USB (it
does not start under UEFI).  GRUB is on it, and loads the firmware, the
pack, and a file of Forth that the firmware runs; GRUB also puts the
screen in a graphics mode first, since this firmware's own way of asking
the BIOS for one fails.  The machine then goes straight into the editor;
while it starts, two rows of small squares along the top of the screen
show how far the firmware and then the compiling have got.  The
firmware's prompt is on the serial port (115200 baud), not the screen.
On a PC with a USB keyboard, hold shift as GRUB starts; the keyboard then
works, but a USB floppy drive does not.  (Not yet tried with a real USB
keyboard.)

A PC's start-up disk is made from disk/welcome-pc.rtfd, with a PC's
keys in its text and a boot menu of its own.  This firmware can load a
Linux kernel from a file itself, but it cannot start a disk the way a
BIOS does, from the disk's first sector, which is how Windows, DOS and
most systems' own loaders begin.  GRUB can.  So `boot hd` (the first
hard disk; `boot hd2` the second, `boot hd:2` the first one's second
partition) leaves a note and restarts the machine, and the GRUB on the
stick, finding the note, starts that disk instead of the firmware.  The
note is left twice, in memory and in the clock chip's alarm registers,
since a BIOS may clear memory on the way; GRUB says which it found and
wipes both.  It works only when started from the stick.  It has been
tried under qemu, with a disk of our own that says it has started, and
on a Dell Latitude D610.

`boot linux` is the other kind: the firmware starts a Linux kernel
itself, with no restart. tools/pc-linux.sh builds one to carry in the
pack, as small as it could be made: a 32-bit kernel (6.6, built for a
Pentium M) with a console on the screen and the serial port, the PC's
keyboard, and busybox inside it, 3 MB in all. It has drivers for the
Dell's network card (Broadcom, tg3) and for those qemu offers, and asks
for an address by DHCP as it starts. It has one for a WaveLAN card too:
if the editor was on a wireless network, Linux is told its name (and WEP
key, which anyone at that machine can then read in /proc/cmdline) and
joins it. The words are the editor's: `wifi NAME`, `wifis`, `wifi-key KEY`
and `wired`. That needs the wireless tools, from pc-linux-tools.sh. busybox brings ping, telnet, nc,
wget (https too, through its ssl_client), tftp, ftpget, traceroute,
nslookup, whois and an httpd; and tools/pc-linux-tools.sh builds a few
more that busybox has not, each one static so it stands alone: an ssh
client and scp (dropbear), tcpdump, socat, and iwconfig. A little `scan` looks for
open ports in place of nmap. The network has been used under qemu and on
the Dell, with its own card (ssh and telnet to other machines). It reads
and writes USB floppy drives and sticks, with dd and swyftdisk, though
not the PC's own hard disk; ed is there to edit with; and `forth` is a
Forth, the one FirmWorks' firmware is itself built with. It needs the
kernel's source, which pc-linux.sh fetches (about 140 MB); the extra
tools need a small musl cross-toolchain, which pc-linux-tools.sh fetches
(run it first, if you want them). Neither is built unless you run its
script; the stick is then made with whatever is there. `reboot -f` in
its shell comes back to the editor. More words after `boot linux` go to
the kernel.

The PC's keyboard is read as well as the console (WINDOW=1 shows the
screen: click in it, and ctrl-alt-G gives it every key).  The keys held
are the two Alt keys for LEAP, left for backward and right for forward,
and a Windows key, the menu key or right Ctrl for USE FRONT.  Page Up and
Page Down are PAGE; left Ctrl is control, as on the console (ctrl-Z is
UNDO, ctrl-C leaves the editor).

The floppy drive is the Cat's disk, as in "Saving" above, with 1.44 MB
disks.  An old PC's drive is on a controller of its own (src/pc-fdc.fth;
tried only under qemu, with `-fda`).  A laptop's floppy module is often
a USB drive, even in its own bay, and so is the Latitude D610's, an NEC
UF000x: src/pc-ufi.fth drives those, and on that Dell a disk opens at
start-up, saves, and reads back.  That drive is slow to answer after a
start, and did not say by itself how a command went, so it is asked.
When something is wrong, EXPLAIN says what; `ufi?`
(and ANSWER) puts a report on the drive into the text.  After plugging a
drive in while the editor is running, `floppy` (and ANSWER) looks for it.

The disks are the ones the PowerBook writes, so one should pass between a
Mac and a PC, though that has not been tried.  The small Linux reads them
too: there `swyftdisk` turns a document into a disk the editor opens, or
reads back what the editor saved.

How it works
----

All of it is Forth, loaded as text by the firmware:

    src/apple.fth           entry point and platform layer for Apple's firmware
    src/apple-keys.fth      the keyboard, read from the firmware's key map
    src/apple-first.fth     the first start on a machine: the keys, asked
                            for in the text
    src/apple-ufi.fth       a USB floppy drive as the disk
    src/apple-out.fth       collecting what the firmware prints, for ANSWER
    src/apple-batt.fth      how full the battery is, for the gauge
    src/apple-power.fth     resting the processor, and the backlight
    src/apple-line.fth      the Ethernet card, for the phone
    src/apple-link.fth      how fast its cable is, for the ruler
    src/net.fth, net-fw.fth  the phone's line: FirmWorks' TCP/IP as device nodes
    src/ofw-shim.fth        words of FirmWorks' kernel that their stack needs
    src/picture.fth         pictures in the text
    src/gopher.fth          gopher, in a document of its own
    src/query.fth           how a program asks for something
    src/vt.fth              a VT100 terminal, for calls that need one
    src/pc-ok.fth           the firmware's  ok  prompt on a PC's own screen
    src/ne2k-openbios.fth   a network card driver for testing under qemu
    src/plat-openbios.fth   the platform layer for qemu's OpenBIOS
    src/out-openbios.fth    collecting what OpenBIOS prints, for ANSWER
    src/plat-pc.fth         the platform layer for FirmWorks' firmware on a
                            PC, where numbers are kept low byte first
    tools/pc-ofw.patch      what is changed in that firmware to be started by
                            GRUB, and tools/pc-ofw-config.fth, how it is built
    src/pc-keys.fth         a PC's keyboard: the held keys, from its scan codes
    src/out-pc.fth          collecting what that firmware prints, for ANSWER
    src/net-pc.fth          the phone's line over its own TCP
    src/pc-fdc.fth          the PC's floppy drive as the Cat's disk (/isa/fdc)
    src/pc-ufi.fth          the same for a USB floppy drive, and taking the
                            USB controllers from the BIOS
    src/pc-bcm.fth          the Dell's network card (Broadcom BCM5751), and
                            src/pc-bcm-node.fth, which makes it a device
    src/pc-slot.fth         the Dell's PC Card slot, and src/pc-wavelan.fth, a
                            Lucent WaveLAN card in it: type  wifis  and press
                            ANSWER.  docs/WAVELAN.md tells how it was done
    src/net-line.fth        the line itself, whichever stack carries it
    src/kernel.fth          tForth front end: reads the Cat's source text and
                            compiles its definitions into native firmware
                            definitions (postfix to, locals, tokens, tForth
                            loop rules, host and target name spaces)
    src/asm68.fth           the Cat's 68000 assembler syntax, but each
                            mnemonic compiles Forth that acts on virtual
                            registers, so the code words carry over as written
    src/selftest.fth        a check of the code generator on this firmware,
                            run at every start-up
    src/prims.fth           tForth kernel words in terms of the firmware's
    src/thread.fth          the tForth inner interpreter, for token code
                            made at run time (what Calc compiles)
    src/port.fth            replacements for Cat hardware: key events, timer
                            ticks, frame buffer, disk, and ANSWER
    src/boot.fth            which line ranges of which source file to compile
    src/dict.fth            the parts of the Cat's dictionary that Calc uses
    src/start.fth           cold-start state and the  swyft  word
    src/probe.fth           not part of the editor: run on their own, they
    src/probe2.fth          report what a firmware provides

There is no 68000 emulator and no Cat ROM: this is a port of the editor's
source, not an emulation of the machine, so software that depends on the
Cat's ROM addresses or hardware will not run.

The disk code keeps the Cat's own layout (the Cat's RAM written out from
track 3, with an id block of pointers in front) and reads it with the Cat's
own reader.  floppy.bin is an image of such a disk, which
tools/swyftdisk.c makes.

To change disks from inside the editor, type  insert NAME  on a line of
its own (NAME being another image file in /swyft) and press ANSWER: the
text on that disk replaces the one on the screen.

Credits
----

The Canon Cat is the work of Jef Raskin and the staff of Information
Appliance Inc.  Its tForth manual credits the Cat to Jef Raskin, Dr. James
Winter, Terry Holmes, Minoru Taoyama, Jonathan Sand, John Bumgarner, Paul
Baker, Jim Straus, Dave Boulton, Charlie Springer, Scott Kim, Ralph
Voorhees, Richard Kraus, Kouji Fukunaga, Kazuhiro Nakamura, Naohisa
Suzuki, Shigeru Ishida and Susumu Takase.

The Cat's source and manuals are copyright Information Appliance Inc. and
are kept by the Internet Archive (items CAT240SC, tForthManual and
TechnicalDocumentationForTheCanonCatEditorSep88).

The port was written with Claude.

The code in this repository (the Forth in src/, the scripts, the start-up
text) is under the MIT licence; see LICENSE.  That does not extend to the
Cat's source, which install.sh and tools/fetch-ref.sh download.  The
network stack that tools/fetch-ref.sh also downloads is FirmWorks', under
the MIT licence too; src/ofw-shim.fth has a few definitions copied from
it and carries their notice.
