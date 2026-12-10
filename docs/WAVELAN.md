A driver from nothing: the WaveLAN card
====

How src/pc-slot.fth and src/pc-wavelan.fth were made, in the order it
happened, mistakes included, so that it can be done again for another
card.  The card is a Lucent WaveLAN Silver (802.11b, about 2000); the
machine a Dell Latitude D610, at its Open Firmware prompt over a serial
cable.  Everything here was typed at that prompt.  Numbers are hex unless
they say otherwise.

Where it stands: it works.  With the Dell's cable pulled out, gopher and
telnet have gone through this card and an old access point with no key.
A network with a WEP key has not been tried.  The card's lights do not
come on; why is not known.

The method
----

 1. Ask one small question at a time, and write down first what the
    answer should be.
 2. Look before you write; write before you give anything power.
 3. Find something you can recognise: a maker's name, an address that is
    printed on the label.  It proves everything underneath it.
 4. When a line works, give it a name.  The names become the driver.
 5. Ask of every test: what would I see if it had failed?  If it is the
    same thing, it was not a test.

What to read: PCMCIA is a standard, and the bridges follow another
("Yenta").  Without the papers, Linux's source does: in drivers/pcmcia,
yenta_socket.h and i82365.h are the lists of registers, and
yenta_socket.c what to do with them; in the orinoco directory hermes.c
is the card's whole language, and main.c how frames look.  Read the .h
files with the prompt beside you, and the .c files to settle an order.

1. Is there a slot?
----

Linux had said there was a CardBus bridge at bus 3, device 1.  A
configuration address is bus, device and function, then the register:

    30800 config-l@ u.      8036104c    Texas Instruments, 8036
    30808 config-l@ u.      6070000     class 0607: a CardBus bridge
    30810 config-l@ u.      0           its registers have no address

The BIOS has not set it up, so we must choose an address.  The bridge
above it says what it passes on (f020 config-l@ : dfb0dfb0, that is
dfb00000 to dfbfffff), and Linux's list shows that range free up to
dfbfd000.  So:

    dfb00000 30810 config-l!
    30804 config-w@ 6 or 30804 config-w!
    " /pci" open-dev value bus
    dfb00000 0 82030810 1000  " map-in" bus $call-method value regs

A mistake: I first went through /pci/pci@1e, which cannot be opened.  The
registers then all read as 0, which looks like an empty slot.  Check
that a thing opened before believing what it says.

2. Is there a card, and what does it run on?
----

    regs 8 + rl@ u.         30000511

From yenta_socket.h: bits 2 and 4 low, a card is all the way in; 10, it
is a 16-bit one; 400, it wants 5 volts; and the 3 at the top, the slot
can give 5 or 3.3.  This is the one place where a wrong guess could do
harm, so the voltage is never assumed: pk-volts takes it from here, and
pk-on does nothing without it.

3. Power, and out of reset
----

The card is held in reset, given 5 volts, left 300 ms, then joined to
the slot and let go:

    20 regs 10 + rl!        regs 8 + rl@ u.   30000519   8: power is good
    90 regs 802 + rb!       its lines connected
    40 regs 803 + rb!       regs 801 + rb@ .  6f         20: it is ready

4. Who are you?
----

Every PC Card carries a description of itself, in a memory of its own, a
byte in every two.  The bridge opens a window onto it: five registers
with the first and last page of ours, and what to add to reach the
card's (44f0 here, 4000 of it meaning "that memory").  I left the top of
the address out of that sum the first time, and the window looked at the
wrong part of the card; do it on paper.

    1 3 0 0 ff 17 4 67 5a 8 ff 1d 5 1 67 5a 8 ff
    15 50 5 0 4c 75 63 65 6e 74 ...

    Lucent Technologies   WaveLAN/IEEE   Version 01.01

It is a chain: a kind, a length, that many bytes.  15 is the names.  22
has the network address (compare it with the label).  1a says where
the card's switch is (3e0), 1b what it needs: 40 ports, 16 bits wide.

5. Switch it on
----

    41 attr 3e0 + rb!       option 1; 40, interrupts by level
    3000 ... 303f           the second window, for its ports

Before any command, a test of the ports themselves.  The chip has
registers that do nothing but remember:

    7d1f 3028 pw!  a55a 302a pw!     3028 pw@ u.  302a pw@ u.
    7d1f a55a

Two values, so that a bus which repeats the last one is caught.

6. Say hello
----

A command is a number in port 0 with its argument in port 2; bit 10 of
port 30 says it is done; port 8 says how it went.  Command 0 starts the
chip afresh: 40 ms, status 0, and the 7d1f left above was gone, which is
the proof that it did.  Then its records (wl-rec@):

    fd20 wl-rec@            1f 1 7 1c      station firmware 7.28
    fc01 wl-rec@            the address again, from the chip this time
    fc02 wl-rec@            First WaveLAN II SSID

7. Listen
----

With no name set the card joins the first open network it hears.  That
is somebody's, so give it a name nobody has before enabling it, or use
the monitor (0 b38 wl-do), which only listens.

 - Asking for a scan gave an empty list, which proved nothing.
 - The monitor heard nothing: it must be enabled after it is chosen.
 - Then it heard networks, but only on the low channels.  Counting frames
   for each channel showed it going deaf after two or three changes, and
   another order of commands stopped the card altogether.
 - A beacon says which channel it was sent on.  Resetting the chip for
   every channel, and counting beacons by what they say of themselves,
   gave the right one each time, twice over.  wifis does that.

The lesson is in the third.  A list of networks looked like success.

8. Join, send, receive
----

Written from hermes.c and main.c: wl-join, wl-send, wl-recv.  They worked
the first time they met a real network, which is what the steps before
were for.  Two things to know.  On a wire a frame is
to, from, kind, data; on the air the kind has aa aa 03 0 0 0 before it,
so those go in and come out.  And a frame to send is written into the
card's own memory, which it then keeps, giving another piece back.

What to try, in order: does wl-link become 1; does a broadcast from
another machine arrive; is an ARP request answered; then DHCP, ping, and
a gopher page.  Watch from a second machine throughout: there, the
card's own address (00:02:2d is Lucent's) on the frames told it from the
Dell's other card, which was still plugged in.  Pulling that cable out is
the better proof.

At that stage do not test it by a ping from elsewhere.  The card had
power only while something here was using the network, and answered
nobody in between.  (Now it stays on, and pings are answered whenever
the editor is waiting for a key: the end of src/net-pc.fth.)

9. Make it a device
----

src/pc-wavelan-node.fth gives the firmware open, close, read and write.
Its network code needs nothing else.

A mistake: I put the node in the tree, then used  forget  to load a newer
version.  The tree still pointed at what had been forgotten, and the
machine hung at the next search (this is what I believe; it was not
proved).  Once there is a node, or anything else the firmware has been
told of, restart instead.

Using it
----

    wifis                   what is in earshot, as a menu: LEAP to a
                            number and press ANSWER to join that one
    wifi NAME               join it, stay joined, and use the network
                            through the air; the ruler shows the speed
    wifi-key KEY            before that, if it has a WEP key
    wired                   leave it, and back to the cable

The card knows WEP and nothing newer, so it can join only a network that
is open or uses WEP, and that still speaks 802.11b.
