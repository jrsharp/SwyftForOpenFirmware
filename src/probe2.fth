\ Swyft for Open Firmware: how does this firmware let a running word
\ build a definition?   boot hd:,\swyft\probe2.fth
\ Every test prints its letter first and what it wants; "THROW n" means
\ the firmware raised an error and the script carried on.
hex
: pause ( -- ) cr ." -- press a key --" key drop cr ;
: run ( xt -- ) catch ?dup if ."  THROW " . then ;

cr ." A  state seen inside evaluate, at top level (want 0): "
: ta " state @ ." evaluate ;   ' ta run
cr ." B  state seen inside evaluate, while compiling (-1 or 0): "
: st? state @ . ; immediate
: tb " st?" evaluate ; immediate
: tb2 tb ;

cr ." C  :noname exists: "
" :noname" $find if drop ." yes" else 2drop ." no" then
cr ." D  [compile] exists: "
" [compile]" $find if drop ." yes" else 2drop ." no" then
."   postpone: " " postpone" $find if drop ." yes" else 2drop ." no" then
."   compile: " " compile" $find if drop ." yes" else 2drop ." no" then

cr ." E  : called by a word, name taken from an evaluated string (want 7): "
: te : 7 [compile] literal [compile] ; ;
: re " te tex" evaluate " tex ." evaluate ;   ' re run
cr ." F  the same with >r r> through COMPILE (want 5): "
: tf : 5 [compile] literal compile >r compile r> [compile] ; ;
: rf " tf tfx" evaluate " tfx ." evaluate ;   ' rf run
pause
cr ." H  if else then through [compile] (want 1 2): "
: th : [compile] if 1 [compile] literal [compile] else 2 [compile] literal
  [compile] then [compile] ; ;
: rh " th thx" evaluate " -1 thx . 0 thx ." evaluate ;   ' rh run
cr ." I  do leave +loop through [compile] (want 6): "
: ti : 0 [compile] literal 1 [compile] literal 0 [compile] literal [compile] do
  compile 1+ compile dup 6 [compile] literal compile =
  [compile] if [compile] leave [compile] then
  0 [compile] literal [compile] +loop [compile] ; ;
: ri " ti tix" evaluate " tix ." evaluate ;   ' ri run
cr ." J  unloop exit through COMPILE (want 9): "
: tj : 1 [compile] literal 0 [compile] literal [compile] do
  9 [compile] literal compile unloop compile exit
  0 [compile] literal [compile] +loop [compile] ; ;
: rj " tj tjx" evaluate " tjx ." evaluate ;   ' rj run
cr ." K  two definitions built inside one evaluate (want 3 4): "
: tk : 3 [compile] literal [compile] ; ;
: tk2 " tk tkx" evaluate  " tk tky" evaluate ;
: rk " tk tkx  : tkz 4 ;  tkx . tkz ." evaluate ;   ' rk run
pause
cr ." L  :noname called by a word; items it leaves, then result (want 1 7): "
" :noname" $find if drop " : tl depth >r :noname depth r> - . 7 [compile] literal [compile] ; ;" evaluate else 2drop then
: rl " tl execute ." evaluate ;
" tl" $find if drop ['] rl run else 2drop ." skipped" then
cr ." G  the same with >r r> through tick and compile, (want 5): "
: tg : 5 [compile] literal ['] >r compile, ['] r> compile, [compile] ; ;
: rg " tg tgx" evaluate " tgx ." evaluate ;   ' rg run
cr ." M  state after  : name  in its own evaluate (-1 or 0): "
: tm " : tmx" evaluate state @ . ;   ' tm run
cr ." done" cr
