\ Swyft for Open Firmware
\ Apple firmware: what a machine asks the first time it starts, asked in
\ the editor.  Which keys are LEAP, USE FRONT and PAGE ( keys ,
\ apple-keys.fth) cannot be asked at the firmware's console: a Mac that
\ starts straight into the editor shows nothing the firmware prints, and
\ the screen stayed black while it waited for keys to be held.  So the
\ editor comes up first, with an empty text, and  keys  runs in it as a
\ program does (query.fth): its questions go into the text, and the one
\ that wants a typed answer is asked with  query .  When it is done the
\ text is emptied and the disk is read, as at any other start.
\ Needs query.fth; without it the keys are asked for at the prompt.
hex
: text? ( -- f ) q-run? @ 0<> ;
: text-told ( -- ) text? if say then ;
\ By now the keys are known, so ANSWER can be pressed.
: text-gauge ( -- battery? )
  begin
    cr ." Type b for the battery or d for the disk's room, on the line"
    cr ." under this one; then hold USE FRONT and press delete (ANSWER)."
    query  dup if drop c@ else nip then  b-or-d
  until ;
: gauge-how ( -- battery? ) text? if text-gauge else con-gauge then ;
' text-told to told   ' text? to in-text?   ' gauge-how to gauge-choice

\ Run a word as ANSWER would, but before the editor's loop has started.
: as-program ( xt -- )
  rp-reset  cat initcalc
  ['] editor-undefined to undefined  key-seen
  0 olen !  -1 q-run? !  cap-on
  catch drop
  cap-off  0 q-run? !  0 q-wait? ! ;
: gauge-only ( -- ) ask-gauge save-keys told ;
\ Keys saved before the gauge was asked about: that one question is asked.
\ If nothing could be saved, the text says so; leave it up a moment.
: (text-keys) ( -- )
  keys-set? @ if exit then
  kbd-open
  saved? on
  saved-keys? if
    ktmp kdef 8 cells move  cmd-leap  keys-set? on
    ktmp 9 cells + @ kx !
    ktmp 8 cells + @ dup 0< if drop ['] gauge-only as-program
    else 0<> fuel? ! then
  else ['] keys as-program then
  saved? @ 0= if d# 4000 wait-ms then ;
\ With no keyboard driver to ask, LEAP stays on ctrl-F / ctrl-B.
: text-keys ( -- ) ['] (text-keys) catch drop ;
' text-keys to first-run
