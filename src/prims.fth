\ Swyft for Open Firmware
\ tForth kernel words expressed with Open Firmware words.
hex
' dup cprim dup      ' drop cprim drop    ' swap cprim swap
' over cprim over    ' rot cprim rot      ' ?dup cprim ?dup
' 2dup cprim 2dup    ' 2drop cprim 2drop  ' 2swap cprim 2swap
' nip cprim nip      ' 3dup cprim 3dup
\ ( flush first: an int just named, as in  aintlen r> , must be fetched
\ before the return stack word, not after it )
: c->r flush e->r ;   : c-r> flush e-r> ;   : c-r@ flush e-r@ ;
' noop ' c->r cimm >r    ' noop ' c-r> cimm r>    ' noop ' c-r@ cimm r@
' + cprim +          ' - cprim -          ' negate cprim negate
' abs cprim abs      ' min cprim min      ' max cprim max
' 1+ cprim 1+        ' 1- cprim 1-        ' 2+ cprim 2+
' 2- cprim 2-        ' 2* cprim 2*        ' 2/ cprim 2/
' and cprim and      ' or cprim or        ' xor cprim xor
' invert cprim not
' = cprim =          ' <> cprim <>        ' 0= cprim 0=
' 0< cprim 0<        ' < cprim <          ' > cprim >
' u< cprim u<        ' * cprim *
' c@ cprim c@        ' w@ cprim w@        ' @ cprim @
' c! cprim c!        ' w! cprim w!        ' ! cprim !
' +! cprim +!        ' fill cprim fill    ' noop cprim noop
' tokexec cprim execute

: shl ( x n -- x' ) dup 1f u> if 2drop 0 else lshift then ;
: shr ( x n -- x' ) dup 1f u> if 2drop 0 else rshift then ;
' shl cprim shl      ' shr cprim shr
\ tForth division: ( a b -- rem quot ), and dividing by zero does nothing
: t/mod ( a b -- rem quot ) dup if /mod then ;
: t/ ( a b -- quot ) dup if / then ;
: tmod ( a b -- rem ) dup if mod then ;
' t/mod cprim /mod   ' t/ cprim /         ' tmod cprim mod
: inrange ( n lo hi -- f ) >r over <= swap r> <= and ;
' inrange cprim inrange
: and! ( b addr -- ) tuck c@ and swap c! ;
: or! ( b addr -- ) tuck c@ or swap c! ;
: xor! ( b addr -- ) tuck c@ xor swap c! ;
: not! ( addr -- ) dup c@ invert swap c! ;
' and! cprim and!    ' or! cprim or!      ' xor! cprim xor!
' not! cprim not!
: swab ( x -- x' ) dup ff and 8 lshift over 8 rshift ff and or
  swap ffff0000 and or ;
' swab cprim swab
\ cmove copies upward a byte at a time (and is used to smear memory);
\ move is overlap-safe and ignores counts <= 0
\ (the firmware's own move is only trusted with blocks that do not overlap:
\ overlapping ones are copied a distance-sized piece at a time)
variable mv-d
: move-up ( src dst n -- )             \ dst below src: lowest piece first
  >r 2dup - mv-d ! r>
  begin dup 0> while
    dup mv-d @ min >r
    2 pick 2 pick r@ move
    rot r@ + rot r@ + rot r> -
  repeat 3drop ;
: move-down ( src dst n -- )           \ dst above src: highest piece first
  >r 2dup swap - mv-d ! r>
  begin dup 0> while
    dup mv-d @ min >r
    dup r@ -  3 pick over +  3 pick 2 pick +  r> move  nip
  repeat 3drop ;
: safe-move ( src dst n -- )
  dup 0> 0= if 3drop exit then
  >r 2dup = if r> 3drop exit then
  2dup u> if 2dup - r@ u< if r> move-up exit then
  else 2dup swap - r@ u< if r> move-down exit then then
  r> move ;
: tcmove ( src dst n -- )
  >r 2dup u< if 2dup swap - r@ u< if
    r> 0 ?do over i + c@ over i + c! loop 2drop exit then then
  r> safe-move ;
: tmove ( src dst n -- ) safe-move ;
' tcmove cprim cmove  ' tmove cprim move
: diff? ( a b n -- 0 | b' -1 )
  0 ?do over i + c@ over i + c@ <> if nip i + -1 unloop exit then loop
  2drop 0 ;
: same? ( a b n -- f ) comp 0= ;
' diff? cprim diff?   ' same? cprim same?

\ laying down data at the Cat's  here
: t-allot ( n -- ) cat& here +! ;
: t, ( n -- ) cat here !  4 t-allot ;
: tw, ( w -- ) cat here w!  2 t-allot ;
: tc, ( b -- ) cat here c!  1 t-allot ;
: t-align ( -- ) cat here 1 and t-allot ;
' t-allot cprim allot   ' t, cprim ,   ' tw, cprim w,   ' tc, cprim c,
' t-align cprim align
\ compiling token code at the Cat's  here  ( A1 736, 805 )
: t-compile, ( tok -- ) dup 100 u< if tc, else tw, then ;
: t-literal ( n -- )
  dup 80 + 100 u< if 20 tc, tc, exit then
  dup 10000 u< if 21 tc, tw, exit then  22 tc, t, ;
' t-compile, cprim compile,
' t-literal ' c-literal cimm literal
: k-1 -1 ;  : k0 0 ;  : k1 1 ;
' k-1 cprim -1   ' k0 cprim 0   ' k1 cprim 1
: +table ( tok -- addr ) cells ttab + ;
\ ( the Cat kept 24 bits of the address; here it may be above 16 MB )
: exa ( tok -- addr ) +table @ ;
: t-freetoken ( -- ) true abort" unassigned token" ;
' t-freetoken cprim freetoken
\ stack checks Calc makes: the firmware's stacks are not the Cat's
: t-sp@ ( -- n ) depth 4 * negate ;
: t-rp@ ( -- n ) 7fffffff ;
' t-sp@ cprim sp@   ' noop cprim sp!   ' t-rp@ cprim rp@   ' false cprim ?stack
' +table cprim +table   ' exa cprim exa   ' +table cprim +ttable
