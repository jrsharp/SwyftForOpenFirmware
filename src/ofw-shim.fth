\ Swyft for Open Firmware
\ The network stack is FirmWorks' own (the ofw/inet files of their Open
\ Firmware, loaded as they are; see net.fth).  It was written for their
\ Forth kernel, and this file supplies the words of that kernel that
\ other firmwares lack.  The linked-list words, lex and cindex are
\ copied from forth/lib of the same source, and so:
\
\ Copyright (c) 2006 FirmWorks
\
\ Permission is hereby granted, free of charge, to any person obtaining
\ a copy of this software and associated documentation files (the
\ "Software"), to deal in the Software without restriction, including
\ without limitation the rights to use, copy, modify, merge, publish,
\ distribute, sublicense, and/or sell copies of the Software, and to
\ permit persons to whom the Software is furnished to do so, subject to
\ the following conditions:
\
\ The above copyright notice and this permission notice shall be
\ included in all copies or substantial portions of the Software.
\
\ THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
\ EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
\ MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
\ NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE
\ LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
\ OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION
\ WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
hex
: $eq ( a1 l1 a2 l2 -- f ) rot over <> if drop 2drop false exit then comp 0= ;
\ conditional compilation that works through a whole file in memory
\ tok: the next word of the input, whatever blank or line end is around
\ it (parse-word differs between firmwares on that)
: /s ( a l n -- a+n l-n ) tuck - >r + r> ;
: tok ( -- a l )
  source >in @ /s
  begin dup if over c@ 21 < else false then while 1 /s repeat
  over swap
  begin dup if over c@ 20 > else false then while 1 /s repeat
  drop  2dup swap -  swap source drop - >in ! ;
: cond? ( a l -- a l f )
  2dup " [if]" $eq >r  2dup " [ifdef]" $eq >r  2dup " [ifndef]" $eq
  r> or r> or ;
\ OpenBIOS takes a file a line at a time, so what is being skipped has
\ to be remembered from one line to the next
variable skip#
: skip-line ( -- )
  begin skip# @ while
    tok dup 0= if 2drop exit then
    cond? if 2drop 1 skip# +! else
      2dup " [then]" $eq if 2drop -1 skip# +! else
        " [else]" $eq if skip# @ 1 = if 0 skip# ! then then
      then
    then
  repeat ;
immediate
: [ifdef] tok $find if drop else 2drop 1 skip# ! postpone skip-line then ;
immediate
: [ifndef] tok $find if drop 1 skip# ! postpone skip-line else 2drop then ;
immediate
: [else] 1 skip# ! postpone skip-line ; immediate
: [then] ; immediate
: [if] ( f -- ) 0= if 1 skip# ! postpone skip-line then ; immediate
\ words every one of these firmwares has, but not under these names
[ifndef] /string : /string /s ; [then]
[ifndef] 2>r : 2>r ( a b -- ) r> -rot swap >r >r >r ; [then]
[ifndef] 2r> : 2r> ( -- a b ) r> r> r> swap rot >r ; [then]
[ifndef] u* : u* ( a b -- n ) * ; [then]
\ Apple's firmware has no search order to change: what the stack means
\ to put in the forth vocabulary goes into its own node, which is as good
[ifndef] also : also ; : only ; : previous ; : definitions ; : forth ; [then]
\ Their numbers have dots and commas in them for the eye ( h# ffff.fff8 ,
\ d# 64,000 ), which their kernel passes over.  Elsewhere a dot makes a
\ number two cells wide, so h# and d# are given here to pass over them.
create num-buf 20 allot
: clean ( a l -- a' l' )
  0 -rot bounds ?do
    i c@ dup [char] . = over [char] , = or
    if drop else over num-buf + c! 1+ then
  loop num-buf swap ;
: base# ( base "number" -- n )
  base @ >r base !  parse-word clean $number  r> base !
  abort" swyft: not a number"  state @ if postpone literal then ;
: h# 10 base# ; immediate
: d# 0a base# ; immediate
\ Their packages keep their state in instance variables and give those
\ their first values as the files load.  Apple's firmware does not carry
\ such values into an instance when it is opened.  There is one line and
\ one call here, so the variables can be ordinary ones.
: instance ;
: headers ;  : headerless ;  : partial-headers ;  : external ;
: purpose: 0a parse 2drop ;
: 4drop 2drop 2drop ;  : 5drop 4drop drop ;
: umax ( a b -- m ) 2dup u< if nip else drop then ;
\ the stack calls pause while it waits for a frame; it would wait for
\ ever for an address from a network that gives none
variable net-until
: pause ( -- )
  net-until @ ?dup if get-msecs swap - 0< 0= if 0 net-until ! -1 throw then then ;
variable base-was
: push-hex base @ base-was ! hex ;
: push-decimal base @ base-was ! decimal ;
: pop-base base-was @ base ! ;
: be-w@ ( a -- w ) dup c@ 8 lshift swap 1+ c@ or ;
: be-w! ( w a -- ) over 8 rshift over c!  1+ c! ;
: be-l@ ( a -- l ) dup be-w@ 10 lshift swap 2 + be-w@ or ;
: be-l! ( l a -- ) over 10 rshift over be-w!  2 + be-w! ;
: unaligned-l@ be-l@ ;  : unaligned-l! be-l! ;
: (.8) ( u -- a l ) <# u# u# u# u# u# u# u# u# u#> ;
: 3u.r ( u -- ) <# bl hold u# u#s u#> type ;
: cdump ( a l -- ) push-hex bounds ?do i c@ 3u.r loop pop-base ;
: .t/f ( f -- ) if ." true " else ." false " then ;
: cscount ( cstr -- a l ) dup begin dup c@ while 1+ repeat over - ;
: place ( a l to -- ) pack drop ;
: place-cstr ( a l cstr -- cstr ) >r tuck r@ swap move r@ + 0 swap c! r> ;
: $cat ( a l pstr -- ) >r r@ count + swap dup >r move r> r@ c@ + r> c! ;
: $cstr ( a l -- cstr ) drop ;
: $abort ( a l -- ) type cr -2 throw ;
: collect( ;  : )collect " " ;
: cpu-arch " " ;
: chosen-string ( xt a l -- ) 2drop drop ;
: config-string ( a l max "name" -- )   \ a setting; its default
  drop  2dup " 255.255.255.255" $eq if 2drop " dhcp" then
  create dup c, here over allot swap move  does> count ;
: skipstr 0 0 ;  : +level ;  : -level ;
: ," [char] " parse 2drop ;
\ linked lists, from forth/lib/linklist.fth
: list: variable ;
: listnode /n ;
: nodetype: ( size "name" -- ) create 0 , , ;
: node-length ( nodetype -- len ) na1+ @ ;
: >next-node @ ;
: insert-after ( new prev -- ) 2dup >next-node swap ! ! ;
: delete-after ( prev -- deleted ) dup @ tuck @ swap ! ;
: find-node ( ??? list acf -- ??? prev this|0 )
  over 0= if drop 0 exit then
  >r >r 0 >r
  begin
    r> drop r>  dup >next-node dup 0= if r> drop exit then
    tuck r@ -rot >r >r  execute
  until r> r> r> drop ;
: find-node? ( ??? list acf -- ??? false | ??? node true )
  find-node ?dup if nip true else drop false then ;
: last-node ( list -- node ) ['] 0= find-node drop ;
: add-nodes ( adr len nodetype -- )
  dup node-length swap last-node
  2swap bounds ?do i swap ! i over +loop  0 swap ! drop ;
: more-nodes ( #nodes nodetype -- )
  tuck node-length * dup alloc-mem swap rot add-nodes ;
: allocate-node ( nodetype -- node )
  dup @ 0= if d# 10 over more-nodes then
  dup >next-node dup >next-node rot ! ;
: free-node ( node nodetype -- ) insert-after ;
: get-encoded-int ( a l -- n ) drop be-l@ ;
: get-encoded-string ( a l -- a l-1 ) 1- ;
: u.. ( n -- ) <# u# u# u#> type ;
: .enaddr ( a -- ) push-hex 5 0 do dup c@ u.. 1+ ." :" loop c@ u.. pop-base ;
: cindex ( adr len char -- [ index true ] | false )
  false swap 2swap bounds ?do dup i c@ = if nip i true rot leave then loop drop ;
0 value delim
: lex ( text$ delim$ -- rem$ head$ delim true | text$ false )
  0 to delim
  2over bounds ?do
    2dup i c@ cindex if nip nip c@ dup to delim left-parse-string leave then
  loop
  delim if delim true else 2drop false then ;
: split-string ( a l c -- head$ tail$ )   \ the tail starts at c
  >r 2dup begin dup if over c@ r@ <> else false then while 1 /string repeat
  r> drop  dup >r 2swap r> - 2swap ;
: upc ( c -- c' ) dup [char] a [char] z 1+ within if 20 - then ;
: upper ( a l -- ) bounds ?do i c@ upc i c! loop ;
: safe->number ( a l -- n ) $number if -1 throw then ;
: string-array create 0 c, does> nip ;
: end-string-array ;
: th ( "hex" -- n ) base @ >r hex parse-word $number drop r> base !
  state @ if postpone literal then ; immediate
\ what ofw/inet/loadtftp.fth sets up before the package
defer show-progress   ' noop to show-progress
0 value bootnet-debug
0 value udp-checksum?
d# 100 value tftp-retries               \ their netload.fth sets it
defer setup-ip-attr   ' noop to setup-ip-attr
create use-dhcp
create do-ip-frag-reasm
0 value rpc-xid
0 value obp-tftp-ih
variable warning
create lbuf 200 allot
: eval-line ( a l -- )
  skip# @ if
    " skip-line " lbuf swap move
    1f0 min tuck lbuf 0a + swap move  lbuf swap 0a + evaluate
  else evaluate then ;
: line-len ( a l -- n )
  0 begin 2dup > if 2 pick over + c@ 0a <> else false then while 1+ repeat
  nip nip ;
: eval-lines ( a l -- )
  over + >r
  begin dup r@ u< while
    dup r@ over - line-len  2dup + 1+ >r  eval-line  r>
  repeat drop r> drop ;
\ Apple's evaluate takes a whole file, and stops compiling when it returns
[ifdef] one-line-evaluate : src-eval eval-lines ; [then]
[ifndef] one-line-evaluate : src-eval evaluate ; [then]
: fload ( "name" -- )
  srcdev fl-buf swap move
  parse-word tuck  fl-buf srcdev nip +  swap move
  fl-buf swap srcdev nip +  read-file src-eval ;
: root-phandle ( -- ph ) 0 peer ;
\ stand-init: NAME ... ;  is start-up code of theirs.  Where a file is
\ taken whole it is passed over; OpenBIOS has to compile it to get by it.
[ifdef] one-line-evaluate : stand-init: 0a parse 2drop " : stand-init-word" evaluate ; [then]
: semi? ( addr len -- f ) 1 = swap c@ ascii ; = and ;
[ifndef] one-line-evaluate : stand-init: begin tok dup 0= >r semi? r> or until ; [then]
variable pkg-was
: package( ( ih -- ) my-self pkg-was !  to my-self ;
: )package ( -- ) pkg-was @ to my-self ;
\ the one 2value, x$ of encdec.fth, as two values and a  to  that knows it
0 value x-adr   0 value x-len
: x$! ( a l -- ) to x-len to x-adr ;
: x$ ( -- a l ) x-adr x-len ;
: 2value ( a l "name" -- ) parse-word 2drop 2drop ;
: to
  >in @ parse-word " x$" $eq if
    drop state @ if postpone x$! else x$! then
  else >in ! postpone to then ; immediate
: interact ;
\ alarm: the stack asks for two words to be run at intervals.  They are
\ run when alarms is called, in the instance that asked.
create al-tab 4 4 * cells allot   al-tab 4 4 * cells erase
: al-find ( xt -- a | 0 )
  4 0 do
    al-tab i 4 * cells + dup @ 2 pick = if nip unloop exit then drop
  loop drop 0 ;
: alarm ( xt ms -- )
  ?dup 0= if al-find ?dup if 0 swap ! then exit then
  swap dup al-find ?dup 0= if 0 al-find then
  dup 0= if drop 2drop exit then >r
  r@ !  r@ cell+ !  my-self r@ 2 cells + !  get-msecs r> 3 cells + ! ;
: alarms ( -- )
  4 0 do al-tab i 4 * cells + >r
    r@ @ if get-msecs r@ 3 cells + @ - r@ cell+ @ u< 0= if
      get-msecs r@ 3 cells + !
      my-self  r@ 2 cells + @ to my-self  r@ @ execute  to my-self
    then then r> drop
  loop ;
: is postpone to ; immediate           \ FirmWorks' is also sets a value
