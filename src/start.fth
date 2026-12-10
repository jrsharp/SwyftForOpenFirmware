\ Swyft for Open Firmware
\ Set up what the Cat's cold start would have, and run the editor.
hex
\ cursor up and down, on command slots no key of the Cat reached
tok' lineup 12 cmd!   tok' linedown 18 cmd!
\ UNDO was a key of its own.  It is ctrl-Z here, but Apple's firmware
\ takes ctrl-Z for itself (it stops whatever is running), so UNDO is
\ also USE FRONT-Z, which the Cat left unused.
tok' Undo 2f cmd!
: swyft-init ( -- )
  hc text cat& top !                   \ the text starts where it always did
  hc ramend dup cat& ramend !  cat& trkbuf !
  cat& targeting on                    \ no learn strings or calc yet
  cat <kcodes> cat& kcodes !
  1e cat& time0 !  3 cat& time1 !
  10 cat& base !
  cat <#defaults> cat #defaults hc esize move
  cat #defaults hc #ctrl hc esize move
  hc idocpkt cat makedpkt
  ['] editor-abort" to cat-abort"
  0 klog# !  0 polls !  0 where !
  0 ev-in !  0 ev-out !  0 leaping !  0 both !  0 uf-next !  0 esc-state !
  0 uf-held !  0 uf-down !
  get-msecs last-ms !
  2 stage!  vinit ;
\ ctrl-C: does it leave the editor?  (pc-ok.fth has a prompt of its own)
defer leaving ( -- f )   ' true to leaving
\ Start with what is on the disk: a floppy if there is one, else the
\ start-up disk floppy.bin.  That one cannot be written to, so it opens at
\ its beginning, where the boot menu is, and not where it was left.
\ (With a blank floppy in the drive it is the start-up disk too, and DISK
\ then saves what is made of it on the floppy.)  If there was a disk and
\ it could not be used, the ruler blinks and EXPLAIN says why: the text
\ that has been opened is then not the one that was asked for.
variable late-a   variable late-n
: late ( addr len -- ) late-n ! late-a ! ;
: say-late ( -- )                      \ ( error prints, unless edde is on)
  late-n @ 0= if exit then
  cat edde  cat& edde on  late-a @ late-n @ cat error  cat& edde ! ;
: load-disk ( -- )
  0 late-n !  no-id
  disk-insert  blk-dev? @ blk-in? @ 0= and why-n @ 0<> and if
    why-a @ why-n @ late then
  t-idblock ?dup if
    blk-in? @ 0= if drop else
      -2 = if " The disk in the drive could not be read" or-why late else
        foreign? @ if foreign-msg /foreign-msg late then then then
    blk-out image-in  t-idblock if say-late exit then then
  cat getforward  id-now disk-id !  say-late
  disk-rw? @ 0= if cursor-home then
  cat& dirtytext? off ;
\ a command or word that is not in this port: the Cat's own way of
\ saying no (a beep, and EXPLAIN tells why), not a firmware message
: editor-undefined ( tok -- ) drop " That command is not here yet" cat error ;
\ What a machine must ask its owner before anything else (which keys are
\ which) is asked by  first-run : the editor is on the screen and nothing
\ has been read from the disk yet, so it can ask in the text, as a
\ program does.  Whatever it leaves there is gone before the disk is read.
defer first-run   ' noop to first-run
: swyft ( -- )                         \ run the editor; ctrl-C leaves it
  1 stage!  swyft-init  3 stage!  lreset  cat initedde
  ['] first-run catch drop  lreset
  empty? 0= if cat initedde then
  4 stage!  ['] load-disk catch drop
  5 stage!  rp-reset  cat initcalc  6 stage!
  ['] editor-undefined to undefined  key-seen
  begin lreset [ c' re ] literal catch d# -99 = if
    may? dup if drop leaving then else false then until
  undim
  ['] say-undefined to undefined ;
\ debugging: show the text on the console (both sides of the gap)
: .chars ( addr end -- ) swap ?do i c@ dup 20 7f within if emit else ." <" . ." >" then loop ;
: .text ( -- ) cr cat bot cat gap .chars ."  [gap] " cat beot cat eot .chars cr ;
