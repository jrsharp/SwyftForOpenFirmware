\ Swyft for Open Firmware
\ vt : a terminal.  The Cat had none: what came down its line went into
\ the text.  That is right for a far end that sends lines of text, and
\ no use with one that draws on a screen of its own, as a bulletin board
\ does.  So this is a way out of the one text, taken on purpose and for
\ as long as a call lasts: a screen of 24 lines of 80 characters in the
\ Cat's own font, which the far end writes on as it would on a VT100,
\ and a keyboard that goes to the far end and nowhere else.
\
\     vt bbs.example.org          typed on a line, and ANSWER
\     vt bbs.example.org!6800     ... with a port (23 if none is given)
\
\ A gopher menu's telnet lines (kind 8) come here too, with PHONE.
\
\ PHONE ( USE FRONT-' ) hangs up and brings the text back, as PHONE
\ ends any call; on a serial console that is ctrl-U and then ' , and
\ ctrl-U twice sends one ctrl-U.  When the far end hangs up, the screen
\ stays until a key is pressed.
\
\ What it understands: the VT100's cursor movement, erasing, scrolling
\ region, bold, underline and reverse, the VT102's inserting and deleting
\ of lines and characters, and the questions a host asks of a terminal.
\ Not colour, not double-size lines, not 132 columns.  Line-drawing
\ characters, and those above 7F as an IBM PC had them, are shown as the
\ nearest of  + - | #  so that boxes keep their shape.  Under it, telnet:
\ the terminal says it is a VT100 of 80 by 24 and lets the far end echo.
\ Needs port.fth (the line, the screen, the keys); the Cat's fonts.
hex
d# 80 constant #vcols   d# 24 constant #vlines
#vcols #vlines * constant /vscr
/vscr bigalloc constant vch            \ the characters
/vscr bigalloc constant vat            \ 1 bold  2 underlined  4 reversed
/row #rows * bigalloc constant vbits   \ drawn, as the Cat's screen is kept
create vdirt #vlines allot             \ lines to draw again
variable vnew                          \ something has changed
variable vx   variable vy   variable vattr
variable vwrap                         \ the next character starts a new line
variable vtop   variable vbot          \ the lines that scroll
variable sv-x   variable sv-y   variable sv-attr
variable vg0   variable vg1   variable vso   \ line drawing: in G0, in G1, G1 in use
variable app-keys                      \ cursor keys send ESC O, not ESC [
variable vhide                         \ the cursor is not shown
variable vstate                        \ 0 text  1 ESC  2 ESC [  3 one more
                                       \ 4 a string  5, 6 naming G0, G1
\ A font is 16 bytes a character: 14 rows, then the row that takes the
\ place of the thirteenth when it is underlined.  0 is ink, as on the
\ Cat's screen.  The table follows a two-byte instruction.
" romanfont" cfind e>aux @ 2+ constant vroman
" boldfont" cfind e>aux @ 2+ constant vbold

\ ------------------------------------------------------------ drawing
\ A character is 8 dots by 14: 640 by 336 of the Cat's 672 by 344.
: vdirty ( line -- ) vdirt + 1 swap c! ;
: vdirty-all ( -- ) vdirt #vlines 1 fill ;
: vcell ( col line -- i ) #vcols * + ;
: vcell-bits ( col line -- addr ) d# 14 * 4 + /row * + 2+ vbits + ;
variable vg   variable vga   variable vgp
: vdraw-cell ( col line -- )
  2dup vcell-bits vgp !
  vcell dup vat + c@ vga !  vch + c@ 4 lshift
  vga @ 1 and if vbold else vroman then + vg !
  0e 0 do
    vg @ i + c@
    i 0c = if vga @ 2 and if drop vg @ 0e + c@ then then
    vga @ 4 and if invert then
    vgp @ i /row * + c!
  loop ;
: vdraw-line ( line -- ) #vcols 0 do i over vdraw-cell loop drop ;
: vflip-cell ( col line -- )
  vcell-bits 0e 0 do dup i /row * + dup c@ invert swap c! loop drop ;
: vt-show ( -- )
  #vlines 0 do vdirt i + c@ if i vdraw-line  0 vdirt i + c! then loop
  vhide @ 0= if vx @ vy @ vflip-cell  vy @ vdirty then
  #rows 0 do
    vbits i /row * +  shadow @ i /row * +
    2dup /row comp if /row move i draw-row else 2drop then
  loop ;

\ --------------------------------------------------------- the screen
: vline ( line buf -- addr ) swap #vcols * + ;
: vwipe ( col1 col2 line -- )          \ from col1 up to col2
  >r over - swap r@ vcell
  2dup vch + swap bl fill  vat + swap erase  r> vdirty ;
: vwipe-line ( line -- ) 0 #vcols rot vwipe ;
: vclear ( -- ) #vlines 0 do i vwipe-line loop ;
: vline-move ( from to -- )
  over vch vline over vch vline #vcols move
  swap vat vline swap vat vline #vcols move ;
: vscroll-up ( -- )
  vbot @ vtop @ ?do i 1+ i vline-move  i vdirty loop  vbot @ vwipe-line ;
: vscroll-down ( -- )
  vbot @ vtop @ > if
    vtop @ 1+ vbot @ do i 1- i vline-move  i vdirty -1 +loop then
  vtop @ vwipe-line ;
: vlf ( -- )
  vy @ vbot @ = if vscroll-up exit then
  vy @ #vlines 1- < if 1 vy +! then ;
: vri ( -- )
  vy @ vtop @ = if vscroll-down exit then
  vy @ if -1 vy +! then ;
: vclamp ( n lo hi -- n' ) rot min max ;
: vgo ( col line -- )
  0 #vlines 1- vclamp vy !  0 #vcols 1- vclamp vx !  0 vwrap ! ;
: vsave ( -- ) vx @ sv-x !  vy @ sv-y !  vattr @ sv-attr ! ;
: vrestore ( -- ) sv-x @ sv-y @ vgo  sv-attr @ vattr ! ;
: vt-reset ( -- )
  vclear  vbits /row #rows * 0ff fill  vdirty-all
  0 vx !  0 vy !  0 vattr !  0 vwrap !  0 vtop !  #vlines 1- vbot !
  vsave  0 vg0 !  0 vg1 !  0 vso !  0 app-keys !  0 vhide !  0 vstate !
  -1 vnew ! ;
\ line drawing (60 to 7E), and an IBM PC's characters above 7F
: vgfx-map ( -- addr ) " *#    o+  +++++----_++++|<>*#L." drop ;
: vhigh ( c -- c' )
  dup 0b3 = over 0ba = or if drop ascii | exit then
  dup 0c4 = over 0cd = or if drop ascii - exit then
  dup 0b0 0b3 within over 0db 0e0 within or if drop ascii # exit then
  0b4 0db within if ascii + else ascii ? then ;
: vglyph ( c -- c' )
  dup 7e > if dup 7f = if drop bl else vhigh then exit then
  vso @ if vg1 @ else vg0 @ then
  if dup 60 7f within if 60 - vgfx-map + c@ then then ;
: vput ( c -- )
  vglyph
  vwrap @ if 0 vwrap !  0 vx !  vlf then
  vx @ vy @ vcell  tuck vch + c!  vattr @ swap vat + c!  vy @ vdirty
  vx @ #vcols 1- < if 1 vx +! else -1 vwrap ! then ;
: vsay ( addr len -- ) bounds ?do i c@ vput loop ;

\ ------------------------------------------- what follows ESC [
create vparm 8 cells allot   variable vcur   variable vpriv
: vparm@ ( i default -- n )            \ a number left out, or 0, is the default
  over vcur @ > if nip exit then
  swap cells vparm + @ ?dup if nip then ;
: vp0 ( default -- n ) 0 swap vparm@ ;
: vcsi ( -- ) vparm 8 cells erase  0 vcur !  0 vpriv !  2 vstate ! ;
: vattr+ ( bit -- ) vattr @ or vattr ! ;
: vattr- ( bit -- ) invert vattr @ and vattr ! ;
: vsgr1 ( n -- )
  dup 0= if drop 0 vattr ! exit then
  dup 1 = if drop 1 vattr+ exit then
  dup 4 = if drop 2 vattr+ exit then
  dup 7 = if drop 4 vattr+ exit then
  dup d# 22 = if drop 1 vattr- exit then
  dup d# 24 = if drop 2 vattr- exit then
  d# 27 = if 4 vattr- then ;
: vsgr ( -- ) vcur @ 1+ 0 do vparm i cells + @ vsgr1 loop ;
: verase-line ( -- )
  0 vp0
  dup 0= if drop vx @ #vcols vy @ vwipe exit then
  1 = if 0 vx @ 1+ vy @ vwipe else vy @ vwipe-line then ;
: verase-screen ( -- )
  0 vp0
  dup 0= if drop
    vx @ #vcols vy @ vwipe  #vlines vy @ 1+ ?do i vwipe-line loop exit then
  1 = if 0 vx @ 1+ vy @ vwipe  vy @ 0 ?do i vwipe-line loop
  else vclear then ;
: vregion ( -- )
  1 vp0 1-  1 #vlines vparm@ 1-            ( top bot )
  2dup < over #vlines < and 2 pick 0< 0= and
  if vbot ! vtop ! else 2drop  0 vtop !  #vlines 1- vbot ! then
  0 0 vgo ;
: vin-region? ( -- f ) vy @ vtop @ vbot @ 1+ within ;
: vins-lines ( n -- )
  vin-region? 0= if drop exit then
  vtop @ >r  vy @ vtop !  0 ?do vscroll-down loop  r> vtop ! ;
: vdel-lines ( n -- )
  vin-region? 0= if drop exit then
  vtop @ >r  vy @ vtop !  0 ?do vscroll-up loop  r> vtop ! ;
: vrest ( -- n ) #vcols vx @ - ;       \ from the cursor to the line's end
: vins-chars ( n -- )
  vrest min  dup 0> 0= if drop exit then  >r
  vx @ vy @ vcell
  dup vch + dup r@ + vrest r@ - safe-move   dup vch + r@ bl fill
  dup vat + dup r@ + vrest r@ - safe-move   vat + r@ erase
  r> drop  vy @ vdirty ;
: vdel-chars ( n -- )
  vrest min  dup 0> 0= if drop exit then  >r
  vx @ vy @ vcell
  dup vch + dup r@ + swap vrest r@ - safe-move
  dup vch + vrest r@ - + r@ bl fill
  dup vat + dup r@ + swap vrest r@ - safe-move
  vat + vrest r@ - + r@ erase
  r> drop  vy @ vdirty ;
: verase-chars ( n -- ) vx @ + #vcols min  vx @ swap vy @ vwipe ;
\ answers to the far end
create vreply 20 allot   variable #vreply
: r+ ( c -- ) vreply #vreply @ + c!  1 #vreply +! ;
: r# ( n -- ) dup 0a / ?dup if ascii 0 + r+ then  0a mod ascii 0 + r+ ;
: r[ ( -- ) 0 #vreply ! ;
: ]r ( -- ) vreply #vreply @ line-write ;
: resc[ ( -- ) r[ 1b r+ 5b r+ ;
: vreport ( -- )
  0 vp0  dup 6 = if drop               \ where the cursor is
    resc[ vy @ 1+ r# 3b r+ vx @ 1+ r# ascii R r+ ]r exit then
  5 = if resc[ ascii 0 r+ ascii n r+ ]r then ;
: videntify ( -- )                     \ a VT100, with nothing added
  vpriv @ if exit then
  resc[ 3f r+ ascii 1 r+ 3b r+ ascii 0 r+ ascii c r+ ]r ;
: vmode ( on? -- )
  vpriv @ 0= if drop exit then
  0 vp0  dup 1 = if drop app-keys ! exit then
  d# 25 = if 0= vhide ! else drop then ;
: vcsi-do ( c -- )
  0 vstate !
  dup ascii A = if drop vx @  vy @ 1 vp0 -  vgo exit then
  dup ascii B = if drop vx @  vy @ 1 vp0 +  vgo exit then
  dup ascii C = if drop vx @ 1 vp0 +  vy @  vgo exit then
  dup ascii D = if drop vx @ 1 vp0 -  vy @  vgo exit then
  dup ascii E = if drop 0  vy @ 1 vp0 +  vgo exit then
  dup ascii F = if drop 0  vy @ 1 vp0 -  vgo exit then
  dup ascii G = if drop 1 vp0 1-  vy @  vgo exit then
  dup ascii d = if drop vx @  1 vp0 1-  vgo exit then
  dup ascii H = over ascii f = or if drop 1 1 vparm@ 1-  1 vp0 1-  vgo exit then
  dup ascii J = if drop verase-screen exit then
  dup ascii K = if drop verase-line exit then
  dup ascii m = if drop vsgr exit then
  dup ascii r = if drop vregion exit then
  dup ascii L = if drop 1 vp0 #vlines min vins-lines exit then
  dup ascii M = if drop 1 vp0 #vlines min vdel-lines exit then
  dup ascii @ = if drop 1 vp0 vins-chars exit then
  dup ascii P = if drop 1 vp0 vdel-chars exit then
  dup ascii X = if drop 1 vp0 verase-chars exit then
  dup ascii S = if drop 1 vp0 #vlines min 0 ?do vscroll-up loop exit then
  dup ascii T = if drop 1 vp0 #vlines min 0 ?do vscroll-down loop exit then
  dup ascii n = if drop vreport exit then
  dup ascii c = if drop videntify exit then
  dup ascii h = if drop true vmode exit then
  dup ascii l = if drop false vmode exit then
  dup ascii s = if drop vsave exit then
  dup ascii u = if drop vrestore exit then
  drop ;
: vcsi-byte ( c -- )
  dup ascii 0 ascii 9 between if
    ascii 0 -  vcur @ cells vparm +  dup @ 0a * rot +  d# 9999 min  swap !
    exit then
  dup 3b = if drop vcur @ 7 < if 1 vcur +! then exit then
  dup 3c 40 within if drop -1 vpriv ! exit then
  dup 20 30 within if drop exit then
  vcsi-do ;

\ ------------------------------------------------- what follows ESC
: vesc-do ( c -- )
  0 vstate !
  dup 5b = if drop vcsi exit then               \ [
  dup 5d = over ascii P = or if drop 4 vstate ! exit then   \ ] P: a string
  dup 28 = if drop 5 vstate ! exit then         \ ( names G0
  dup 29 = if drop 6 vstate ! exit then         \ ) names G1
  dup 23 = if drop 3 vstate ! exit then         \ #
  dup ascii D = if drop vlf exit then
  dup ascii E = if drop 0 vx !  0 vwrap !  vlf exit then
  dup ascii M = if drop vri exit then
  dup ascii 7 = if drop vsave exit then
  dup ascii 8 = if drop vrestore exit then
  dup ascii c = if drop vt-reset exit then
  drop ;
: vctl ( c -- )
  dup 0d = if drop 0 vx !  0 vwrap ! exit then
  dup 0a 0d within if drop vlf exit then
  dup 08 = if drop vx @ if -1 vx +! then  0 vwrap ! exit then
  dup 09 = if drop vx @ 8 + -8 and #vcols 1- min vx !  0 vwrap ! exit then
  dup 0e = if drop -1 vso ! exit then
  dup 0f = if drop 0 vso ! exit then
  dup 1b = if drop 1 vstate ! exit then
  dup 18 = over 1a = or if drop 0 vstate ! exit then
  drop ;
: vt-byte ( c -- )
  -1 vnew !
  dup 20 < if
    vstate @ 4 = if dup 7 = if drop 0 vstate ! exit then then
    vctl exit then
  vstate @ 0= if vput exit then
  vstate @ 1 = if vesc-do exit then
  vstate @ 2 = if vcsi-byte exit then
  vstate @ 3 = if drop 0 vstate ! exit then
  vstate @ 4 = if drop exit then
  vstate @ 5 = if ascii 0 = vg0 ! else ascii 0 = vg1 ! then  0 vstate ! ;

\ ------------------------------------------------------------- telnet
\ The far end asks what the terminal will do ( DO ) and says what it
\ will do itself ( WILL ).  This one will say what kind it is (18) and
\ how big (1F) and not wait to be asked to go ahead (3); the far end may
\ echo (1) and do the same (3).  Everything else is declined.
\ tn-st: 0 text, 1 after IAC, 2 after a verb, 3 in an aside, 4 at an IAC
\ in one.
variable tn-st   variable tn-verb   variable tn-sb1   variable tn-sb2
variable tn-sb#
variable tn-echo                       \ the far end shows what is typed
: tn3 ( a b c -- ) r[ rot r+ swap r+ r+ ]r ;
: tn-size ( -- )
  r[ 0ff r+ 0fa r+ 1f r+  0 r+ #vcols r+  0 r+ #vlines r+  0ff r+ 0f0 r+ ]r ;
: tn-kind ( -- )
  r[ 0ff r+ 0fa r+ 18 r+ 0 r+
  ascii V r+ ascii T r+ ascii 1 r+ ascii 0 r+ ascii 0 r+  0ff r+ 0f0 r+ ]r ;
: tn-answer ( option -- )
  dup 1 = if tn-verb @ 0fb = if tn-echo on then
    tn-verb @ 0fc = if tn-echo off then then
  tn-verb @ 0fd = if                   \ DO
    dup 18 = over 1f = or over 3 = or
    if 0ff 0fb 2 pick tn3  1f = if tn-size then else 0ff 0fc rot tn3 then
    exit then
  tn-verb @ 0fb = if                   \ WILL
    dup 1 = over 3 = or if 0fd else 0fe then  0ff swap rot tn3 exit then
  drop ;
: tn-byte ( c -- )
  tn-st @ 0= if dup 0ff = if drop 1 tn-st ! else vt-byte then exit then
  tn-st @ 1 = if
    dup 0ff = if 0 tn-st !  vt-byte exit then
    dup 0fa = if drop 3 tn-st !  0 tn-sb# ! exit then
    dup 0fb 0ff within if tn-verb !  2 tn-st ! exit then
    drop 0 tn-st ! exit then
  tn-st @ 2 = if 0 tn-st !  tn-answer exit then
  tn-st @ 3 = if
    dup 0ff = if drop 4 tn-st ! exit then
    tn-sb# @ 0= if dup tn-sb1 ! then
    tn-sb# @ 1 = if dup tn-sb2 ! then
    drop 1 tn-sb# +! exit then
  0f0 = if
    0 tn-st !
    tn-sb1 @ 18 =  tn-sb2 @ 1 = and  tn-sb# @ 1 > and if tn-kind then
  else 3 tn-st ! then ;

\ ----------------------------------------------------------- the keys
\ Cursor keys come as 1C to 1F (left, right, up, down), as from a Mac's
\ keyboard; a serial console sends its own ESC [ A, which goes through
\ as it is.
create vkey 4 allot
variable vuf                           \ ctrl-U was typed
variable vt-done   variable vt-over    \ leave; the far end has hung up
variable vt-armed                      \ PHONE will hang up (see vt-loop)
: vsend1 ( c -- ) vkey c!  vkey 1 line-write ;
\ A far end that has not said it will echo wants whole lines, ended by a
\ return and a line feed, and we show what is typed (freechess.org).  One
\ that has said so gets the return alone, as it always did.
create veol 0d c, 0a c,
: vtype ( c -- )
  tn-echo @ if vsend1 exit then
  dup 0d = if
    drop veol 2 line-write  0d vctl 0a vctl  -1 vnew ! exit then
  dup vsend1
  dup 8 = if vctl bl vput 8 vctl  -1 vnew ! exit then
  dup 20 7f within if vput -1 vnew ! else drop then ;
: varrow ( c -- )
  1b vkey c!  app-keys @ if ascii O else 5b then vkey 1+ c!  vkey 2+ c!
  vkey 3 line-write ;
: vt-key ( c -- )
  key-seen
  vt-over @ if drop -1 vt-done ! exit then
  uf-down @ vuf @ or if
    dup 27 = if                         \ PHONE
      uf-down @ vt-armed @ 0= and if drop exit then
      drop -1 vt-done ! exit then
    vuf @ if 0 vuf !  vsend1 exit then
  then
  dup 15 = if drop -1 vuf ! exit then
  dup 1c = if drop ascii D varrow exit then
  dup 1d = if drop ascii C varrow exit then
  dup 1e = if drop ascii A varrow exit then
  dup 1f = if drop ascii B varrow exit then
  vtype ;

\ ----------------------------------------------------------- the call
400 constant /vrx   /vrx bigalloc constant vrx
: vt-ended ( -- )
  -1 vt-over !  0 vattr !  0 vg0 !  0 vso !  0 vhide !
  0d vctl  0a vctl  " [The call is over.  Press a key.]" vsay  -1 vnew ! ;
: vt-rx ( -- )
  4 0 do
    vrx /vrx line-read
    dup 0< if drop vt-ended unloop exit then
    dup 0= if drop unloop exit then
    0 ?do vrx i + c@ tn-byte loop
  loop ;
\ The keys the editor watches being held (USE FRONT, LEAP) still go up
\ and down during a call, and the Cat does not hear of it: ANSWER was
\ pressed with USE FRONT, which is let go here.  The events are taken
\ as they come ( do-event keeps the state of the keys), and when the
\ call ends the Cat is sent whatever is different from when it began.
variable vmods
\ A call placed with PHONE (from a gopher menu) begins with USE FRONT
\ and ' still down, and that key may repeat: it is not PHONE again, to
\ hang up, until USE FRONT has been let go once.
: vt-mods ( -- )
  cat shiftstate  vmods @ cat& shiftstate !      ( now )
  8 1 do
    dup vmods @ xor 1 i lshift and if
      dup 1 i lshift and if i mod-down else i mod-up then
    then
  loop drop ;
: vt-loop ( -- )
  begin
    key-poll  begin ev? while do-event repeat  cat& kstat off
    uf-down @ 0= if vt-armed on then
    vt-over @ 0= if vt-rx else wire-idle then   \ (the card is still on)
    vnew @ if 0 vnew !  vt-show else idle-rest then
    vt-done @
  until ;
: vt-call ( place len -- )
  line-up? @ if line-close  line-up? off  light-off then
  vt-reset  " Calling " vsay  2dup vsay  "  ..." vsay  vt-show
  line-open dup if cat error exit then  2drop
  raw-line? on
  0 tn-st !  0 tn-echo !  0 vt-done !  0 vt-over !  0 vuf !  0 vt-armed !
  vt-reset
  cat shiftstate vmods !
  ['] vt-key to typed
  own-keys  ['] vt-loop catch drop  lend-keys
  ['] console-char to typed
  vt-mods
  line-close  raw-line? off ;
: vt ( "place" -- )
  parse-word dup 0= if
    2drop " vt needs a place to call:  vt host  or  vt host!port" cat error
    exit then
  vt-call ;
' vt-call to g-term
