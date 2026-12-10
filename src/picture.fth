\ Swyft for Open Firmware
\ Pictures in the text: one bit to a pixel, in any document.
\
\ The Cat hides things in its text by a rule of its own: after a character
\ may come a byte E0-EF, saying what is hidden, and then any number of
\ bytes F0-FF, four bits in each.  (A paragraph's format is E2; a calc
\ formula E4.)  Nothing that shows, searches or steps through the text
\ sees them, and they go where the character goes: copied, moved, erased,
\ saved on a disk.  The Cat left E6 and E7 unused.  E6 is a piece of a
\ picture here, and E7 what gopher.fth has to remember.
\
\ A picture is a run of lines, each of them the character BF (which the
\ Cat shows as a blank, and no key types), E6, and its piece of the
\ picture.  In the piece, a nibble a byte:
\     0    1 if it is the picture's first piece, else 0
\     1    how many lines of pixels are in it, 1 to 14 (a text line's worth)
\     2 3  how far across the screen it begins, in bytes of 8 pixels
\     4 5  how wide it is, in bytes
\     6 7  scale and yscale of the screen it was made for: the shape of
\          its pixels, for programs that show it elsewhere (swyftdisk)
\     8..  the pixels, 1 for ink
\ The text's own screen shows a blank line; when that is copied to the
\ panel ( vflush ), the picture is laid over it.
\
\ Every name here begins p- , as gopher.fth's begin g- .
hex
0bf constant p-blank   0e6 constant p-mark
d# 14 constant p-rows
: p-nib ( a -- n ) c@ 0f and ;
: p-byte ( a -- b ) dup p-nib 4 lshift  swap 1+ p-nib or ;
\ the text is in two parts with a gap between: ..gap and beot..eot
: p-hop ( a -- a' ) dup cat gap = if drop cat beot then ;
: p-lim ( a -- end ) cat gap over u> if drop cat gap else drop cat eot then ;
: p-size ( a -- n ) dup 1+ p-nib  swap 4 + p-byte * 2* 8 + ;   \ in the text
variable p-a
: p-piece ( a -- piece true | false )  \ is this line of the text a picture's?
  p-hop  dup cat bot u<  over cat eot u< 0= or if drop false exit then
  dup c@ p-blank <> if drop false exit then
  1+ p-hop  dup cat eot u< 0= if drop false exit then
  dup c@ p-mark <> if drop false exit then
  1+ p-a !
  p-a @ 8 +  p-a @ p-lim u> if false exit then
  p-a @ 1+ p-nib  1 0f within 0= if false exit then
  p-a @ 2 + p-byte  p-a @ 4 + p-byte  dup 0= if 2drop false exit then
  + /row > if false exit then
  p-a @ dup p-size +  p-a @ p-lim u> if false exit then
  p-a @ true ;

\ The pieces in view, as pixels, kept until something else needs the room:
\ one is known again by its bytes, so it does not matter how it got there.
20 constant #p-slots
940 constant /p-raw                    \ room for the longest piece
p-rows /row * constant /p-bits
#p-slots /p-raw * bigalloc constant p-raws
#p-slots /p-bits * bigalloc constant p-bitss
#p-slots cells bigalloc constant p-lens
#p-slots cells bigalloc constant p-used   \ the pass each was last wanted in
variable p-pass   variable p-next
: p-raw ( slot -- addr ) /p-raw * p-raws + ;
: p-bits ( slot -- addr ) /p-bits * p-bitss + ;
variable p-src   variable p-dst
: p-unpack ( piece bits -- )
  dup /p-bits erase  over 2 + p-byte + p-dst !
  dup 8 + p-src !
  dup 1+ p-nib  swap 4 + p-byte        ( rows w )
  swap 0 ?do
    dup 0 ?do
      p-src @ p-byte  p-dst @ i + c!  2 p-src +!
    loop
    /row p-dst +!
  loop drop ;
: p-known ( piece len -- slot true | false )
  #p-slots 0 do
    dup i cells p-lens + @ = if
      over i p-raw 2 pick comp 0= if 2drop i true unloop exit then
    then
  loop 2drop false ;
: p-room ( -- slot )                   \ one that is not on the screen
  #p-slots 0 do
    p-next @ 1+ #p-slots mod p-next !
    p-next @ cells p-used + @ p-pass @ <> if leave then
  loop p-next @ ;
: p-get ( piece -- bits )
  dup p-size  2dup p-known if
    nip nip
  else
    p-room >r
    dup r@ cells p-lens + !
    over r@ p-raw rot move             ( piece )
    r@ p-bits p-unpack r>
  then
  p-pass @ over cells p-used + !  p-bits ;

\ ------------------------------------------------- over the screen
#rows cells bigalloc constant p-map     \ for each screen line: 0 or pixels
variable p-seen   variable p-any
: p-lay ( rows bits y -- )              \ from screen line y down
  rot 0 ?do
    dup i + p-seen @ < if
      over i /row * +  over i + cells p-map + !
    then
  loop 2drop  p-any on ;
\ ( the window table has an entry for each half line on the screen;
\ those with 0 in %spr are where a line of text begins )
: p-vmap ( -- )
  p-any @ if p-map #rows cells erase  p-any off then
  notice? @ if exit then               \ the text is not on the screen
  1 p-pass +!
  cat lastseen 1+ cat firstseen - 7 * #rows min p-seen !
  cat lastseen 1+ cat firstseen do
    i hc esize * hc #wtable + hc %spr + c@ 0= if
      i wline p-piece if
        dup 1+ p-nib  swap p-get  i cat firstseen - 7 * p-lay
      then
    then
  loop ;
create p-row /row allot
: p-row-src ( y -- addr )
  dup /row * bitmap +  swap cells p-map + @  ?dup 0= if exit then
  15 0 do over i cells + @  over i cells + @  xor  p-row i cells + ! loop
  2drop p-row ;
' p-vmap to vmap   ' p-row-src to row-src
\ EXPLAIN has the screen for as long as its key is held
c' Expl constant p-expl
: p-Expl ( -- ) notice? on  p-expl catch  notice? off  throw ;
' p-Expl cprim Expl

\ ------------------------------------------- making one, from a PBM file
\ It is made as it will be shown: centred, thinned if it is wider than the
\ screen, and with lines left out to undo the stretch the Cat's tall
\ pixels would give it.
variable p-p    variable p-pe
variable p-pw   variable p-ph   variable p-pk   variable p-bpr   variable p-dat
variable p-w    variable p-x    variable p-h
: p-pc ( -- c ) p-p @ p-pe @ u< if p-p @ c@ else -1 then ;
: p-ws ( -- )                          \ over blanks and # comments
  begin
    p-pc ascii # = if
      begin p-pc dup 0a <> swap 0< 0= and while 1 p-p +! repeat then
    p-pc dup 0< 0= swap 21 < and
  while 1 p-p +! repeat ;
: p-num ( -- n )
  p-ws 0 begin p-pc ascii 0 - dup 0a u< while swap d# 10 * + 1 p-p +! repeat drop ;
: p-pbm ( addr len -- ok? )            \ a raw PBM (P4): take its size
  over + p-pe !  dup 2 + p-p !
  p-pe @ over - 8 <  over c@ ascii P <> or  swap 1+ c@ ascii 4 <> or
  if false exit then
  p-num p-pw !  p-num p-ph !  1 p-p +!  p-p @ p-dat !
  p-pw @ 1 2001 within 0= if false exit then
  p-pw @ 7 + 3 rshift p-bpr !
  p-pe @ p-dat @ - p-bpr @ /  p-ph @ min  dup p-ph !  0> 0= if false exit then
  p-pw @ d# 671 + d# 672 / p-pk !
  p-pw @ p-pk @ /  7 + 3 rshift  p-w !
  /row p-w @ - 2/ p-x !
  p-ph @ scale @ *  p-pk @ yscale @ 2* * /  p-h !  p-h @ 0> ;
: p-srow ( y -- addr )                 \ where line y of it comes from
  p-pk @ * yscale @ 2* * scale @ /  p-ph @ 1- min  p-bpr @ * p-dat @ + ;
: p-px ( srow x -- 0 | 1 )             \ past its right edge: paper
  dup p-pw @ < 0= if 2drop 0 exit then
  tuck 3 rshift + c@  7 rot 7 and - rshift 1 and ;
: p-b@ ( srow i -- byte )              \ the ith byte to show of a line
  p-pk @ 1 = if
    tuck + c@
    swap 1+ 8 * p-pw @ - dup 0> if 0ff swap lshift and else drop then exit then
  8 *  0 8 0 do                        ( srow x byte )
    2*  2 pick 2 pick i + p-pk @ * p-px  or
  loop nip nip ;
\ putting it where it is wanted: p-c+ ( c -- ) is given each byte
defer p-c+   ' drop to p-c+
: p-n+ ( n -- ) 0f and 0f0 or p-c+ ;
: p-b+ ( b -- ) dup 4 rshift p-n+ p-n+ ;
: p-line# ( -- n ) p-h @ p-rows 1- + p-rows / ;       \ text lines it takes
: /p-line ( -- n ) p-rows p-w @ * 2* 0b + ;           \ bytes in each
: p-line ( n -- )                      \ line n of the text
  p-blank p-c+  p-mark p-c+
  dup 0= if 1 else 0 then p-n+
  p-rows *  p-h @ over - p-rows min    ( y rows )
  dup p-n+  p-x @ p-b+  p-w @ p-b+  scale @ p-n+  yscale @ p-n+
  bounds ?do
    i p-srow  p-w @ 0 ?do dup i p-b@ p-b+ loop drop
  loop
  0d p-c+ ;
