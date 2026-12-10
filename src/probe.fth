\ Swyft for Open Firmware: what does this firmware provide?
\ At the ok prompt:   boot hd:,\swyft\probe.fth   (or load it and
\ evaluate it); copy down what it prints.  Each test announces itself
\ first, so if one stops the script the last line says which.
hex
: pause ( -- ) cr ." -- press a key --" key drop cr ;
: have? ( "name" -- ) parse-word 2dup type $find if drop ."  yes  " else 2drop ."  NO  " then ;
cr ." words: "
have? :noname  have? compile,  have? unloop  have? $find  have? parse-word
have? get-msecs  have? alloc-mem  have? >>a  have? u/mod  have? between
have? within  have? 3drop  have? 3dup  have? comp  have? defer  have? catch
have? ihandle>phandle  have? $call-method  have? bounds  have? lshift
pause
cr ." here: " here u.
: t0 ( -- addr ) 1000000 alloc-mem ;
cr ." alloc-mem of 1000000: " ' t0 catch if ." refused" else dup u. 1000000 free-mem then
cr ." compile, is a normal word: " : t1 ['] dup compile, ; ." yes"
cr ." building a definition from a running word: "
: t2 " : t3" evaluate 5 ['] literal execute ['] ; execute ; t2 t3 .
cr ." executing IF from a running word: "
: t4 " : t5" evaluate ['] if execute 1 ['] literal execute ['] then execute ['] ; execute ;
t4 -1 t5 .
cr ." 1 0 do .. 0 +loop keeps going until leave: "
: t6 0 1 0 do 1+ dup 5 = if leave then 0 +loop ; t6 .
create pbuf 40 allot
cr ." move with overlapping blocks (want cdefghijij ababcdefgh): "
" abcdefghij" pbuf swap move  pbuf 2 + pbuf 8 move  pbuf 0a type space
" abcdefghij" pbuf swap move  pbuf pbuf 2 + 8 move  pbuf 0a type
cr ." unaligned fetch: " pbuf 1+ @ drop ." ok"
cr ." get-msecs across 100 ms: " get-msecs d# 100 ms get-msecs swap - decimal . hex
cr ." /chosen bootpath: " " /chosen" find-package drop " bootpath" rot get-package-property 0= if type then
pause
\ the console's own instance: opening "screen" again would clear it
cr ." screen: " " /chosen" find-package drop " stdout" rot get-package-property drop decode-int nip nip dup u. ?dup if
  ihandle>phandle >r
  " address" r@ get-package-property 0= if decode-int u. 2drop then
  " width" r@ get-package-property 0= if decode-int decimal . hex 2drop then
  " height" r@ get-package-property 0= if decode-int decimal . hex 2drop then
  " depth" r@ get-package-property 0= if decode-int decimal . hex 2drop then
  " linebytes" r> get-package-property 0= if decode-int decimal . hex 2drop then then
pause
cr ." keyboard get-key-map leaves: " " keyboard" open-dev dup u. ?dup if depth >r " get-key-map" rot $call-method depth r> - . .s then
cr ." done" cr
