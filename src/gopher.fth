\ Swyft for Open Firmware
\ Gopher, over the phone's line.  A gopher document is a document whose
\ first line is a gopher address:
\
\     gopher://host/                    a menu
\     gopher://host:70/0/about.txt      host, port, kind (0 text, 1 menu,
\                                       7 search) and the selector
\     gopher://host:23/8                a telnet call: the terminal (vt.fth)
\                                       has the screen until it is over
\
\ PHONE on that line fetches what it names, and the rest of the document
\ is replaced with it: only that document, so nothing kept elsewhere is
\ touched, and the text does not grow with every page read.  A menu's
\ lines that lead somewhere begin with a number (as the boot menu's do);
\ PHONE on one follows it, and line 0 goes back.  A search asks for its
\ words: type them after its question mark and press SEND.  To keep
\ something, copy it into another document before going on.
\
\ PHONE on an address anywhere else opens it in a new document, after the
\ one it is in.  In a gopher document it is followed in place.
\
\ Nothing is remembered here from one key to the next: where each line
\ leads is hidden in the line, and the pages come from in the first one
\ (picture.fth says how the Cat's text hides things), so a gopher document
\ saved on a disk is taken up again where it was left.
\
\ Every name here begins g- : the network stack is compiled after this,
\ and a short name of ours could hide a word it counts on.
hex
20000 constant /g-raw   /g-raw bigalloc constant g-raw   variable g-raw#
18000 constant /g-out   /g-out bigalloc constant g-out   variable g-out#
variable g-max                         \ how much of it this page may use
: g+ ( addr len -- )
  g-max @ g-out# @ - min 0 max >r  g-out g-out# @ + r@ move  r> g-out# +! ;
: gc+ ( c -- ) g-out# @ g-max @ < if g-out g-out# @ + c!  1 g-out# +! else drop then ;
: g-hide+ ( addr len -- )              \ hidden: four bits to a byte
  bounds ?do i c@ dup 4 rshift 0f0 or gc+  0f and 0f0 or gc+ loop ;
: g-hidec+ ( c -- ) dup 4 rshift 0f0 or gc+  0f and 0f0 or gc+ ;
0e7 constant g-mark7
: g-clean+ ( addr len -- )             \ what can be shown, and no more
  bounds ?do i c@ dup 20 7f within over 9 = or if gc+ else drop then loop ;
: g-s= ( a1 l1 a2 l2 -- f ) rot over <> if drop 2drop false exit then comp 0= ;
: g-cut ( addr len c -- addr len1 rest len2 )  \ at the first c
  >r 2dup begin dup if over c@ r@ <> else false then while 1 /str repeat
  r> drop  dup >r 2swap r> - 2swap  dup if 1 /str then ;
: g-dec ( addr len -- n )              \ its leading digits
  0 -rot bounds ?do
    i c@ ascii 0 - dup 0a u< if swap d# 10 * + else drop leave then
  loop ;
: g-n>s ( n -- addr len ) base @ >r decimal <# u#s u#> r> base ! ;

\ g-at: how far a key got, for the message if it fails
variable g-at
\ ------------------------------------------------- where we are
create g-host 50 allot   variable g-host#   variable g-port   variable g-type
create g-sel 100 allot   variable g-sel#
create g-ask 80 allot    variable g-ask#
: g-host! ( addr len -- ) 4f min dup g-host# !  g-host swap move ;
: g-sel! ( addr len -- ) 0ff min dup g-sel# !  g-sel swap move ;
: g-url+ ( -- )                        \ its address, onto the page
  " gopher://" g+  g-host g-host# @ g+
  g-port @ d# 70 <> if ascii : gc+  g-port @ g-n>s g+ then
  ascii / gc+  g-type @ gc+  g-sel g-sel# @ g+ ;
: g-url ( addr len -- ok? )            \ take an address apart
  over " gopher://" comp 0=  over 9 > and 0= if 2drop false exit then
  9 /str  ascii / g-cut  2swap ascii : g-cut
  dup if g-dec else 2drop d# 70 then g-port !  g-host!
  dup 0= if 2drop ascii 1 g-type !  0 g-sel# !
  else over c@ g-type !  1 /str g-sel! then  true ;

\ the pages come from, to go back to: their addresses, the last one first,
\ with a return between.  These are only where they are put while a key
\ is being carried out; they are kept in the page's first line.
140 constant /g-url
800 constant /g-hist
create g-shown /g-url allot   variable g-shown#    \ the page in the text
/g-hist bigalloc constant g-hist   variable g-hist#
/g-hist bigalloc constant g-tmp    variable g-tmp#
: g-leave ( -- )                       \ the page in the text joins them
  g-shown# @ 0= if exit then
  g-shown g-tmp g-shown# @ move  g-shown# @ g-tmp# !
  g-hist# @ g-shown# @ + 1+ /g-hist 80 - > if 0 g-hist# ! then   \ enough
  g-hist# @ if
    0d g-tmp g-tmp# @ + c!
    g-hist g-tmp g-tmp# @ + 1+ g-hist# @ move  g-hist# @ 1+ g-tmp# +! then
  g-tmp g-hist g-tmp# @ move  g-tmp# @ g-hist# ! ;
: g-pop ( -- addr len )                \ the last of them, taken off
  g-hist g-hist# @ 0d g-cut            ( url url# rest rest# )
  2swap dup g-tmp# !  g-tmp swap move
  dup g-hist# !  g-hist swap move
  g-tmp g-tmp# @ ;

\ ---------------------------------------------- the document
: g-doc ( -- addr )                    \ the break the cursor's document begins at
  cat bos cat narrowcursor? 0= if cat nextchar then  cat prevdoc ;
\ ( the Cat's own nextdoc goes by tables that are not yet right just
\ after text has been put in, so the end is found by stepping to it )
: g-doc-end ( -- addr )                \ and the break it ends at
  cat beot begin dup c@ 0b <>  over cat eot u< and while cat nextchar repeat ;
\ After a break the Cat may keep a paragraph's format (its margins and so
\ on) in a packet: a byte E2 and 38 more.  The text begins after it.
: g-fmt? ( -- f ) g-doc cat brk+ c@ 0e2 = ;
: g-text ( -- addr ) g-doc cat brk+  g-fmt? if 39 + then ;
create g-fl /g-url allot   variable g-fl#          \ its first line
: g-fl+ ( c -- more? )
  dup 0bf > if drop true exit then    \ hidden, or an attribute
  dup 20 < if drop false exit then
  g-fl# @ /g-url 1- < if g-fl g-fl# @ + c!  1 g-fl# +! else drop then true ;
: g-first ( -- )
  0 g-fl# !  g-text
  begin dup cat gap u< while dup c@ g-fl+ 0= if drop exit then 1+ repeat drop
  cat beot
  begin dup cat eot u< while dup c@ g-fl+ 0= if drop exit then 1+ repeat drop ;
: g-first-line ( -- )
  g-first
  begin g-fl# @ if g-fl g-fl# @ + 1- c@ 21 < else false then while
    -1 g-fl# +! repeat ;
: g-addr? ( -- f ) g-fl " gopher://" comp 0=  g-fl# @ 9 > and ;
: g-on-first? ( -- f ) line-start  g-doc cat brk+ = ;
: g-same? ( -- f ) g-fl g-fl# @ g-shown g-shown# @ g-s= ;
\ what is hidden in a line, from addr to the line's end
\ ( the text is in two parts with a gap between: ..gap and beot..eot )
variable g-q   create g-pkt 900 allot   variable g-pkt#
: g-q+ ( -- c )                        \ the next byte; at the end, a break
  g-q @ dup cat gap = if drop cat beot then
  dup cat eot u< 0= if drop 0b exit then  dup 1+ g-q !  c@ ;
: g-hidden ( addr -- addr' len )
  g-q !  0 g-pkt# !
  begin g-q+ dup g-mark7 <> while
    dup 9 > swap 0e < and if g-pkt 0 exit then
  repeat drop
  begin g-q+ dup 0ef > while
    0f and 4 lshift  g-q+ 0f and or
    g-pkt# @ 900 < if g-pkt g-pkt# @ + c!  1 g-pkt# +! else drop then
  repeat drop
  g-pkt g-pkt# @ ;
\ Is the cursor's document a gopher document, whose text is ours to replace?
\ Its first line is an address, and then: there is nothing more; or the
\ line hides what ours hide, with a blank line after it, or the line back.
\ Anything else (a list of addresses, say) is the user's own text.
variable g-e
: g-more? ( -- f ) g-q @ g-e @ u< ;
: g-no-more? ( -- f )                  \ nothing to be seen from g-q on
  begin g-more? while
    g-q+ dup 20 >  swap 0c0 < and if false exit then
  repeat true ;
: g-starts? ( addr len c -- f ) over if nip swap c@ = else 3drop false then ;
: g-doc? ( -- f )
  g-addr? 0= if false exit then
  g-doc-end g-e !
  g-text g-hidden ascii a g-starts? 0= if g-no-more? exit then
  g-more? 0= if true exit then
  g-q @ dup g-hidden ascii b g-starts? if drop true exit then
  g-q !  begin g-q+ dup 0bf > while drop repeat
  dup 0d = swap 0b = or ;
: g-recall ( -- )                      \ where this page is, and was come to from
  0 g-shown# !  0 g-hist# !
  g-text g-hidden
  dup if over c@ ascii a = else false then 0= if 2drop exit then
  1 /str  0d g-cut 2swap              ( rest rest# url url# )
  /g-url 1- min dup g-shown# !  g-shown swap move
  /g-hist min dup g-hist# !  g-hist swap move ;
variable g-a   variable g-b
\ A gopher page is laid out for a screen eighty characters wide, so the
\ document is given the whole width: the Cat's own LEFT MARGIN and RIGHT
\ MARGIN commands, with the settings filled in instead of asked for.
: g-tok ( "name" -- token ) parse-word anyfind e>tok @ ;
: g-all ( -- ) g-doc-end cat tapmove  g-text cat& op !  cat extend ;
: g-wide ( -- )
  g-all  cat preform  cat %setl cat& curop !
  0 cat ##ctrl 17 + c!  0 cat ##ctrl 15 + c!
  [ g-tok fixleft ] literal cat reform
  g-all  cat preform  cat %setr cat& curop !   \ reform lets the highlight go
  cat &horiz cat ##ctrl 16 + c!
  [ g-tok fixright ] literal cat reform ;
: g-put ( -- )                         \ the page takes the document's place
  g-text g-a !  g-doc-end g-b !
  g-b @ g-a @ <> if
    g-b @ cat tapmove  g-a @ cat& op !  cat extend  cat Erase then
  g-out g-out# @ cat insertblock
  g-wide
  g-text cat nextchar cat tapmove
  cat redisplay cat widecursor ;

\ ------------------------------------------------------ fetching
create g-dial 60 allot   variable g-dial#
: g-d+ ( addr len -- ) tuck g-dial g-dial# @ + swap move  g-dial# +! ;
create g-eol 0d c, 0a c,   create g-tab 9 c,
variable g-idle   variable g-done
: g-pull ( -- )                        \ all of it, until the far end closes
  0 g-raw# !  g-done off  get-msecs g-idle !
  begin
    g-raw g-raw# @ +  /g-raw g-raw# @ -  line-read
    dup 0> if g-raw# +!  get-msecs g-idle ! else 0< if g-done on then then
    get-msecs g-idle @ - d# 20000 u< 0= if g-done on then
    g-raw# @ /g-raw = if g-done on then
  g-done @ until ;
: g-get ( -- ok? )
  4 g-at !
  line-up? @ if " Hang up the phone first" cat error false exit then
  light-wait
  0 g-dial# !  " tcp!" g-d+  g-host g-host# @ g-d+  " !" g-d+
  g-port @ g-n>s g-d+
  g-dial g-dial# @ line-open  dup if light-off cat error false exit then 2drop
  line-light  raw-line? on
  g-sel g-sel# @ line-write
  g-ask# @ if g-tab 1 line-write  g-ask g-ask# @ line-write then
  g-eol 2 line-write
  5 g-at !  g-pull  line-close  raw-line? off  light-off  true ;

\ ------------------------------------------------ making the page
\ A menu's line is its kind, what to show, and then with tabs between:
\ the selector, the host and the port.  Those that lead somewhere are
\ numbered, and have their kind and the rest hidden in them.
variable g-it#
create g-fld 8 cells allot
: g-fields ( addr len -- )
  4 0 do 9 g-cut 2swap  g-fld i 2* cells +  tuck cell+ !  ! loop 2drop ;
: g-f@ ( i -- addr len ) 2* cells g-fld +  dup @ swap cell+ @ ;
: g-link? ( kind -- f ) dup ascii 0 = over ascii 1 = or
  over ascii p = or  over ascii 8 = or  swap ascii 7 = or ;
: g-mark ( kind -- c )
  dup ascii 1 = if drop ascii / exit then
  dup ascii 8 = if drop ascii > exit then
  dup ascii p = if drop ascii * exit then  ascii 7 = if ascii ? else 20 then ;
: g-num+ ( n -- ) g-n>s  3 over - 0 max 0 ?do 20 gc+ loop  g+ ;
: g-keep ( kind -- )                   \ a line that leads somewhere
  1 g-it# +!  g-it# @ g-num+  dup g-mark gc+  20 gc+  0 g-f@ g-clean+
  g-mark7 gc+  g-hidec+  1 g-f@ g-hide+  9 g-hidec+
  2 g-f@ g-hide+  9 g-hidec+  3 g-f@ g-hide+  0d gc+ ;
: g-menu-line ( addr len -- )
  dup 0= if 2drop 0d gc+ exit then
  over c@ >r  1 /str g-fields
  r@ ascii i = if
    0 g-f@ dup if "      " g+ then g-clean+  0d gc+   \ under the links' text
  else
    r@ g-link? if r@ g-keep else
      r@ ascii 3 = if "    ! " g+ else "  (" g+  r@ gc+  " ) " g+ then
      0 g-f@ g-clean+  0d gc+
    then
  then r> drop ;
: g-text-line ( addr len -- ) g-clean+  0d gc+ ;
: g-lines ( xt -- )                    \ each line of what came; a dot ends it
  >r g-raw g-raw# @
  begin dup 0> while
    0a g-cut 2swap
    dup if 2dup + 1- c@ 0d = if 1- then then
    dup 1 = if over c@ ascii . = if 2drop 2drop r> drop exit then then
    r@ execute
  repeat 2drop r> drop ;
\ How long a page may be: the Cat keeps a second copy while it changes the
\ margins, so half of the room there is, with some to spare.
: g-fit ( most -- )
  g-doc-end g-text - 2/ 800 -  min  400 max  g-max ! ;
: g-top ( -- )                         \ the first line, and what it hides
  18000 g-fit  0 g-out# !  0 g-it# !
  g-url+  g-mark7 gc+  ascii a g-hidec+  g-out g-out# @ 3 - g-hide+
  g-hist# @ if 0d g-hidec+  g-hist g-hist# @ g-hide+ then  0d gc+
  g-hist# @ if "   0  (back)" g+  g-mark7 gc+ ascii b g-hidec+  0d gc+ then
  0d gc+ ;
' gc+ to p-c+
: g-pic-page ( -- )
  6 g-at !  g-top
  g-raw g-raw# @ p-pbm if
    p-line# 0 ?do
      g-out# @ /p-line + g-max @ > if leave then  i p-line
    loop
  else
    " That is not a picture that can be shown here (raw PBM only)." g+  0d gc+
  then
  7 g-at !  g-put  8 g-at ! ;
: g-page ( -- )
  g-type @ ascii p = if g-pic-page exit then
  6 g-at !  g-top
  g-type @ ascii 0 = if g-max @ 6000 min g-max ! ['] g-text-line
  else ['] g-menu-line then
  g-lines  7 g-at !  g-put  8 g-at ! ;
\ A line of kind 7 is a search on most menus, but it is gopher's only
\ way to ask for anything typed (a name, an order), so the page does not
\ call it a search: it shows what the menu's own line said, when it was
\ come to from one, and asks for a reply.
create g-ttl 80 allot   variable g-ttl#
: g-ask-page ( -- )
  g-top
  g-ttl# @ if
    g-ttl g-ttl# @ g+  0d gc+
    " Type your reply after the question mark, and press SEND." g+
  else
    " Type what is asked for (or what to look for) after the question mark," g+
    0d gc+  " and press SEND." g+
  then
  0d gc+  " ? " g+  g-put  g-doc-end cat tapmove  cat redisplay ;

\ --------------------------------------------- addresses in the text
\ An address anywhere is as good as a line of a menu: the one the cursor
\ is in, or else the first on its line, or the first highlighted.  It
\ ends at a blank, unless it is all that is highlighted; and a stop or a
\ bracket after it is not part of it.
1000 constant /g-ln
/g-ln 10 + bigalloc constant g-ln   variable g-ln#   variable g-cur
variable g-ua   variable g-u#
: g-ln+ ( c -- )                       \ a return is kept as a 1
  dup 0bf > if drop exit then
  dup 20 < if 9 = if 20 else 1 then then
  g-ln# @ /g-ln < if g-ln g-ln# @ + c!  1 g-ln# +! else drop then ;
: g-ln-range ( addr end -- ) swap ?do i c@ g-ln+ loop ;
: g-ln-end ( -- addr ) g-ln g-ln# @ + ;
: g-part? ( c -- f )
  dup 21 7f within  over 22 <> and  over ascii < <> and  swap ascii > <> and ;
: g-stop? ( c -- f ) >r " .,;:!?)]'" r> -rot bounds ?do
    i c@ over = if drop true unloop exit then loop drop false ;
: g-u-len ( addr -- len )
  dup begin dup g-ln-end u< if dup c@ g-part? else false then while 1+ repeat
  begin dup 1- c@ g-stop? while 1- repeat  swap - ;
: g-at-addr? ( addr -- f ) " gopher://" comp 0= ;
: g-scan ( -- )
  g-ln# @ 8 - 0 max 0 ?do
    g-ln i + g-at-addr? if
      g-ln i + g-u-len
      i g-cur @ > 0=  over i + g-cur @ < 0= and   \ the cursor is in it
      g-u# @ 0= or if g-u# !  g-ln i + g-ua ! else drop then
    then
  loop ;
: g-whole ( -- )                       \ all that is highlighted
  g-ln# @ 9 > if g-ln g-at-addr? else false then 0= if exit then
  g-ln dup g-ua !
  begin dup g-ln-end u< if dup c@ 1f > else false then while 1+ repeat
  begin dup 1- c@ 21 < while 1- repeat  g-ln - g-u# ! ;
: g-find ( -- addr len )
  g-ln g-ua !  0 g-u# !  0 g-ln# !  0 g-cur !
  cat ?extended if
    cat bos cat gap g-ln-range  g-whole  g-u# @ 0= if g-scan then
  else
    line-start cat gap g-ln-range  g-ln# @ g-cur !
    cat beot line-end g-ln-range  g-scan
  then  g-ua @ g-u# @ ;

\ From a document of the user's own, the page goes into a document after
\ it; or, if it is there already, it is fetched again.
: g-next ( break -- break' )
  begin cat nextchar dup c@ 0b <>  over cat eot u< and while repeat ;
: g-first-of ( break -- )              \ the first line after it, to g-fl
  0 g-fl# !  cat brk+
  begin dup cat eot u< while dup c@ g-fl+ 0= if drop exit then 1+ repeat drop ;
: g-there ( -- break true | false )    \ a gopher document that is this page
  0 g-out# !  /g-url g-max !  g-url+
  g-doc-end
  begin dup cat eot u< while
    dup g-first-of  g-addr? 0= if drop false exit then
    g-fl g-fl# @ g-out g-out# @ g-s= if true exit then
    g-next
  repeat drop false ;
: g-new ( -- )                         \ a new document, after this one
  g-out cat makedefdpkt  cat dpktsize g-out# !
  1000 g-max !  g-url+
  g-doc-end dup c@ 0b = if cat nextchar then  \ the cursor on the break,
  cat tapmove  g-out g-out# @ cat insertblock  \ to go in before it
  cat gap cat prevchar cat& bos !  cat redisplay cat widecursor
  g-doc-end cat tapmove ;

\ ------------------------------------------------------- the keys
\ A telnet call (kind 8) is not a page.  It is handed to the terminal,
\ and when the call is over the text is as it was.  (What a menu gives
\ as its selector is a name to log in with, which is left to the caller.)
: g-no-term ( addr len -- ) 2drop " There is no terminal here" cat error ;
defer g-term ( addr len -- )   ' g-no-term to g-term
: g-call? ( -- called? )
  g-type @ ascii 8 <> if false exit then
  0 g-dial# !  " tcp!" g-d+  g-host g-host# @ g-d+  " !" g-d+
  g-port @ ?dup 0= if d# 23 then g-n>s g-d+
  g-dial g-dial# @ g-term  true ;
: g-go ( -- )                          \ show what g-host .. g-sel name
  g-call? if exit then
  0 g-ask# !
  g-type @ ascii 7 = if g-ask-page exit then
  g-get if g-page then ;
: g-back ( -- )
  g-hist# @ 0= if " There is nowhere to go back to" cat error exit then
  g-pop g-url drop  g-go ;
: g-take ( addr len -- )               \ what a line of a menu hides
  over c@ g-type !  1 /str
  9 g-cut 2swap g-sel!  9 g-cut 2swap g-host!  g-dec g-port ! ;
: g-here ( -- addr len ) line-start g-hidden ;   \ what this line hides
: g-title ( -- )                       \ what this line of a menu shows
  0 g-ln# !  line-start cat gap g-ln-range  cat beot line-end g-ln-range
  g-ln g-ln# @
  begin dup if over c@ 20 = else false then while 1 /str repeat
  begin dup if over c@ ascii 0 - 0a u< else false then while 1 /str repeat
  dup if 1 /str then                  \ its mark
  begin dup if over c@ 20 = else false then while 1 /str repeat
  7f min dup g-ttl# !  g-ttl swap move ;
: g-open ( -- handled? )                \ PHONE, in a document of the user's own
  g-find g-url 0= if false exit then
  0 g-shown# !  0 g-hist# !  0 g-ask# !
  g-there if
    cat brk+  dup c@ 0e2 = if 39 + then  cat nextchar cat tapmove
    g-first-line  g-doc? if g-recall  g-go  true exit then
  then
  g-call? if true exit then
  g-type @ ascii 7 = if g-new g-ask-page true exit then
  g-get if g-new g-page then  true ;
: g-phone ( -- handled? )
  line-up? @ if false exit then       \ PHONE hangs up
  0 g-ttl# !
  1 g-at !  g-first-line  g-doc? 0= if g-open exit then
  g-recall
  g-on-first? if
    g-fl g-fl# @ g-url 0= if
      " That is not a gopher address" cat error true exit then
    g-same? 0= if g-leave then  g-go  true exit then
  2 g-at !  g-here dup 0= if
    2drop  g-find g-url if g-leave g-go true exit then
    g-shown# @ if " That line leads nowhere"
    else " Press PHONE on the first line" then cat error true exit then
  over c@ ascii b = if 2drop g-back true exit then
  3 g-at !  g-title  g-take  g-call? if true exit then  g-leave  g-go  true ;
: g-send ( -- handled? )               \ words for the search page we are on
  g-first-line  g-doc? 0= if false exit then
  g-on-first? if false exit then
  g-fl g-fl# @ g-url 0= if false exit then
  g-type @ ascii 7 <> if false exit then
  selection>xbuf trimmed
  dup if over c@ ascii ? <> else true then if 2drop false exit then
  1 /str                              \ the page's own question mark
  begin dup if over c@ 21 < else false then while 1 /str repeat
  dup 0= if 2drop " Type something after the question mark first" cat error true exit then
  7f min dup g-ask# !  g-ask swap move
  g-recall  g-get if g-page then  true ;
\ Whatever goes wrong in here is said, so that EXPLAIN has it: the number
\ is the firmware's own for the error.
create g-oops 30 allot   variable g-oops#
: g-o+ ( addr len -- ) tuck g-oops g-oops# @ + swap move  g-oops# +! ;
: g-said ( n -- )
  0 g-oops# !  " Gopher failed at step " g-o+  g-at @ g-n>s g-o+
  dup 0< if negate " : error -" else " : error " then g-o+  g-n>s g-o+
  g-oops g-oops# @ cat error ;
: g-safe ( xt -- handled? )
  catch ?dup if g-said  raw-line? off  line-close  light-off  true then ;
: g-phone-key ( -- handled? ) ['] g-phone g-safe ;
: g-send-key ( -- handled? ) ['] g-send g-safe ;
' g-phone-key to gopher-phone   ' g-send-key to gopher-send
