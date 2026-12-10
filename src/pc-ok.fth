\ Swyft for Open Firmware
\ The firmware's prompt on a PC's own screen and keyboard.  The firmware
\ talks to the serial port, and GRUB's graphics screen is one it cannot
\ write on; a Mac's needs none of this.  Here ctrl-C on the keyboard has
\ the firmware run its  ok  prompt inside the editor ( interact ), on the
\ terminal of vt.fth.  bye , swyft or ctrl-C again goes back to the text,
\ which has stayed where it was.  What is printed goes to the serial port
\ as well, and what is typed there is taken too; but ctrl-C from there
\ leaves the editor altogether, as before.
hex
variable in-ok                         \ the prompt is up
create okq 100 allot   variable okq-in   variable okq-out
: okq+ ( c -- ) okq okq-in @ 0ff and + c!  1 okq-in +! ;
: ok-leave ( -- ) true to exit-interact? ;
: ok-typed ( c -- )                    \ the cursor keys as the firmware's own
  key-seen
  dup 3 = if drop ok-leave 15 okq+ 0d okq+ exit then   \ wipe the line, end it
  dup 1c 20 within if 1c - " "(02 06 10 0e)" drop + c@ then  okq+ ;
variable ok-at
: ok-show ( -- ) vnew @ if 0 vnew !  vt-show then  get-msecs ok-at ! ;
: ok-put ( c -- ) vt-byte  -1 vnew ! ;
: ok-late ( -- )                       \ long output is seen as it comes
  get-msecs ok-at @ - d# 100 u< 0= if ok-show then ;
' (emit behavior constant (emit-was
: ok-emit ( c -- ) dup (emit-was execute  ok-put ok-late ;
: ok-type ( addr len -- )
  2dup type-was execute  bounds ?do i c@ ok-put loop  ok-late ;
\ (a command that has used the keys itself, as  vt  does, puts them back
\ as the editor has them)
: ok-key? ( -- f )
  ['] ok-typed to typed
  okq-in @ okq-out @ <> if true exit then
  key-poll  begin ev? while do-event repeat  cat& kstat off
  okq-in @ okq-out @ <> dup if exit then
  vnew @ if ok-show else wire-idle idle-rest then ;
: ok-key ( -- c )
  begin ok-key? until  okq okq-out @ 0ff and + c@  1 okq-out +! ;
: ok-hooks ( -- )
  ['] ok-typed to typed  ['] ok-key? to key?  ['] ok-key to (key
  ['] ok-emit to (emit  ['] ok-type to (type ;
\ What collects printed text (out-pc.fth), as calling somebody does, gives
\ the output back to the serial port when it is done; here, to us.
: ok-cap-off ( -- ) pc-cap-off  in-ok @ if ok-hooks then ;
' ok-cap-off to cap-off
: ok-unhook ( -- )
  ['] console-char to typed  key?-was to key?  (key-was to (key
  (emit-was to (emit  type-was to (type ;
\ The prompt has a stack of its own: ours is under it, out of its reach.
\ ( rl@ , since sp0 is the firmware's, and it keeps its low byte first.)
: ok-run ( -- )
  sp0 rl@ >r  sp@ sp0 rl!  ['] interact catch drop  sp0 rl@ sp!  r> sp0 rl! ;
: ok-screen ( -- )
  line-up? @ if line-close  line-up? off  light-off then
  0 okq-in !  0 okq-out !  base @ >r
  vt-reset  cat shiftstate vmods !  own-keys  in-ok on  ok-hooks
  ." Open Firmware.  bye, or ctrl-C, goes back to the text." cr
  ok-run
  ok-unhook  in-ok off  lend-keys  vt-mods  r> base !
  false to exit-interact?
  shadow @ /row #rows * 55 fill ;      \ all of the screen is to be drawn
: pc-leaving ( -- f )                  \ was it this keyboard, just now?
  get-msecs c-at @ - d# 5000 u< if ok-screen false else true then ;
' pc-leaving to leaving
: bye ( -- ) in-ok @ if ok-leave else bye then ;
: swyft ( -- ) in-ok @ if ok-leave else swyft then ;
\ (it would forget all that is waiting under the prompt, the editor too)
: quit ( -- ) in-ok @ if -1 throw else quit then ;
