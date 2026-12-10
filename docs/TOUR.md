A tour of the Forth
====

For someone who has begun *Starting Forth* and wants to read this
project's code.  It walks through one short file a line at a time,
follows it into the next, and then says what is in the rest and in what
order to read it.

Have the machine beside you.  Open Firmware is a Forth, and everything
below can be typed at its `ok` prompt (hold command-option-O-F at
start-up), or typed into the editor and sent with ANSWER, which puts the
reply into your text.

Four things to know first
----

**The stack comment.**  Every word here is written with one:

    : batt% ( n -- percent ) ... ;

Left of the `--` is what the word takes from the stack, right of it
what it leaves.  `|` separates alternatives: `( -- charge full true |
false )` leaves either three things or one.  Read these before the
code; often they are all you need.

**Numbers are in hex.**  Each file begins with `hex`, so `10` is
sixteen and `0cc` is 204.  `d# 100` is one decimal number, a hundred.

**Strings.**  `" via-pmu"` leaves two numbers, the address of the text
and its length.  Most words that take a name take that pair.

**Three words to explore with.**

    words               every word there is
    see battery-power%  the definition of a word, decompiled
    .s                  what is on the stack, without disturbing it

`see` works on the firmware's own words.  That is how the words this
project uses, which Apple did not document, were found.

One file, line by line: src/apple-batt.fth
----

Its whole job is to tell the gauge on the ruler how full the battery is.
Without its comments, the part that most PowerBooks use is seven lines.
(The rest looks for a word that the 17" has instead.)

    0 value pmu-ih

A `value` is a named number, here beginning at 0.  Saying `pmu-ih`
leaves the number; `to pmu-ih` changes it.  (A `variable`, which
*Starting Forth* teaches first, leaves an address that you then `@` and
`!`.  Both are used in this code.)  The name is short for "power
manager unit, instance handle": more below.

    : batt% ( n -- percent ) " battery-power%" pmu-ih $call-method ;

Open Firmware describes the machine as a tree of devices, each with
words of its own.  Type `dev /` and then `ls` to see the tree.  A
device's words cannot simply be called from outside; you open the
device, which gives a number (an *instance handle*, the "ih"), and then

    arguments  " name-of-word"  handle  $call-method

runs that word of that device.  So `batt%` takes a battery number that
is already on the stack, and asks the power manager's word
`battery-power%` about it.  That word leaves a percentage, and so,
therefore, does `batt%`.

    : apple-battery? ( -- charge full true | false )
      pmu-ih 0= if " via-pmu" open-dev to pmu-ih then

If `pmu-ih` is still 0, open the power manager (the device named
`via-pmu`) and keep the handle.  `open-dev` leaves 0 if there is no
such device, so on a Mac without one `pmu-ih` stays 0.  Note the order
Forth puts things in: the test comes first, then `if`.

      pmu-ih 0= if false exit then

Still 0?  Then there is no power manager: leave `false` and stop.
`exit` leaves the word at once.

      1 batt%  2 batt%  max  d# 100 true ;

Ask about battery 1, then battery 2.  Two percentages are now on the
stack; `max` replaces them with the larger.  Then put 100 on top of
that, and `true` on top of that.  The stack now holds, from the bottom,
*charge*, *full*, *true*, which is what the stack comment promised.

    ' apple-battery? to battery?

The last line connects this file to the rest.  `'` (tick) does not run
the word that follows; it leaves the word's *execution token*, a number
that stands for it.  `battery?` was made elsewhere with `defer`: a word
whose action can be set later.  This line sets it.  *Starting Forth*
calls this vectored execution.

Try it at the prompt, a line at a time:

    " via-pmu" open-dev value pm
    1 " battery-power%" pm $call-method .
    dev via-pmu  words
    see battery-power%
    device-end

The other end: the gauge, in src/port.fth
----

Search `src/port.fth` for `defer battery?`.

    defer battery? ( -- charge full true | false )
    : no-battery ( -- false ) false ;   ' no-battery to battery?

Here is the `defer`, with an action for machines that have nothing
better: say false.  This file is loaded on every machine; the Apple
file above is loaded later, and only on a Mac, and replaces the action.
Nearly every join between the editor and a particular machine is made
this way.  When you meet a word and cannot find where it does anything,
look for a `defer` and for a `to`.

    variable batt-asked?   variable batt-ms   variable batt-n
    : ask-battery ( -- )
      get-msecs batt-ms !  batt-asked? on

Note the time (`get-msecs` leaves the milliseconds since start-up) and
that the battery has been asked.

      ['] battery? catch if no-batt? on exit then

`catch` runs a word and, if it fails, comes back here with a true flag
in place of stopping everything.  (`[']` is tick, for use inside a
definition.)  The firmware of some other Mac may lack the battery word;
then this notes that there is no battery, and goes on.

      0= if no-batt? on exit then

`battery?` left either *charge full true* or *false*.  This takes the
flag off the top; if it was false, the same.

      dup 0> 0= if 2drop 0 batt-n ! exit then
      swap 0 max over min  cat gaugesize *  swap /  batt-n ! ;

Now *charge* and *full* are on the stack.  The first line guards against
dividing by nothing.  The second is the sum, charge × width ÷ full,
with the charge first kept between 0 and full.  Work it through on
paper with `.s` in mind:

    charge full          swap
    full charge          0 max
    full charge          over min
    full charge          cat gaugesize *
    full charge*width    swap /
    charge*width/full    batt-n !

`cat gaugesize` is new.  `gaugesize` is not a word of ours or of the
firmware; it is a number in the Canon Cat's own program, and `cat`
fetches it.  More on that below.

The word `gauge` after it decides when to ask again (every ten
seconds, `d# 10000`), and `newgauge?` tells the Cat's code whether the
gauge needs drawing again.

Reading order
----

Shortest first.  Each of these is one idea.

    src/apple-batt.fth    the file above
    src/apple-power.fth   resting the processor; the backlight.  The same
                          pattern, and  have  shows how to ask whether
                          a word exists before using it
    src/apple-line.fth    opening a device by name and reading from it
    src/apple-out.fth     making a device of our own, to catch what the
                          firmware prints
    src/apple-ufi.fth     a whole device driver, for a USB floppy drive
    src/apple-keys.fth    tables ( create ... c, ), reading which keys
                          are down, and keeping settings in NVRAM
    src/apple.fth         where a Mac starts: finding the screen and
                          memory, then loading everything else

Then `src/port.fth`, which is long but is a string of separate parts,
each standing in for one piece of the Cat's hardware.  The headings in
it are: time, display, keyboard, odds and ends, disk, execute (ANSWER),
the phone, line up and down.  Read one part at a time; "time" and
"odds and ends" are the gentlest.

What `cat` means
----

The editor itself is not in this repository.  It is the Canon Cat's
source, 33,000 lines written by Information Appliance in their own
Forth, tForth, which `tools/fetch-ref.sh` puts in `ref/cat240/`.  At
start-up that text is compiled, and its words are kept in a dictionary
of their own, apart from the firmware's.

So from our Forth, a Cat word has to be asked for:

    cat gaugesize        the value of the Cat's number  gaugesize
    cat redisplay        run the Cat's word  redisplay
    cat& oldgauge        the address of a Cat number, to store into
    csifting gauge       every Cat name with "gauge" in it ( cwords : all )

and going the other way, a word of ours is given to the Cat under a
Cat name:

    ' newgauge? cprim newgauge?

After that line, wherever the Cat's source says `newgauge?`, ours runs.
That is how the Cat's hardware was replaced without changing its text.

`src/boot.fth` is the list of which lines of which Cat file are
compiled, and in what order.  It reads as a table of contents of the
Cat.

The hard part, for later
----

    src/kernel.fth   the compiler: reads the Cat's text and builds
                     firmware definitions from it
    src/asm68.fth    the Cat's 68000 assembly language, made to compile
                     Forth that acts on pretend registers
    src/prims.fth    the lowest words of tForth, in the firmware's terms
    src/thread.fth   an interpreter for code the Cat makes while running
    src/dict.fth     the dictionary the Cat's calculator needs

These are Forth that writes Forth, the subject of the last chapters of
*Starting Forth* and much of *Thinking Forth*.  Leave them until the
rest reads easily.  `src/selftest.fth`, twenty lines, is the place to
start when you come to them: it uses the compiler's building blocks one
at a time.

The Cat's own code
----

`ref/cat240/` is worth reading for itself: a commercial product in
Forth, with its authors' comments.  It differs from what the books
teach in a few ways that will otherwise puzzle:

  - `0 integer name` makes a number that is used like a `value`, and is
    changed with the name first:  `5 name to` , not  `5 to name` .
  - `local x` inside a definition makes a number that lasts only until
    the definition ends.
  - `code name ... ;c` is 68000 assembly language, with the operands
    before the instruction, as everything is in Forth.

`ref/doc/` has the tForth manual and the Cat's technical documentation.

Something to change
----

Reading goes faster with a reason.  Three changes of one number each,
in rising order of nerve:

  - `d# 120000 dim-after !` in `src/port.fth`: how long before the
    backlight dims, in milliseconds.
  - `11 *` in `brighter`, in `src/apple-power.fth`: the size of one step
    of F1 and F2.
  - `d# 10000` in `gauge`, in `src/port.fth`: how often the battery is
    asked.

Change it, run `tools/mkdist.sh`, copy `build/swyft/` to the Mac, and
see.  If a change stops the editor loading, the firmware says which
word it did not understand, and the old files put it right.
