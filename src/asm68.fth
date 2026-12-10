\ Swyft for Open Firmware
\ A 68000 "assembler" for the Cat's code words.  It accepts the tForth
\ assembler syntax (source dest size mnemonic,) but instead of machine
\ code it compiles Forth that performs each instruction on a set of
\ virtual registers.  A code word becomes a chain of basic blocks; each
\ block is a nameless definition that returns the next block to run
\ (or 0 to return to Forth).  Branches, labels, jsr and rts are just
\ different ways of choosing the next block.
hex

\ ------------------------------------------------------------ run time
create regs 10 cells allot             \ d0-d7 a0-a7
regs 3c + constant a7
create vstk 1000 allot                 \ a7 stack while a code word runs
vstk 1000 + constant vstk0
variable ccA  variable ccB  variable ccK  variable ccS
variable ccC  variable ccV  variable ccX
\ flags are kept lazily:  ccK 0/2: as if after  cmp  (ccA = dest,
\ ccB = source, both sign extended; ccS = size when ccK = 2);
\ ccK 1: result in ccA, carry and overflow in ccC and ccV.

: sx1 ( b -- n ) ff and dup 80 and if ffffff00 or then ;
: sx2 ( w -- n ) ffff and dup 8000 and if ffff0000 or then ;
: sxn ( v size -- n ) dup 1 = if drop sx1 exit then 2 = if sx2 then ;
: msk ( size -- mask )
  dup 1 = if drop ff exit then 2 = if ffff else ffffffff then ;
: fl ( n -- ) ccA ! 0 ccB ! 0 ccK ! ;
: flz ( r size -- r ) over swap sxn fl ;
: op-cmp ( s d size -- ) dup ccS ! >r r@ sxn ccA ! r> sxn ccB ! 2 ccK ! ;
: op-sub ( s d size -- r ) op-cmp ccA @ ccB @ 2dup u< ccX ! - ;
: op-add ( s d size -- r )
  >r r@ sxn swap r@ sxn
  2dup + r@ sxn >r
  2dup r@ xor swap r@ xor and 0< ccV !
  r> r> swap >r
  dup 4 = if drop nip r@ swap u<
  else msk >r r@ and swap r@ and + r> u> then
  dup ccC ! ccX !
  r> dup ccA ! 0 ccB ! 1 ccK ! ;
: op-addx ( s d size -- r )            \ flags only approximate
  >r + ccX @ if 1+ then
  dup r@ msk and over <> dup ccC ! ccX !  r> flz  1 ccK !  0 ccV ! ;
: op-subx ( s d size -- r )
  >r swap - ccX @ if 1- then
  dup r@ msk and over <> dup ccC ! ccX !  r> flz  1 ccK !  0 ccV ! ;
\ packed decimal, a byte (two digits) at a time, with the extend flag
: op-abcd ( s d size -- r )
  drop ff and swap ff and
  2dup 0f and swap 0f and + ccX @ if 1+ then
  dup 9 > if 6 + then
  -rot 0f0 and swap 0f0 and + +
  dup 99 > if 60 + -1 else 0 then dup ccC ! ccX !
  ff and 1 flz  1 ccK !  0 ccV ! ;
: op-sbcd ( s d size -- r )
  drop ff and swap ff and              ( d s )
  2dup 0f and swap 0f and swap - ccX @ if 1- then   ( d s lo )
  dup 0< if 6 - then
  -rot 0f0 and swap 0f0 and swap - +
  dup 0< if 60 - -1 else 0 then dup ccC ! ccX !
  ff and 1 flz  1 ccK !  0 ccV ! ;
: -! ( n addr -- ) swap negate swap +! ;

: c-tr true ;   : c-nt false ;
: c-eq ccA @ ccB @ = ;   : c-ne ccA @ ccB @ <> ;
: c-cs ccK @ 1 = if ccC @ else ccA @ ccB @ u< then ;
: c-cc c-cs 0= ;
: c-mi ccK @ 2 = if ccA @ ccB @ - ccS @ sxn 0< else ccA @ 0< then ;
: c-pl c-mi 0= ;
: c-lt ccK @ 1 = if ccA @ 0< ccV @ xor else ccA @ ccB @ < then ;
: c-ge c-lt 0= ;
: c-gt ccK @ 1 = if c-ge c-ne and else ccA @ ccB @ > then ;
: c-le c-gt 0= ;
: c-hi ccK @ 1 = if ccC @ 0= c-ne and else ccA @ ccB @ u> then ;
: c-ls c-hi 0= ;
: c-vs ccK @ 1 = if ccV @ else false then ;
: c-vc c-vs 0= ;
create cond-xts
  ' c-tr , ' c-nt , ' c-hi , ' c-ls , ' c-cc , ' c-cs , ' c-ne , ' c-eq ,
  ' c-vc , ' c-vs , ' c-pl , ' c-mi , ' c-ge , ' c-lt , ' c-gt , ' c-le ,

: post ( regcell n -- addr ) over @ dup >r + swap ! r> ;
: pre ( regcell n -- addr ) over @ swap - dup rot ! ;
: idx ( acell x -- addr )
  swap @ over 0f and cells regs +
  2 pick 10 and if @ else 2 + w@ sx2 then +  swap 8 rshift sx1 + ;
: vpush ( x -- ) -4 a7 +!  a7 @ ! ;
: vpop ( -- x ) a7 @ @  4 a7 +! ;
: br2 ( flag rec -- next ) swap if 4 + else 8 + then @ ;
: dbcc ( flag regcell -- exit? )
  swap if drop true exit then
  2 + dup w@ 1- ffff and tuck swap w!  ffff = ;

: sh-fl ( r c size -- r )
  >r dup ccC ! ccX ! 0 ccV !  r> over swap sxn ccA !  0 ccB !  1 ccK ! ;
: bit? ( v n -- f ) dup 1f u> if 2drop false else rshift 1 and 0<> then ;
: usl ( v n -- v' ) dup 1f u> if 2drop 0 else lshift then ;
: usr ( v n -- v' ) dup 1f u> if 2drop 0 else rshift then ;
: op-lsl ( cnt v size -- r )
  >r r@ msk and swap
  dup if 2dup r@ 8 * swap - bit? else false then
  -rot usl r@ msk and swap r> sh-fl ;
: op-lsr ( cnt v size -- r )
  >r r@ msk and swap
  dup if 2dup 1- bit? else false then
  -rot usr swap r> sh-fl ;
: op-asr ( cnt v size -- r )
  >r r@ sxn swap 1f min
  dup if 2dup 1- bit? else false then
  -rot >>a r@ msk and swap r> sh-fl ;
: op-rol ( cnt v size -- r )
  >r r@ msk and swap r@ 8 * mod
  2dup usl -rot r@ 8 * swap - usr or r@ msk and
  dup 1 and 0<> r> sh-fl ;
: op-ror ( cnt v size -- r )
  >r r@ msk and swap r@ 8 * mod
  2dup usr -rot r@ 8 * swap - usl or r@ msk and
  dup r@ 8 * 1- bit? r> sh-fl ;
: op-swap ( cell -- ) dup @ dup 10 lshift swap 10 rshift or dup fl swap ! ;
: op-exg ( a1 a2 -- ) over @ over @ swap rot ! swap ! ;
: op-mulu ( s cell -- ) dup >r @ ffff and * dup fl r> ! ;
: op-divu ( s cell -- )
  swap dup 0= if 2drop exit then
  over @ swap u/mod
  dup ffff u> if 3drop -1 ccV ! 1 ccK ! exit then
  dup sx2 fl  swap 10 lshift or swap ! ;
: bmask ( bit m -- mask ) and 1 swap lshift ;
: bt-b ( bit addr -- ) c@ swap 7 bmask and fl ;
: bt-l ( bit cell -- ) @ swap 1f bmask and fl ;
: bs-b ( bit addr -- ) swap 7 bmask over c@ 2dup and fl or swap c! ;
: bs-l ( bit cell -- ) swap 1f bmask over @ 2dup and fl or swap ! ;
: bc-b ( bit addr -- ) swap 7 bmask over c@ 2dup and fl swap invert and swap c! ;
: bc-l ( bit cell -- ) swap 1f bmask over @ 2dup and fl swap invert and swap ! ;
: bg-b ( bit addr -- ) swap 7 bmask over c@ 2dup and fl xor swap c! ;
: bg-l ( bit cell -- ) swap 1f bmask over @ 2dup and fl xor swap ! ;

\ run a code word: the Forth stack becomes the a7 stack and back again
variable run-rec                       \ the record being run
variable exit-caller                   \ set by a jump to <exit>
variable exit-seen                     \ the same, kept for thread.fth
: fs>vm ( ... -- ) depth dup cells vstk0 swap - a7 !  0 ?do a7 @ i cells + ! loop ;
: vm>fs ( -- ... ) vstk0 a7 @ - 2 >>a 0 max  0 ?do vstk0 i 1+ cells - @ loop ;
: call68 ( ... rec -- ... )
  ttab regs 1c + !                     \ bp: token table base
  >r fs>vm
  r> begin dup run-rec ! @ execute ?dup 0= until
  vm>fs
  \ "tc' <exit> jmp," ends the colon definition that called the code
  \ word: leave through its caller (which must have no locals)
  exit-caller @ if 0 exit-caller !  -1 exit-seen !  r> drop r> drop then ;
\ A jump to a word that is not assembler ( tc' move jmp, ) runs it as
\ Forth, on the Forth stack, and ends the code word.  Its record is
\ [prim-step][xt].
: prim-step ( -- 0 ) run-rec @ 4 + @ >r  vm>fs r> execute fs>vm  0 ;
: exit-step ( -- 0 ) -1 exit-caller !  0 ;

\ ------------------------------------------------------------- blocks
variable cur-rec
: new-rec ( -- rec ) aalign 0c aallot dup 0c erase ;
: store-action ( rec xt -- ) swap ! ;
: open-block ( rec -- ) cur-rec !  0 begin-anon ;
: end-block ( -- ) cur-rec @ ['] store-action end-anon ;
: fall ( -- rec )                      \ continue in a new block
  new-rec dup lit, end-block dup open-block ;
: slot-goto ( slot -- ) lit, ['] @ xt, end-block ;
: cc, ( cc -- ) 0f and cells cond-xts + @ xt, ;
: fbranch, ( -- false-slot )           \ run time: ( flag -- )
  cur-rec @ lit, ['] br2 xt, end-block
  cur-rec @ 8 +  new-rec dup cur-rec @ 4 + !  open-block ;
: branch, ( cc -- false-slot ) cc, fbranch, ;

\ ----------------------------------------------------------- operands
\ on the assembly-time stack, as in the original assembler:
\   r -1 Dn   r -2 An   r -3 (An)   r -4 (An)+   r -5 -(An)
\   d r -6 d(An)   x r -7 d(An,Xn)   n 4 -8 #n   anything else: absolute
create sop 3 cells allot   create dop 3 cells allot
variable asz  4 asz !
: done ( -- ) 4 asz ! ;
: getop ( ... op -- )
  >r dup -8 -1 between 0= if r@ 8 + !  9 r> ! exit then
  negate dup r@ !
  dup 6 < if drop r> 4 + ! exit then
  dup 8 < if drop r@ 4 + !  r> 8 + ! exit then
  drop 4 = if r> 8 + ! exit then
  drop r> drop " asm: unsupported operand" warn ;
: getsd ( src dst -- ) dop getop sop getop ;
: opreg ( op -- r ) 4 + @ ;
: areg? ( op -- f ) @ 2 = ;   : dreg? ( op -- f ) @ 1 = ;
: imm? ( op -- f ) @ 8 = ;
: acell ( op -- cell ) opreg 8 + cells regs + ;
: dcell ( op -- cell ) opreg cells regs + ;
: step ( op -- n ) asz @ dup 1 = if over opreg 7 = if drop 2 then then nip ;
: ea, ( op -- )                        \ run time: ( -- addr )
  dup @
  dup 1 = if drop dcell 4 asz @ - + lit, exit then
  dup 2 = if drop acell 4 asz @ - + lit, exit then
  dup 3 = if drop acell lit, ['] @ xt, exit then
  dup 4 = if drop dup acell lit, step lit, ['] post xt, exit then
  dup 5 = if drop dup acell lit, step lit, ['] pre xt, exit then
  dup 6 = if drop dup acell lit, ['] @ xt,
             8 + @ ?dup if lit, ['] + xt, then exit then
  dup 7 = if drop dup acell lit, 8 + @ lit, ['] idx xt, exit then
  dup 9 = if drop 8 + @ lit, exit then
  2drop 0 lit, " asm: bad operand" warn ;
: fetchsz, ( -- )
  asz @ dup 1 = if drop ['] c@ xt, exit then
  2 = if ['] w@ xt, else ['] @ xt, then ;
: storesz, ( -- )
  asz @ dup 1 = if drop ['] c! xt, exit then
  2 = if ['] w! xt, else ['] ! xt, then ;
: fetch, ( op -- ) dup imm? if 8 + @ asz @ msk and lit, else ea, fetchsz, then ;
: store, ( op -- ) ea, storesz, ;
: sx, ( -- ) asz @ 1 = if ['] sx1 xt, then asz @ 2 = if ['] sx2 xt, then ;
: fl, ( -- ) ['] dup xt, sx, ['] fl xt, ;
: sz, ( -- ) asz @ lit, ;
: dup>r, ( -- ) ['] dup xt, e->r ;
: rmw, ( xt -- )                       \ run time: ( s -- )
  dop ea, dup>r, fetchsz, sz, xt, e-r> storesz, ;

\ ---------------------------------------------------------- mnemonics
: a-move, getsd
  dop areg? if sop fetch, sx, 4 asz ! dop store, done exit then
  sop fetch, fl, dop store, done ;
: a-moveq, getsd sop 8 + @ sx1 dup lit, lit, ['] fl xt, 4 asz ! dop store, done ;
: a-clr, dop getop 0 lit, 0 lit, ['] fl xt, dop store, done ;
: a-tst, dop getop dop fetch, sx, ['] fl xt, done ;
: a-add, getsd
  dop areg? if sop fetch, sx, 4 asz ! dop ea, ['] +! xt, done exit then
  sop fetch, ['] op-add rmw, done ;
: a-sub, getsd
  dop areg? if sop fetch, sx, 4 asz ! dop ea, ['] -! xt, done exit then
  sop fetch, ['] op-sub rmw, done ;
: a-addx, getsd sop fetch, ['] op-addx rmw, done ;
: a-subx, getsd sop fetch, ['] op-subx rmw, done ;
: a-abcd, 1 asz ! getsd sop fetch, ['] op-abcd rmw, done ;
: a-sbcd, 1 asz ! getsd sop fetch, ['] op-sbcd rmw, done ;
: a-cmp, getsd sop fetch,
  dop areg? if sx, 4 asz ! then
  dop fetch, sz, ['] op-cmp xt, done ;
: logic, ( xt -- )
  >r getsd sop fetch, dop ea, dup>r, fetchsz, r> xt,
  sz, ['] flz xt, e-r> storesz, done ;
: a-and, ['] and logic, ;   : a-or, ['] or logic, ;   : a-eor, ['] xor logic, ;
: a-not, dop getop dop ea, dup>r, fetchsz, ['] invert xt,
  sz, ['] flz xt, e-r> storesz, done ;
: a-neg, dop getop dop ea, dup>r, fetchsz, 0 lit, sz, ['] op-sub xt,
  e-r> storesz, done ;
: a-ext, dop getop
  asz @ 2 = if
    dop dcell 3 + lit, ['] c@ xt, ['] sx1 xt, ['] dup xt, ['] fl xt,
    dop dcell 2 + lit, ['] w! xt,
  else
    dop dcell 2 + lit, ['] w@ xt, ['] sx2 xt, ['] dup xt, ['] fl xt,
    dop dcell lit, ['] ! xt,
  then done ;
: a-swap, dop getop dop dcell lit, ['] op-swap xt, done ;
: a-exg, getsd 4 asz ! sop ea, dop ea, ['] op-exg xt, done ;
: a-lea, getsd 4 asz ! sop ea, dop store, done ;
: shift, ( xt -- )
  >r getsd
  sop imm? if sop 8 + @ lit,
  else sop dcell lit, ['] @ xt, 3f lit, ['] and xt, then
  dop ea, dup>r, fetchsz, sz, r> xt, e-r> storesz, done ;
: a-lsl, ['] op-lsl shift, ;   : a-lsr, ['] op-lsr shift, ;
: a-asl, ['] op-lsl shift, ;   : a-asr, ['] op-asr shift, ;
: a-rol, ['] op-rol shift, ;   : a-ror, ['] op-ror shift, ;
variable bit-b  variable bit-l
: bitop, ( xt-byte xt-long -- )
  bit-l ! bit-b ! getsd
  sop imm? if sop 8 + @ lit, else sop dcell lit, ['] @ xt, then
  dop dreg? if dop dcell lit, bit-l @ xt,
  else 1 asz ! dop ea, bit-b @ xt, then done ;
: a-btst, ['] bt-b ['] bt-l bitop, ;   : a-bset, ['] bs-b ['] bs-l bitop, ;
: a-bclr, ['] bc-b ['] bc-l bitop, ;   : a-bchg, ['] bg-b ['] bg-l bitop, ;
: a-mulu, getsd 2 asz ! sop fetch, dop dcell lit, ['] op-mulu xt, done ;
: a-divu, getsd 2 asz ! sop fetch, dop dcell lit, ['] op-divu xt, done ;
: a-set, ( cc ea -- ) dop getop cc, 1 asz ! dop store, done ;
: a-nop, ;

\ movem:  (regs d4 d5 a2 to) sp -) movem,   (regs d4 d5 a2 from) sp )+ movem,
: a-(regs ( -- 0 ) 0 ;
: collect ( 0 r tag ... -- mask )
  0 >r begin ?dup while 1+ ff and 1+ swap lshift r> or >r repeat r> ;
: a-to) ( 0 regs... -- mask 0 ) collect 0 ;
: a-from) ( 0 regs... -- mask 400 ) collect 400 ;
: a-movem, ( mask dir ea -- )
  dop getop
  0= if
    dop @ 5 <> if drop " asm: movem to this mode" warn done exit then
    0 0f do
      dup 1 i lshift and if
        i cells regs + 4 asz @ - + lit, fetchsz,
        dop acell lit, sz, ['] pre xt, storesz,
      then
    -1 +loop
  else
    dop @ 4 <> if drop " asm: movem from this mode" warn done exit then
    10 0 do
      dup 1 i lshift and if
        dop acell lit, sz, ['] post xt, fetchsz, sx,
        i cells regs + lit, ['] ! xt,
      then
    loop
  then drop done ;

\ ------------------------------------------------------ control flow
variable code-entry  variable code-rec0  variable table?
create wstk 20 cells allot  variable #w
: >whiles ( [slot 3]... -- base )
  #w @ >r begin dup 3 = while drop #w @ cells wstk + !  1 #w +! repeat r> ;
: whiles> ( base -- [slot 3]... )
  >r begin #w @ r@ > while -1 #w +!  #w @ cells wstk + @ 3 repeat r> drop ;
: resolve-whiles ( base rec -- )
  >r begin #w @ over > while
    -1 #w +!  r@ #w @ cells wstk + @ !
  repeat drop r> drop ;
: ?tag ( tag wanted -- ) <> if " asm: control structure mismatch" warn then ;
: a-if, ( cc -- slot 2 ) branch, 2 ;
: a-then, ( slot 2 -- ) >whiles >r  2 ?tag fall swap !  r> whiles> ;
: a-else, ( slot 2 -- slot' 2 )
  >whiles >r 2 ?tag
  cur-rec @ 4 + dup slot-goto
  new-rec dup open-block rot !
  2 r> whiles> ;
: a-begin, ( -- rec 1 ) fall 1 ;
: a-until, ( rec 1 [whiles] cc -- )
  >r >whiles r> swap >r
  swap 1 ?tag branch, !
  r> cur-rec @ resolve-whiles ;
: a-again, ( rec 1 [whiles] -- ) 101 a-until, ;
: a-while, ( cc -- slot 3 ) branch, 3 ;
: a-leave, ( -- slot 3 ) 101 a-while, ;
: a--until, ( rec 1 [whiles] r -1 cc -- )
  >r drop >r >whiles r> r> rot >r
  cc, cells regs + lit, ['] dbcc xt,
  1 ?tag fbranch, !
  r> cur-rec @ resolve-whiles ;

\ numbered labels
create lbl-rec 10 cells allot   create lbl-n 10 cells allot
create lbl-pend 10 8 * cells allot
: clr-labels ( -- ) lbl-rec 10 cells erase  lbl-n 10 cells erase ;
: a-:l ( n -- )
  0f and fall over cells lbl-rec + !
  dup cells lbl-n + @ 0 ?do
    cur-rec @ over 8 * i + cells lbl-pend + @ !
  loop cells lbl-n + off  done ;
: lbl-slot! ( slot n -- )              \ point slot at label n, now or later
  0f and dup cells lbl-rec + @ ?dup if nip swap ! exit then
  dup cells lbl-n + @ over 8 * + cells lbl-pend + rot swap !
  cells lbl-n + 1 swap +! ;
: a-bra, ( n | n cc -- )
  dup 10 < if 100 then
  dup 100 = if
    drop cur-rec @ 4 + dup slot-goto swap lbl-slot!
    new-rec open-block done exit then
  cc, cur-rec @ lit, ['] br2 xt, end-block
  cur-rec @ dup 4 + rot lbl-slot!
  new-rec dup rot 8 + ! open-block done ;
: a-bsr, ( n -- )
  new-rec >r r@ lit, ['] vpush xt,
  cur-rec @ 4 + dup slot-goto swap lbl-slot!
  r> open-block done ;
: a-dbra, ( n r -1 cc -- )
  >r drop r> cc, cells regs + lit, ['] dbcc xt,
  cur-rec @ lit, ['] br2 xt, end-block
  cur-rec @ dup 8 + rot lbl-slot!
  new-rec dup rot 4 + ! open-block done ;

: reopen ( -- ) end-block new-rec open-block ;
: a-next, ( -- ) 0 lit, reopen ;
: a-rts, ( -- ) ['] vpop xt, reopen ;
: target, ( -- )                       \ run time: ( -- rec ) from dop
  dop @ 3 = if dop acell lit, ['] @ xt, exit then
  dop @ 9 = if dop 8 + @ lit, exit then
  0 lit, " asm: jump to this mode" warn ;
: a-jmp, dop getop
  dop @ 3 = dop opreg 4 = and if a-next, done exit then
  target, reopen done ;
: a-jsr, dop getop
  dop @ 3 = dop opreg 4 = and if -1 table? ! done exit then   \ nx ) jsr,
  new-rec >r r@ lit, ['] vpush xt, target, end-block r> open-block done ;
: jmpn, ( addr n -- )                  \ "lea return,aN  jmp addr"
  new-rec >r r@ lit, 8 + cells regs + lit, ['] ! xt,
  lit, end-block r> open-block done ;
: a-jmp0, 0 jmpn, ;  : a-jmp1, 1 jmpn, ;  : a-jmp2, 2 jmpn, ;
: a-jmp4, 4 jmpn, ;

\ ------------------------------------------------------- code ... ;c
\ A code word that does not end in  next  ( or a jump, or rts ) runs on
\ into the code word assembled after it, as it did in the Cat's ROM:
\ alit into a@, textify into tscan into aexec.  Its last block returns
\ the contents of a cell that the next code word fills in.
800 cells bigalloc constant fall-cells   variable #fall   variable pend-fall
: fall-cell ( -- addr )
  #fall @ 800 >= abort" asm: out of fall-through cells"
  #fall @ cells fall-cells +  1 #fall +!  0 over ! ;
: asm-on ( -- ) -1 asm? !  clr-labels  0 #w !  4 asz !  0 table? ! ;
: start-code ( -- )
  asm-on new-rec dup code-rec0 !
  pend-fall @ ?dup if over swap !  0 pend-fall ! then
  open-block ;
: x-code ( -- )
  cword 2dup cfind dup if locked? then if 2drop skip-code exit then
  cdefine code-entry !  start-code ;
: x-frag ( -- rec ) 0 code-entry !  start-code  code-rec0 @ ;
: there ( -- addr ) " here" cfind e>val @ @ ;
variable table-addr
: wrap-table ( -- ) table-addr @ lit, ;
: wrap-code ( -- ) code-entry @ trace,  code-rec0 @ lit,  ['] call68 xt, ;
: code-action ( rec xt -- )            \ the last block is built: make the word
  swap !
  code-entry @ 0= if exit then
  table? @ if
    ['] wrap-table build-with code-entry @ bind
    table-addr @ 2 - code-entry @ aux!
  else
    ['] wrap-code build-with code-entry @ bind
    code-rec0 @ code-entry @ aux!
  then ;
: a-;c ( -- )
  there table-addr !  0 asm? !
  want-open @ if                       \ next; : the block just asked for is empty
    want-open off  ['] code-action on-close !  exit then
  table? @ if 0 lit, else fall-cell dup pend-fall ! lit, ['] @ xt, then
  cur-rec @ ['] code-action end-anon ;
: a-next; ( -- ) a-next, a-;c ;
: prim-rec ( xt step-xt -- rec ) new-rec tuck ! tuck 4 + ! ;
: x-tc' ( -- addr )
  cword 2dup cfind dup if e>aux @ then
  ?dup if nip nip exit then
  2dup " <exit>" name= if 2drop 0 ['] exit-step prim-rec exit then
  2dup cfind ?dup if
    dup e>tok @ cells toktab + @ ?dup if   ( addr len entry xt )
      ['] prim-step prim-rec  dup rot aux!  nip nip exit
    then drop
  then
  " tc' of unknown code word: " warn type 0 ;
: x-i' ( -- addr )
  cword 2dup anyfind dup if dup e>kind @ 1 = if e>val @ nip nip exit then then
  drop " i' of unknown int: " warn type 0 ;

' x-code ' no-comp cimm code
' x-frag ' no-comp cimm frag
' x-tc'  ' no-comp cimm tc'
' x-i'   ' no-comp cimm i'
' x-i'   ' no-comp cimm tromaddr'

: r-d0 0 -1 ; : r-d1 1 -1 ; : r-d2 2 -1 ; : r-d3 3 -1 ;
: r-d4 4 -1 ; : r-d5 5 -1 ; : r-d6 6 -1 ; : r-d7 7 -1 ;
: r-a0 0 -2 ; : r-a1 1 -2 ; : r-a2 2 -2 ; : r-a3 3 -2 ;
: r-a4 4 -2 ; : r-a5 5 -2 ; : r-a6 6 -2 ; : r-a7 7 -2 ;
' r-d0 casm d0  ' r-d1 casm d1  ' r-d2 casm d2  ' r-d3 casm d3
' r-d4 casm d4  ' r-d5 casm d5  ' r-d6 casm d6  ' r-d7 casm d7
' r-a0 casm a0  ' r-a1 casm a1  ' r-a2 casm a2  ' r-a3 casm a3
' r-a4 casm a4  ' r-a5 casm a5  ' r-a6 casm a6  ' r-a7 casm a7
' r-a7 casm sp  ' r-a6 casm rp  ' r-a5 casm ip  ' r-a4 casm nx
' r-a3 casm np  ' r-a2 casm vp  ' r-d7 casm bp  ' r-d6 casm iv
' r-d4 casm ct  ' r-d5 casm sa
: m-) ( r -2 -- r -3 ) drop -3 ;      : m-)+ drop -4 ;      : m--) drop -5 ;
: m-)d ( r -2 d -- d r -6 ) nip swap -6 ;
: m-xw)d ( r -2 xr tag d -- x r -7 )
  ff and 8 lshift >r  -2 = if 8 + then r> or  nip swap -7 ;
: m-xl)d m-xw)d rot 10 or -rot ;
: m-#n ( n -- n 4 -8 ) 4 -8 ;
' m-) casm )   ' m-)+ casm )+   ' m--) casm -)   ' m-)d casm )d
' m-xw)d casm xw)d   ' m-xl)d casm xl)d   ' m-#n casm #n
: s-b 1 asz ! ;  : s-w 2 asz ! ;  : s-l 4 asz ! ;
' s-b casm .b   ' s-w casm .w   ' s-l casm .l
: k-tr 100 ; : k-nt 101 ; : k-hi 102 ; : k-ls 103 ; : k-nc 104 ; : k-cs 105 ;
: k-ne 106 ; : k-eq 107 ; : k-nv 108 ; : k-vs 109 ; : k-pl 10a ; : k-mi 10b ;
: k-ge 10c ; : k-lt 10d ; : k-gt 10e ; : k-le 10f ;
' k-tr casm tr  ' k-nt casm nt  ' k-hi casm hi  ' k-ls casm ls
' k-nc casm nc  ' k-cs casm cs  ' k-ne casm ne  ' k-eq casm eq
' k-nv casm nv  ' k-vs casm vs  ' k-pl casm pl  ' k-mi casm mi
' k-ge casm ge  ' k-lt casm lt  ' k-gt casm gt  ' k-le casm le
' a-move, casm move,    ' a-moveq, casm moveq,  ' a-clr, casm clr,
' a-tst, casm tst,      ' a-add, casm add,      ' a-add, casm addq,
' a-add, casm addi,     ' a-add, casm adda,     ' a-sub, casm sub,
' a-sub, casm subq,     ' a-sub, casm subi,     ' a-sub, casm suba,
' a-addx, casm addx,    ' a-subx, casm subx,
' a-abcd, casm abcd,    ' a-sbcd, casm sbcd,
' a-cmp, casm cmp,      ' a-cmp, casm cmpi,     ' a-cmp, casm cmpm,
' a-cmp, casm cmpa,     ' a-and, casm and,      ' a-and, casm andi,
' a-or, casm or,        ' a-or, casm ori,       ' a-eor, casm eor,
' a-eor, casm eori,     ' a-not, casm not,      ' a-neg, casm neg,
' a-ext, casm ext,      ' a-swap, casm swap,    ' a-exg, casm exg,
' a-lea, casm lea,      ' a-lsl, casm lsl,      ' a-lsr, casm lsr,
' a-asl, casm asl,      ' a-asr, casm asr,      ' a-rol, casm rol,
' a-ror, casm ror,      ' a-btst, casm btst,    ' a-bset, casm bset,
' a-bclr, casm bclr,    ' a-bchg, casm bchg,    ' a-mulu, casm mulu,
' a-divu, casm divu,    ' a-set, casm set,      ' a-nop, casm nop,
' a-(regs casm (regs    ' a-to) casm to)        ' a-from) casm from)
' a-movem, casm movem,
' a-if, casm if,        ' a-if, casm lif,       ' a-then, casm then,
' a-else, casm else,    ' a-else, casm lelse,   ' a-begin, casm begin,
' a-until, casm until,  ' a-again, casm again,  ' a-while, casm while,
' a-while, casm lwhile, ' a-leave, casm leave,  ' a-leave, casm lleave,
' a--until, casm -until,
' a-:l casm :l          ' a-bra, casm bra,      ' a-bsr, casm bsr,
' a-dbra, casm dbra,    ' a-next, casm next,    ' a-rts, casm rts,
' a-jmp, casm jmp,      ' a-jsr, casm jsr,
' a-jmp0, casm jmp0,    ' a-jmp1, casm jmp1,    ' a-jmp2, casm jmp2,
' a-jmp4, casm jmp4,
' a-;c casm ;c          ' a-next; casm next;
