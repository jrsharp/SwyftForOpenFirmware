\ dict.fth: the parts of the Cat's dictionary that Calc uses.
\
\ Calc compiles each calculation into a tForth definition, gives it a
\ token, and (if it has a name) a header in the vocabulary  arithmetic .
\ The Cat kept headers, code and text in one block of RAM and slid them
\ about as each grew.  Here they are separate: code is laid down in an
\ area of its own and only given back when the vocabulary is emptied,
\ and headers live in a table.  The words keep the Cat's stack effects.
hex

\ ---------------------------------------------------------- code space
40000 constant /calc-code
/calc-code bigalloc constant calc-code
: t-needforth ( n -- true | 0 false )
  cat here + calc-code /calc-code + 100 - u< if true else 0 false then ;
' t-needforth cprim needforth
\ The Cat's arithmetic stack grew up towards its return stack, and  a@
\ checks that they have not met; so the virtual return stack must lie
\ above the Cat's RAM.  ( bigalloc hands out rising addresses. )
1000 bigalloc 1000 + rp0 !   rp-reset
' drop cprim <becode>

\ -------------------------------------------------------------- tokens
\ Tokens BAC to FFF are for definitions made at run time.  A token not
\ in use points at freetoken.
: tok# ( "name" -- tok ) tok' state @ if lit, then ; immediate
variable ram-tok
: free! ( -- ) tok# freetoken +table @ free-exa ! ;
: t-recycle ( tok -- ) free-exa @ swap +table ! ;
: t-recycledtoken ( -- tok | -1 )
  ram-tok @ bac ?do i +table @ free-exa @ = if i unloop exit then loop
  ram-tok @ 1000 >= if -1 exit then
  ram-tok @ dup t-recycle  1 ram-tok +! ;
' t-recycle cprim recycle   ' t-recycledtoken cprim recycledtoken

\ ------------------------------------------------------------- headers
\ [ token, 2 bytes ][ 80 + length ][ name ]: where the Cat's code looks
\ into a header ( the length at +2, the name at +3 ) this matches it.
28 constant /hdr   200 constant #hdrs
/hdr #hdrs * bigalloc constant hdrs
: hdr ( i -- a ) /hdr * hdrs + ;
: hdr-free? ( a -- f ) 2+ c@ 0= ;
: hdr-name ( a -- addr len ) dup 3 + swap 2+ c@ 1f and ;
: str= ( a1 l1 a2 l2 -- f ) rot over <> if drop 2drop false exit then comp 0= ;
: arith-find ( str len -- hdr | 0 )
  #hdrs 0 do
    i hdr dup hdr-free? if drop else
      >r 2dup r@ hdr-name str= if 2drop r> unloop exit then r> drop
    then
  loop 2drop 0 ;
: new-hdr ( -- hdr )
  #hdrs 0 do i hdr dup hdr-free? if unloop exit then drop loop
  true abort" out of names" ;
: t-eta ( tok -- hdr -1 | 0 )
  #hdrs 0 do
    i hdr dup hdr-free? 0= if dup w@ 2 pick = if nip -1 unloop exit then then
    drop
  loop drop 0 ;
: t-<behead> ( hdr -- ) 0 swap 2+ c! ;
' t-eta cprim eta   ' t-<behead> cprim <behead>

\ -------------------------------------------------------- vocabularies
\ function  holds the built-in functions, which are defined below under
\ names beginning  f:  ( the Cat's  abs  is not the function  abs ).
1 constant func-va   2 constant arith-va
create fkey 42 allot
: func-find ( str len -- entry | 0 )
  3c min  ascii f fkey c!  ascii : fkey 1+ c!
  tuck fkey 2+ swap move  2+ fkey swap cfind
  dup if dup e>val @ 0= if drop 0 then then ;
: t-vopen ( tok -- va ) tok# function = if func-va else arith-va then ;
: t-<addto> ( tok -- ) dup cat& current !  t-vopen cat& applic ! ;
: t-<find> ( va str len -- addr 0 | addr tok -1 )
  rot func-va = if
    func-find ?dup if dup e>tok @ -1 else 0 0 then exit then
  arith-find ?dup if dup w@ -1 else 0 0 then ;
: t-assign ( voc.addr str len -- )
  rot drop
  2dup arith-find ?dup if w@ cat& lasttok !  2drop exit then
  t-recycledtoken dup -1 = abort" out of tokens"
  dup cat& lasttok !
  new-hdr >r  r@ w!  dup 80 or r@ 2+ c!  r> 3 + swap move ;
: dict-reset ( -- )
  free!  tok# r@ r@-tok !
  hdrs /hdr #hdrs * erase
  bac ram-tok !  calc-code cat& here !
  tok# arithmetic t-<addto> ;
: t-<empty> ( tok -- ) drop dict-reset ;
' t-vopen cprim vopen   ' t-<addto> cprim <addto>   ' t-<find> cprim <find>
' t-assign cprim assign   ' t-<empty> cprim <empty>

\ ----------------------------------------------------------- functions
\ ( A0 918-938 )  Each runs while a calculation is being compiled.
: tc# ( "name" -- ) tok' lit, ['] t-compile, xt, ; immediate
: f-sum tc# r@ tc# <sum> ;
: f-sumdisplay tc# r@ tc# <sumrounded> ;
: f-avg tc# r@ tc# <avg> ;
: f-abs 0 cat numerical tc# aabs ;
: f-int 0 cat numerical tc# aint ;
: f-sqrt 0 cat numerical tc# asqrt ;
: f-use cat get( ascii ) cat getphrase cat interpretphrase ;
: f-usedisplay cat +userounded f-use cat -userounded ;
' f-sum cprim f:sum   ' f-sumdisplay cprim f:sumdisplay
' f-avg cprim f:avg   ' f-avg cprim f:average
' f-abs cprim f:abs   ' f-int cprim f:int   ' f-sqrt cprim f:sqrt
' f-use cprim f:use   ' f-usedisplay cprim f:usedisplay
