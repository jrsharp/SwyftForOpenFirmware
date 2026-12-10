\ Swyft for Open Firmware
\ query ( -- addr len ) : how a program asks for something, as it was on
\ the Cat.  A program is a word, started by giving its name to the
\ firmware with ANSWER.  It prints a question and calls  query , and
\ what it has printed goes into the text.  Then the whole editor is
\ there, to do anything in, until ANSWER is pressed again: that text is
\ the reply, and  query  returns with it.  (The Cat's  query  put its
\ stacks aside and ran the editor's main loop again; so does this.)
\
\     : greet  ." What is your name?"  query  ." Hello, " type ;
\
\ The reply is the highlighted text, just as it is; or, if none is, the
\ line the cursor is on, without blanks at its ends.  It is good until
\ the next  query .  Returns are in it as 0D.  ctrl-C stops a program
\ that is waiting; a second one leaves the editor.
\
\ say ( -- ) puts what the program has printed so far into the text at
\ once, on a line of its own, and does not wait: for a program that goes
\ on to do something slow, or to watch something other than the text.
hex
4000 constant /q-buf
/q-buf bigalloc constant q-buf
variable q-a   variable q#             \ the reply
variable q-run?                        \ ANSWER is running something
variable q-wait?                       \ a program is waiting for ANSWER
/xbuf bigalloc constant q-xbuf         \ what is left of the line it is on
variable q-xlen   variable q-lp   variable q-dp   variable q-base

: q+ ( c -- ) q# @ /q-buf < if q-buf q# @ + c!  1 q# +! else drop then ;
: q-range ( addr end -- )              \ the text, without the Cat's codes
  swap ?do
    i c@ dup 20 0c0 within over 0d = or over 9 = or if q+ else drop then
  loop ;
: q-trim ( -- )
  begin q# @ if q-a @ q# @ + 1- c@ 21 < else false then while -1 q# +! repeat
  begin q# @ if q-a @ c@ 21 < else false then while 1 q-a +!  -1 q# +! repeat ;
: q-take ( -- )
  0 q# !  q-buf q-a !
  cat ?extended if cat bos cat gap q-range exit then
  line-start cat gap q-range  cat beot line-end q-range  q-trim ;

\ The question goes in as a line of its own, with an empty line after it
\ for the reply, and the cursor there.
: q-show ( -- )
  tidy-out  dup if 2dup + 0d swap c!  1+ then
  swap 1- 0d over c!  swap 1+
  cat ?extended 0= if line-end cat nextchar cat tapmove then
  cat insertblock  cat gap cat prevchar cat& bos !
  cat redisplay cat widecursor ;

: q-locals ( -- ) q-lp @ lp !  q-dp @ dp ! ;
: q-save ( -- )
  lp @ q-lp !  dp @ q-dp !  base @ q-base !
  xbuf q-xbuf /xbuf move  xlen @ q-xlen ! ;
: q-restore ( -- )
  q-locals  q-base @ base !
  q-xbuf xbuf /xbuf move  q-xlen @ xlen ! ;
\ The editor's loop only ends by a throw: -98 when ANSWER is pressed,
\ -99 for ctrl-C.  Anything else is a command that failed, and the loop
\ is started again, as  swyft  does.
: q-loop ( -- n )
  begin
    [ c' re ] literal catch
    dup d# -98 =  over d# -99 =  or 0=
  while drop q-locals repeat ;
: query ( -- addr len )
  q-run? @ 0= abort" query is for a program started with ANSWER"
  cap-off  q-save  hex
  shadow @ /row #rows * 55 fill        \ the console may have drawn on us
  q-show
  -1 q-wait? !  q-loop  0 q-wait? !
  q-restore
  0 olen !
  d# -99 = if d# -99 throw then
  cap-on  q-a @ q# @ ;

: say ( -- )
  q-run? @ 0= if exit then
  cap-off
  shadow @ /row #rows * 55 fill        \ the console may have drawn on us
  insert-out  cat rule  vflush
  0 olen !  cap-on ;

: q-ans ( -- )
  q-wait? @ if q-take d# -98 throw then
  -1 q-run? !  t-exec  0 q-run? ! ;
' q-ans cprim Ans   ' q-ans cprim Forth
