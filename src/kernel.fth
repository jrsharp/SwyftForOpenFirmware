\ Swyft for Open Firmware
\ tForth front end: compiles Canon Cat tForth source text into native
\ Open Firmware definitions.  Needs a platform layer (plat-*.fth) for
\ xt,  bigalloc  read-file  srcdev .
hex

\ ---------------------------------------------------------------- arena
variable arena  variable arena-end
: arena-init ( size -- ) dup bigalloc dup arena ! + arena-end ! ;
: aalign ( -- ) arena @ 3 + -4 and arena ! ;
: aallot ( n -- addr )
  arena @ swap over +
  dup arena-end @ u> abort" swyft: arena full"  arena ! ;
180000 arena-init
: /str ( a l n -- a+n l-n ) tuck - >r + r> ;
: name= ( a1 l1 a2 l2 -- f )
  rot over <> if 3drop false exit then comp 0= ;

\ ----------------------------------------------------------- dictionary
\ Cat names live in their own case-sensitive hash table, so they never
\ collide with Open Firmware's words.
\   kind 0: word   val = xt (0 while only forward-referenced)
\                  comp = xt run when met while compiling (0: compile val)
\   kind 1: int    val = address of its cell
\ aux: for code words, the address tc' gives (first block, or table - 2)
400 constant #buckets
create buckets #buckets cells allot   buckets #buckets cells erase
: hash ( addr len -- bucket )
  0 -rot bounds ?do 1f * i c@ + loop  #buckets 1- and cells buckets + ;
: e>kind 4 + ;  : e>val 8 + ;  : e>comp 0c + ;  : e>tok 10 + ;
: e>flags 14 + ;  : e>aux 18 + ;  : e>alt 1c + ;  : e>name 20 + ;
: e.name ( e -- ) e>name count type ;
: cfind ( addr len -- entry | 0 )
  2dup hash @
  begin dup while
    >r 2dup r@ e>name count name= if 2drop r> exit then r> @
  repeat nip nip ;
: cnew ( addr len kind -- entry )
  >r aalign 20 aallot >r
  2dup hash dup @ r@ ! r@ swap !
  r> r> over e>kind !
  0 over e>val !  0 over e>comp !  0 over e>tok !  0 over e>flags !  0 over e>aux !
  0 over e>alt !
  >r dup 1+ aallot 2dup c! 1+ swap move r> ;

\ Tokens: tForth passes 16-bit tokens, not addresses, to  execute  and
\ stores them in tables.  Every word gets one; forward references are
\ compiled as calls through the token table.
\
\ A word the Cat's source preassigns ( token 20 blit , assigntokens )
\ has the Cat's own number, so that compiled token code means here what
\ it meant on the Cat.  Any other word, and any word met before its
\ preassignment, gets a number from 1000 up (where the Cat kept its ints:
\ a two-byte token must begin with a byte below 20); a word given its Cat number
\ later keeps the first one as an alias ( e>alt ).
2000 constant #toks
\ ( big tables are kept out of the firmware's dictionary, which is small )
#toks cells bigalloc constant toktab
#toks cells bigalloc constant tokent
variable ntok  1000 ntok !              \ next number of our own
variable cat-tok                       \ next number the Cat would assign
\ Some code words look their data up in the Cat's token table (4 bytes a
\ token, in one 64K block); keep one for them.
#toks 4 * 10000 + bigalloc ffff + -10000 and constant ttab
: aux! ( addr entry -- )
  2dup e>aux !  2dup e>tok @ cells ttab + !
  e>alt @ ?dup if cells ttab + ! else drop then ;
: newtok ( entry -- )
  ntok @ dup #toks >= abort" swyft: out of tokens"
  2dup swap e>tok !  cells tokent + !  1 ntok +! ;
variable last-undefined                \ the token of the last word not found
: say-undefined ( tok -- )
  cr ." swyft: undefined word "
  dup 0 #toks within if cells tokent + @ ?dup if e.name then else . then cr ;
defer undefined ( tok -- )   ' say-undefined to undefined
: tok>xt ( tok -- xt )
  dup cells toktab + @ ?dup if nip exit then
  dup last-undefined !  undefined  -1 throw ;
: (tokexec) ( tok -- ) tok>xt execute ;
defer tokexec ( tok -- )   ' (tokexec) to tokexec     \ thread.fth extends it
: cdefine ( addr len -- entry )     \ find or make a word entry
  2dup cfind dup if dup e>kind @ 0= if nip nip exit then then drop
  0 cnew dup newtok ;
: bind ( xt entry -- )
  2dup e>val !  2dup e>tok @ cells toktab + !
  e>alt @ ?dup if cells toktab + ! else drop then ;
: retok ( n entry -- )                \ give a word its Cat number
  2dup e>tok @ = if 2drop exit then
  dup e>tok @ over e>alt !
  2dup e>tok !
  2dup swap cells tokent + !
  dup e>alt @ cells toktab + @ 2 pick cells toktab + !
  e>alt @ cells ttab + @ swap cells ttab + ! ;
: locked? ( entry -- f ) e>flags @ 1 and 0<> ;
: .unresolved ( -- )
  #toks 1 ?do
    i cells toktab + @ 0= if
      i cells tokent + @ ?dup if
        dup e>flags @ 2 and over e>tok @ i = and if e.name space else drop then
      then
    then
  loop ;

\ Looking through the Cat's dictionary, as  words  and  sifting  look
\ through the firmware's:  cwords  lists every name in it, and
\ csifting TEXT  those with TEXT in them, in capitals or not.  An int is
\ shown with its value after it.  (In no order: it is a hash table.)
: each-entry ( xt -- )                 \ xt ( entry -- )
  #buckets 0 do
    buckets i cells + @  begin dup while 2dup swap execute  @ repeat drop
  loop drop ;
: there? ( entry -- f ) dup e>kind @ if drop true else e>val @ 0<> then ;
: .entry ( entry -- )
  dup there? 0= if drop exit then
  dup e.name  dup e>kind @ if ." (" dup e>val @ @ (.) type ." )" then
  drop 2 spaces ;
: cwords ( -- ) ['] .entry each-entry ;
variable sift-a   variable sift-l
: lc ( c -- c' ) dup ascii A ascii Z between if 20 or then ;
: at? ( addr -- f )                    \ is the text sought here?
  sift-l @ 0 ?do
    dup i + c@ lc  sift-a @ i + c@ lc <> if drop false unloop exit then
  loop drop true ;
: sifted? ( addr len -- f )
  sift-l @ - dup 0< if 2drop false exit then
  1+ 0 do dup i + at? if drop true unloop exit then loop drop false ;
: ?.entry ( entry -- ) dup e>name count sifted? if .entry else drop then ;
: csifting ( "text" -- )
  parse-word sift-l ! sift-a !  ['] ?.entry each-entry ;

\ ints: tForth's global variables (one cell each)
: newint ( n addr len -- )
  2dup cfind dup if dup e>kind @ 1 = if
    nip nip dup locked? if 2drop else e>val @ ! then exit then then drop
  1 cnew >r  aalign 4 aallot  tuck !  r> e>val ! ;

\ ---------------------------------------------------------------- source
variable src  variable src-end  variable >src
variable file-end
variable ln#  variable ln-pos           \ cached line number of ln-pos
create src-name 40 allot
: more? ( -- f ) >src @ src-end @ u< ;
: white? ( c -- f ) 21 u< ;
: cword ( -- addr len )                 \ next blank-delimited word; len 0 = end
  begin more? if >src @ c@ white? else false then while 1 >src +! repeat
  >src @
  begin more? if >src @ c@ white? 0= else false then while 1 >src +! repeat
  >src @ over - ;
: scan-to ( c -- addr len )            \ text after one blank up to char c
  more? if 1 >src +! then  >src @ swap
  begin more? if dup >src @ c@ <> else false then while 1 >src +! repeat
  drop >src @ over -  more? if 1 >src +! then ;
: line>pos ( n -- addr )               \ address of the start of line n (1-based)
  dup ln# @ < if 1 ln# !  src @ ln-pos ! then
  ln-pos @
  begin over ln# @ > over file-end @ u< and while
    dup c@ 0a = if 1 ln# +! then 1+
  repeat dup ln-pos ! nip ;
: pos>line ( addr -- n )
  1 swap src @ ?do i c@ 0a = if 1+ then loop ;
: .where ( -- ) src-name count type ." :" >src @ pos>line decimal . hex ;

\ --------------------------------------------------------------- numbers
variable cbase  10 cbase !
: digit? ( c -- n true | false )
  dup ascii 0 ascii 9 between if ascii 0 - else
  dup ascii a ascii z between if ascii a - 0a + else
  dup ascii A ascii Z between if ascii A - 0a + else
  drop false exit then then then
  dup cbase @ < if true else drop false then ;
: cnumber ( addr len -- n true | false )
  dup 0= if 2drop false exit then
  over c@ ascii - = dup >r if 1 /str then
  dup 0= if 2drop r> drop false exit then
  0 -rot bounds do
    i c@ digit? 0= if drop unloop r> drop false exit then
    swap cbase @ * +
  loop r> if negate then true ;

\ ------------------------------------------------------- compiler state
variable cstate            \ 0 executing, -1 compiling a colon definition
variable iv                \ cell of the last int fetched while executing
variable pend              \ compiling: int cell fetched but not yet emitted
variable pend-loc          \ compiling: local slot+1 not yet emitted
variable last-int          \ compiling: cell of the int emitted most recently
variable last-age          \ words compiled since then
variable cur-entry
variable frame-size        \ number of locals of the current definition
variable #locals
create lnames 20 2* cells allot
variable #loops            \ open loops of the current definition
create lpstk 40 allot      \ 1 do  2 begin  3 begin compiled as a do loop
variable #warn

\ run-time support for locals: frames on a software stack
create lstack 2000 allot   variable lp
\ ... and for do loops.  A Cat do loop keeps its index and limit on a
\ software stack and follows tForth's rules exactly (a +loop that counts
\ down includes its limit); the firmware's own do ... loop is used only
\ as something to  leave .
create dstack 800 allot   variable dp
: lreset ( -- ) lstack 2000 + lp !  dstack 800 + dp ! ;  lreset
: (do) ( limit start -- ) -8 dp +!  dp @ tuck !  4 + ! ;
: (i) ( -- n ) dp @ @ ;
: (undo) ( -- ) 8 dp +! ;
: (loop) ( -- done? ) dp @ dup @ 1+ dup rot !  dp @ 4 + @ = ;
: (+loop) ( n -- done? )
  dp @ dup @ over 4 + @ -  rot
  2dup + >r
  dup 0< if negate u< else drop r@ u> then
  r> rot dup 4 + @ rot + swap ! ;
: lframe ( n -- ) cells negate lp +! ;
: lunframe ( n -- ) cells lp +! ;
: loc& ( k -- addr ) cells lp @ + ;
: loc@ ( k -- n ) cells lp @ + @ ;
: loc! ( n k -- ) cells lp @ + ! ;
: loc+! ( n k -- ) cells lp @ + +! ;

\ Words with compile-time behaviour are compiled with the standard
\ [compile] (immediate words) and  compile  (>r r> r@ exit unloop);
\ ordinary words are compiled from their execution tokens with  xt, .
: lit, ( n -- ) [compile] literal ;
: e-if [compile] if ;          : e-else [compile] else ;
: e-then [compile] then ;      : e-begin [compile] begin ;
: e-while [compile] while ;    : e-repeat [compile] repeat ;
: e-until [compile] until ;    : e-again [compile] again ;
: e-do [compile] do ;          : e-+loop [compile] +loop ;
: e-leave [compile] leave ;    : e-exit compile exit ;
: e-unloop compile unloop ;    : e->r compile >r ;
: e-r> compile r> ;            : e-r@ compile r@ ;
: flush ( -- )
  pend @ ?dup if dup last-int ! 0 last-age ! lit, ['] @ xt, 0 pend ! then
  pend-loc @ ?dup if 1- lit, ['] loc@ xt, 0 pend-loc ! then ;
: lfind ( addr len -- slot true | addr len false )
  #locals @ begin dup while 1-
    >r 2dup r@ 2* cells lnames + 2@ name= if 2drop r> true exit then r>
  repeat ;
: warn ( addr len -- ) cr ." swyft: " .where type space 1 #warn +! ;

\ Three name spaces share the table.  Target words and ints are stored
\ under their own names.  The constants of the target compiler ("host"
\ integers: I/O addresses, structure offsets, the RAM map) are stored
\ under 02+name and assembler words under 01+name.  As in the original
\ build, host names win while interpreting (top level, code words,
\ [ ... ]) and target names win inside colon definitions.
variable asm?                          \ assembling a code word
create akey 42 allot   create hkey 42 allot
: >akey ( addr len -- addr2 len2 )
  3e min  1 akey c!  tuck akey 1+ swap move  1+ akey swap ;
: >hkey ( addr len -- addr2 len2 )
  3e min  2 hkey c!  tuck hkey 1+ swap move  1+ hkey swap ;
: hfind ( addr len -- entry | 0 ) >hkey cfind ;
: anyfind ( addr len -- entry | 0 ) 2dup cfind ?dup if nip nip else hfind then ;
: newhint ( n addr len -- ) >hkey newint ;
: comp-entry ( entry -- )
  dup e>kind @ 1 = if flush e>val @ pend ! exit then
  dup e>comp @ ?dup if nip execute exit then
  flush dup e>val @ ?dup if nip xt, exit then
  dup e>flags @ 2 or over e>flags !       \ note the forward reference
  e>tok @ lit, ['] tokexec xt, ;
: compile-token ( addr len -- )
  1 last-age +!
  lfind if flush 1+ pend-loc ! exit then
  2dup cfind ?dup if nip nip comp-entry exit then
  2dup hfind ?dup if nip nip comp-entry exit then
  2dup cnumber if nip nip flush lit, exit then
  cdefine comp-entry ;                 \ forward reference
: interp-entry ( entry -- )
  dup e>kind @ 1 = if e>val @ dup iv ! @ exit then
  dup e>val @ ?dup if nip execute exit then
  " undefined (top level): " warn e.name ;
: interpret-token ( addr len -- )
  asm? @ if 2dup >akey cfind ?dup if nip nip interp-entry exit then then
  2dup hfind ?dup if nip nip interp-entry exit then
  2dup cfind ?dup if nip nip interp-entry exit then
  2dup cnumber if nip nip exit then
  " unknown (top level): " warn type ;
: next-token ( -- more? )
  cword dup 0= if 2drop false exit then
  cstate @ if compile-token else interpret-token then true ;

\ ------------------------------------------------ building definitions
\ A firmware definition cannot be left open across calls of  evaluate
\ (Apple's Open Firmware drops out of compile state when evaluate
\ returns), and there is no standard way to start one without a name in
\ the input.  So every definition is built inside one  evaluate  of the
\ text "(run-def) (n)":  (run-def)  calls  :  itself, which takes the
\ name (n) from that text, then goes on processing Cat source until
\ whoever asked for the definition says it is finished.
\   begin-anon ( prologue-xt | 0 -- )  ask for a definition to be opened;
\                                     it opens when the current handler returns
\   end-anon ( arg action-xt -- )     finish it; afterwards  action  is run
\                                     with ( arg xt-of-the-definition )
\   build-with ( emitter-xt -- xt )   build one whose body  emitter  compiles
\ Anything the Cat source left on the data stack is put aside while the
\ firmware's  :  and  ;  run, in case they check the stack.
variable def-open  variable want-open  variable prologue
variable on-close  variable close-arg  variable def-depth
create stash 40 cells allot   variable #stash
: stash-items ( ... -- )
  begin depth def-depth @ > while #stash @ cells stash + !  1 #stash +! repeat ;
: unstash ( -- ... )
  begin #stash @ while -1 #stash +!  #stash @ cells stash + @ repeat ;
: begin-anon ( prologue-xt -- ) prologue !  want-open on ;
: end-anon ( arg action-xt -- ) on-close !  close-arg !  def-open off ;
: (run-def) ( "name" -- )
  :  depth def-depth !  unstash
  def-open on  prologue @ ?dup if execute then
  begin def-open @ while next-token 0= if def-open off then repeat
  stash-items  [compile] ; ;
\ each definition gets a name of its own, (0) (1) (2) ..., so that the
\ firmware has nothing to say about redefinitions
create ev-buf 20 allot   variable ev-len   variable anon#
: ev+ ( addr len -- ) tuck ev-buf ev-len @ + swap move  ev-len +! ;
: hex-digit ( n -- c ) 0f and dup 9 > if 57 + else 30 + then ;
: ev-name ( -- )                        \ append "(n)"
  " (" ev+
  0 1c do anon# @ i rshift hex-digit ev-buf ev-len @ + c!  1 ev-len +! -4 +loop
  " )" ev+ ;
: run-as ( addr len -- )                \ evaluate "<word> (n)"
  1 anon# +!  0 ev-len !  ev+  "  " ev+  ev-name  ev-buf ev-len @ evaluate ;
: anon-xt ( -- xt )
  0 ev-len !  ev-name  ev-buf ev-len @ $find
  0= abort" swyft: a definition was not built" ;
: open-def ( -- )
  want-open off  " (run-def)" run-as
  close-arg @ anon-xt on-close @ execute ;
variable emitter
: (run-emit) ( "name" -- ) :  emitter @ execute  [compile] ; ;
: build-with ( emitter-xt -- xt ) emitter !  " (run-emit)" run-as  anon-xt ;
: crun ( -- )                          \ process source up to src-end
  begin
    want-open @ if open-def true else unstash next-token then
  0= until ;

\ ------------------------------------------------------ skipping source
: tok= ( addr len addr2 len2 -- addr len f ) 2over name= ;
: quote-word? ( addr len -- addr len f )   \ one of  "  ."  abort"
  2dup + 1- c@ ascii " <> if false exit then
  dup 1 = if true exit then
  dup 2 = if over c@ ascii . = exit then
  dup 6 = if over " abort" drop 5 comp 0= exit then false ;
: skip-special ( addr len -- )         \ skip text owned by the word just read
  " (" tok= if 2drop ascii ) scan-to 2drop exit then
  " ~" tok= if 2drop ascii } scan-to 2drop exit then
  " {" tok= if 2drop ascii } scan-to 2drop exit then
  quote-word? if 2drop ascii " scan-to 2drop exit then
  " ascii" tok= >r " [']" tok= r> or >r " local" tok= r> or
  >r " [compile]" tok= r> or if cword 2drop then
  2drop ;
create terms 4 cells allot
: skip-until ( addr1 len1 addr2 len2 -- )   \ skip to either terminator
  terms 2!  terms 2 cells + 2!
  begin cword dup while
    2dup terms 2@ name= >r  2dup terms 2 cells + 2@ name= r> or
    if 2drop exit then
    skip-special
  repeat 2drop ;
: skip-colon ( -- ) " ;" 2dup skip-until ;
: skip-code ( -- ) " ;c" " next;" skip-until ;
: count-locals ( -- n )                \ look ahead to the closing ;
  >src @ 0
  begin cword dup while
    " ;" tok= if 2drop swap >src ! exit then
    " local" tok= if rot 1+ -rot then
    skip-special
  repeat 2drop swap >src ! ;

\ ------------------------------------------------- registering OF words
: cprim ( xt "name" -- )               \ Cat word implemented by an OF word
  parse-word cdefine tuck bind  1 swap e>flags ! ;
: cimm ( xt-exec xt-comp "name" -- )   \ word with its own compile action
  parse-word cdefine >r  r@ e>comp !  r@ bind  1 r> e>flags ! ;
: cint ( n "name" -- ) parse-word newhint ;      \ host integer
: ctint ( n "name" -- ) parse-word newint ;      \ target int
: cint-at ( addr "name" -- ) parse-word 1 cnew e>val ! ;
: h' ( "name" -- n ) parse-word hfind e>val @ @ ;
: casm ( xt "name" -- ) parse-word >akey cdefine bind ;
: c' ( "name" -- xt ) parse-word cdefine e>tok @ tok>xt ;
: c& ( "name" -- addr ) parse-word anyfind e>val @ ;
\ cat name : run (or, inside a definition, compile) a Cat word or int
: cat ( "name" -- )
  parse-word 2dup anyfind ?dup 0= if type ."  ?" abort then nip nip
  dup e>kind @ 1 = if
    e>val @ state @ if lit, ['] @ xt, else @ then exit then
  dup e>val @ ?dup if nip else e>tok @ state @ if
    lit, ['] tokexec xt, exit then tok>xt then
  state @ if xt, else execute then ; immediate
: cat& ( "name" -- )
  parse-word anyfind e>val @ state @ if lit, then ; immediate

\ --------------------------------------------------- colon definitions
\ debugging aid: with  tracing? on  while compiling, every Cat word
\ reports itself on the console when it runs and  trace  is on
variable tracing?  variable trace
: trace-enter ( entry -- ) trace @ if e.name space else drop then ;
: trace, ( entry -- ) tracing? @ if lit, ['] trace-enter xt, else drop then ;
: def-prologue ( -- )
  cur-entry @ trace,  frame-size @ ?dup if lit, ['] lframe xt, then ;
: bind-action ( entry xt -- ) swap bind ;
: c: ( -- )
  cword 2dup cfind dup if locked? then if 2drop skip-colon exit then
  count-locals frame-size !
  cdefine cur-entry !
  0 #locals !  0 #loops !  0 pend !  0 pend-loc !  0 last-int !
  ['] def-prologue begin-anon  -1 cstate ! ;
: unframe, ( -- ) frame-size @ ?dup if lit, ['] lunframe xt, then ;
: c; ( -- ) flush unframe,  0 cstate !  cur-entry @ ['] bind-action end-anon ;
: c-local ( -- )
  cword #locals @ 2* cells lnames + 2!  1 #locals +! ;

\ to +to on off addr : written after the int or local they act on
: x-to ( n x -- ) drop iv @ ! ;
: x-+to ( n x -- ) drop iv @ +! ;
: x-on ( x -- ) drop iv @ on ;
: x-off ( x -- ) drop iv @ off ;
: x-addr ( x -- addr ) drop iv @ ;
: loc, ( -- ) pend-loc @ 1- lit, 0 pend-loc ! ;
: int, ( -- ) pend @ lit, 0 pend ! ;
\ "forceop dup off": the int was fetched a word or two ago; tForth still
\ knows which one it was (register iv), and so do we.
: stale-int? ( -- f ) flush last-int @ 0<> last-age @ 3 < and ;
: no-int ( -- ) " to/+to/on/off/addr without an int" warn ;
: old-int, ( -- ) ['] drop xt, last-int @ lit, ;
: c-to ( -- )
  pend @ if int, ['] ! xt, exit then
  pend-loc @ if loc, ['] loc! xt, exit then
  stale-int? if old-int, ['] ! xt, exit then no-int ;
: c-+to ( -- )
  pend @ if int, ['] +! xt, exit then
  pend-loc @ if loc, ['] loc+! xt, exit then
  stale-int? if old-int, ['] +! xt, exit then no-int ;
: c-on ( -- )
  pend @ if int, ['] on xt, exit then
  pend-loc @ if loc, ['] loc& xt, ['] on xt, exit then
  stale-int? if old-int, ['] on xt, exit then no-int ;
: c-off ( -- )
  pend @ if int, ['] off xt, exit then
  pend-loc @ if loc, ['] loc& xt, ['] off xt, exit then
  stale-int? if old-int, ['] off xt, exit then no-int ;
: c-addr ( -- )
  pend @ if int, exit then
  pend-loc @ if loc, ['] loc& xt, exit then
  stale-int? if old-int, exit then no-int ;

\ ------------------------------------------------------ control flow
\ tForth allows  leave  and several  while s in a  begin  loop, and  leave
\ and  while  in a  do  loop, and has no  repeat .  Every do loop, and
\ every begin loop that needs it, is compiled as  1 0 do ... 0 +loop
\ (which never ends by itself) so that the firmware's  leave  does the
\ work; the Cat's own loop counting is done by (do) (loop) (+loop) (i).
: push-loop ( type -- ) #loops @ lpstk + c!  1 #loops +! ;
: top-loop ( -- type )
  #loops @ 0= if " loop word outside a loop" warn 0 exit then
  #loops @ 1- lpstk + c@ ;
: pop-loop ( -- ) -1 #loops +! ;
variable sc-depth  variable sc-if  variable sc-hard
: scan-begin ( -- hard? )              \ look ahead at this begin loop
  >src @  0 sc-depth !  0 sc-if !  0 sc-hard !  0 ( whiles )
  begin cword dup while
    " begin" tok= >r " do" tok= r> or if 1 sc-depth +! then
    " if" tok= if 1 sc-if +! then
    " then" tok= if -1 sc-if +! then
    sc-depth @ 0= if
      " leave" tok= if -1 sc-hard ! then
      " while" tok= if rot 1+ -rot  sc-if @ if -1 sc-hard ! then then
      " until" tok= if 2 pick if -1 sc-hard ! then then
      " again" tok= >r " until" tok= r> or if
        2drop 1 > sc-hard @ or swap >src ! exit then
    else
      " again" tok= >r " until" tok= r> or
      >r " loop" tok= r> or >r " +loop" tok= r> or if -1 sc-depth +! then
    then
    skip-special
  repeat 2drop drop >src ! true ;
: c-if ( -- ) flush e-if ;
: c-else ( -- ) flush e-else ;
: c-then ( -- ) flush e-then ;
: c-begin ( -- )
  flush scan-begin if
    3 push-loop  1 lit, 0 lit, e-do
  else 2 push-loop e-begin then ;
: leave-if0, ( -- )
  ['] 0= xt, e-if e-leave e-then ;
: c-while ( -- )
  flush top-loop 2 = if
    82 #loops @ 1- lpstk + c!  e-while
  else leave-if0, then ;
: c-leave ( -- ) flush e-leave ;
: c-again ( -- )
  flush top-loop pop-loop
  dup 2 = if drop e-again exit then
  dup 82 = if drop e-repeat exit then
  drop 0 lit, e-+loop ;
: c-until ( -- )
  flush top-loop pop-loop
  2 = if e-until exit then
  e-if e-leave e-then
  0 lit, e-+loop ;
: c-do ( -- )
  flush ['] (do) xt,  1 push-loop  1 lit, 0 lit, e-do ;
: end-do, ( -- )
  e-if e-leave e-then
  0 lit, e-+loop  ['] (undo) xt,  pop-loop ;
: c-loop ( -- ) flush ['] (loop) xt, end-do, ;
: c-+loop ( -- ) flush ['] (+loop) xt, end-do, ;
: c-i ( -- ) flush ['] (i) xt, ;
: c-exit ( -- )
  flush
  #loops @ 0 ?do
    i lpstk + c@ 7f and
    dup 2 <> if e-unloop then
    1 = if ['] (undo) xt, then
  loop
  unframe, e-exit ;

\ --------------------------------------------------- strings, literals
: keep-string ( addr len -- addr' len ) dup aallot >r tuck r@ swap move r> swap ;
: x-" ( -- addr len ) ascii " scan-to ;
: c-" ( -- ) flush x-" keep-string swap lit, lit, ;
: x-( ( -- ) ascii ) scan-to 2drop ;
: x-ascii ( -- c ) cword drop c@ ;
: c-ascii ( -- ) flush x-ascii lit, ;
: x-[ ( -- ) flush 0 cstate ! ;
: x-] ( -- ) -1 cstate ! ;
: c-literal ( n -- ) flush lit, ;
: x-' ( -- tok ) cword cdefine e>tok @ ;
: c-['] ( -- ) flush x-' lit, ;
\ compile X : at run time, add X's token to the definition being built.
\ ( The Cat's  compile  read the token out of its caller's thread. )
: c-compile ( -- )
  flush cword cdefine e>tok @ lit,  " compile," cdefine comp-entry ;
\ [compile] X : X's run-time action, even if X also acts at compile time
: c-[compile] ( -- )
  flush cword cdefine
  dup e>val @ ?dup if nip xt, exit then
  dup e>flags @ 2 or over e>flags !  e>tok @ lit, ['] tokexec xt, ;
: x-hex ( -- ) 10 cbase ! ;
: x-decimal ( -- ) 0a cbase ! ;
\ inside a definition hex and decimal set the Cat's run-time base
: base, ( n -- )
  flush " base" cfind ?dup if swap lit, e>val @ lit, ['] ! xt, else drop then ;
: c-hex ( -- ) 10 base, ;
: c-decimal ( -- ) 0a base, ;
: x-;s ( -- )                          \ skip to the next form feed
  begin more? if >src @ c@ 0c <> else false then while 1 >src +! repeat ;
: x-integer ( n -- ) cword newhint ;
: x-int ( n -- ) cword newint ;
: x-0int ( -- )                        \ an existing int keeps its value
  cword 2dup cfind dup if e>kind @ 1 = then if 2drop exit then
  0 -rot newint ;
: no-comp ( -- ) " not allowed inside a definition" warn ;

' c:        ' no-comp   cimm :
' noop      ' c;        cimm ;
' noop      ' c-local   cimm local
' x-to      ' c-to      cimm to
' x-+to     ' c-+to     cimm +to
' x-on      ' c-on      cimm on
' x-off     ' c-off     cimm off
' x-addr    ' c-addr    cimm addr
' noop      ' c-if      cimm if
' noop      ' c-else    cimm else
' noop      ' c-then    cimm then
' noop      ' c-begin   cimm begin
' noop      ' c-while   cimm while
' noop      ' c-leave   cimm leave
' noop      ' c-again   cimm again
' noop      ' c-until   cimm until
' noop      ' c-do      cimm do
' noop      ' c-loop    cimm loop
' noop      ' c-+loop   cimm +loop
' noop      ' c-i       cimm i
' noop      ' c-exit    cimm exit
' x-"       ' c-"       cimm "
' x-(       ' x-(       cimm (
' x-ascii   ' c-ascii   cimm ascii
' x-[       ' x-[       cimm [
' x-]       ' x-]       cimm ]
' noop      ' c-literal cimm literal
' noop      ' c-compile cimm compile
' x-'       ' c-[']     cimm [']
' x-'       ' c-[']     cimm '
' x-'       ' c-[']     cimm t'
' x-hex     ' c-hex     cimm hex
' x-decimal ' c-decimal cimm decimal
' x-;s      ' x-;s      cimm ;s
' x-integer ' no-comp   cimm integer
' x-int     ' no-comp   cimm int
' x-0int    ' no-comp   cimm 0int
' noop      ' noop      cimm immediate
' noop      ' noop      cimm ***

\ ----------------------------------------------------- source files
create ld-name 80 allot
: place-str ( addr len buf -- ) 2dup c! 1+ swap move ;
: append-str ( addr len buf -- )
  >r tuck r@ count + swap move  r@ c@ + r> c! ;
: cat-file ( name len -- )             \ make NAME the current source file
  cr ." swyft: compiling from " 2dup type space
  2dup src-name place-str
  srcdev ld-name place-str  ld-name append-str
  ld-name count read-file  over src ! + dup src-end ! file-end !
  src @ >src !  1 ln# !  src @ ln-pos ! ;
\ A range that cuts a definition in two runs the stray half as it is
\ read, which takes values off the firmware's stack that are not there.
\ Apple's firmware lets that pass and the stack stays wrong from then
\ on, so the depth is checked.
: cat-lines ( first last -- )          \ compile lines first..last
  ." ."
  2dup swap line>pos >src !  1+ line>pos src-end !
  depth >r  crun  file-end @ src-end !
  depth r> <> if
    cr ." swyft: the stack changed while compiling lines "
    swap decimal . ." to " . hex  -1 abort" swyft: stopped"
  then 2drop ;
: cat-all ( -- ) src @ >src !  crun ;

\ interpret-time  if ... then  (used for build-time checks in the source)
: x-if ( flag -- )
  if exit then
  begin cword dup while " then" tok= if 2drop exit then skip-special repeat
  2drop ;
' x-if ' c-if cimm if
\ vocabularies are not modelled: every Cat word lives in one name space
: x-vocabulary ( -- ) cword cdefine ['] noop swap bind ;
: x-skipword ( -- ) cword 2drop ;
' x-vocabulary ' no-comp cimm vocabulary
' x-vocabulary ' no-comp cimm tvocabulary
' x-skipword ' no-comp cimm addto
' x-skipword ' no-comp cimm taddto
' x-skipword ' no-comp cimm deactivate
' x-skipword ' no-comp cimm tdeactivate
' x-skipword ' no-comp cimm tactivate
' x-skipword ' c-[compile] cimm [compile]
\ a locked int keeps the value the port gave it
: cconst ( n "name" -- )
  parse-word >hkey 2dup >r >r newint  r> r> cfind 1 swap e>flags ! ;

\ ." and abort"
defer cat-abort" ( flag addr len -- )
: plain-abort" ( flag addr len -- ) rot if cr type cr abort then 2drop ;
' plain-abort" to cat-abort"
: x-." ( -- ) x-" type ;
: c-." ( -- ) c-" " type" cdefine comp-entry ;
: x-abort" ( flag -- ) x-" cat-abort" ;
: c-abort" ( -- ) c-" ['] cat-abort" xt, ;
' x-." ' c-." cimm ."
' x-abort" ' c-abort" cimm abort"

\ the Cat's dictionary pointer: data laid down by  ,  w,  c,  allot
80000 bigalloc ctint here

\ token pre-assignment: the original build names every target word
\ before any is defined, which is what makes forward references work.
: x-token ( -- )                       \ token NN name
  cword cnumber 0= if cword 2drop exit then
  dup 1+ cat-tok !  cword cdefine retok ;
: x-assigntokens ( -- )
  begin cword dup while
    2dup cdefine cat-tok @ swap retok  1 cat-tok +!
    " thelastword" tok= if 2drop exit then 2drop
  repeat 2drop ;
' x-token ' no-comp cimm token
' x-assigntokens ' no-comp cimm assigntokens
\ hc name : value of a host integer, as a literal inside a definition
: hc ( "name" -- n )
  parse-word 2dup hfind ?dup 0= if type ."  ? (host)" abort then nip nip
  e>val @ @ state @ if lit, then ; immediate
: tok' ( "name" -- token ) parse-word cdefine e>tok @ ;
