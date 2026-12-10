\ thread.fth: the tForth inner interpreter, for token code that exists
\ only at run time (what Calc compiles into the text, and one day code
\ from a Cat disk).  The Cat's source itself is compiled to native
\ definitions by kernel.fth and never comes through here.
\
\ A token is one byte, or two when the first byte is below 20.  ip is
\ kept in the virtual a5, where code words such as alit expect it.
\ A token with no native definition whose table entry points at memory
\ is a definition made at run time: 4ED3 begins a colon definition, and
\ anything else ( 4ED2 create, 4E94 array ) leaves its data address.

regs 34 + constant ip
: ip@+ ( -- b ) ip @ c@  1 ip +! ;
: ipw@+ ( -- w ) ip@+ 8 lshift ip@+ or ;
: sext8 ( b -- n ) dup 80 and if 100 - then ;
: sext16 ( w -- n ) dup 8000 and if 10000 - then ;
: tok@+ ( -- tok ) ip@+ dup 20 < if 8 lshift ip@+ or then ;
: no-token ( tok -- ) dup last-undefined !  undefined  -1 throw ;

\ Code words push and pop the virtual return stack ( checkanswer leaves
\ an address there that  r@  and placeanswer pick up ), so it needs room.
regs 38 + constant rp
create trstk 400 allot
variable rp0   trstk 400 + rp0 !
: rp-reset ( -- ) rp0 @ rp ! ;   rp-reset
variable free-exa                      \ what a recycled token points at
variable r@-tok   -1 r@-tok !          \ set once the Cat's names are known

defer run-thread ( addr -- )
: run-token ( tok -- )
  dup cells toktab + @ ?dup if nip execute exit then
  dup cells ttab + @ dup free-exa @ = if drop 0 then ?dup if
    nip dup w@ 4ed3 = if 2+ run-thread else 2+ then exit
  then no-token ;

\ The tokens that take their operand from the thread.  Branch offsets
\ count from different places, as in the Cat's code for each.
: t-step ( tok -- done? )
  dup 20 = if drop ip@+ sext8 false exit then                    \ blit
  dup 21 = if drop ipw@+ false exit then                         \ wlit
  dup 22 = if drop ipw@+ 10 lshift ipw@+ or false exit then          \ lit
  dup 26 = over 28 = or if drop true exit then                   \ <;> <exit>
  dup 2a = if drop ip @ c@ sext8 ip +! false exit then           \ <bran>
  dup 2b = if drop
    0= if ip @ c@ sext8 else 1 then ip +! false exit then        \ <0bran>
  dup 2c = if drop ipw@+ sext16 ip +! false exit then            \ <branl>
  dup 2d = if drop
    if 2 ip +! else ip@+ 8 lshift ip @ c@ or sext16 ip +! then
    false exit then                                              \ <0branl>
  dup 37 = if drop ip@+ ip @ swap dup ip +! false exit then      \ <">
  dup 23 30 within over 32 36 within or if no-token then  \ loops, locals
  dup r@-tok @ = if drop rp @ @ false exit then                 \ r@
  run-token false ;
\ A code word that jumps to <exit> ends the definition it was called from.
: (run-thread) ( addr -- )
  ip @ >r  ip !
  begin tok@+ 0 exit-seen !  t-step  exit-seen @ or until
  0 exit-seen !  r> ip ! ;
' (run-thread) to run-thread
' run-token to tokexec
