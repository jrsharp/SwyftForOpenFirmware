\ boot script
fload kernel.fth
fload selftest.fth
fload prims.fth
fload asm68.fth
fload thread.fth
\ tracing? on                         \ uncomment for a call trace build

100000 bigalloc cconst ramstart
0 cconst target
\ names the original build host (a Cat) already knew
38 cint esize   14 cint tabsize   33 cint %oldlsp
0 cint tokens  0 cint #window  0 cint pgs  0 cint we  0 cint pe  0 cint fte
0 cint cbuff  0 cint special
1000 bigalloc dup 1000 erase cconst system.status

" TCMP240.TXT" cat-file
d# 17 d# 799 cat-lines          \ hardware map, RAM layout, constants
d# 1826 d# 1870 cat-lines       \ table and font builders
" A0SC240.TXT" cat-file
d# 41 d# 580 cat-lines          \ names of all target words
280 cat-tok !                   \ "msgend tokens to": two-byte tokens from here
d# 585 d# 842 cat-lines
d# 958 d# 1899 cat-lines        \ the ints
fload port.fth
d# 5359 d# 6182 cat-lines       \ keyboard tables
d# 6183 d# 6453 cat-lines       \ keyboard event layer
" A1SC240.TXT" cat-file
d# 261 d# 284 cat-lines         \ digit number
d# 391 d# 392 cat-lines         \ outofroom
d# 468 d# 482 cat-lines         \ blinkruler error
d# 585 d# 602 cat-lines         \ cls
d# 620 d# 641 cat-lines         \ <# # #s #>
d# 1088 d# 1111 cat-lines       \ scanfor
d# 3493 d# 3495 cat-lines       \ #defaults
" B0SC240.TXT" cat-file
d# 1 d# 4936 cat-lines          \ fonts, display, text, search, leap, sort
" C0SC240.TXT" cat-file
d# 1956 d# 2019 cat-lines       \ the lights on the ruler
" B1SC240.TXT" cat-file
d# 276 d# 314 cat-lines         \ command dispatch
d# 399 d# 1260 cat-lines        \ periodic events, erase, character and
                                \ paragraph formats, copy, titles, undo
d# 2069 d# 2112 cat-lines       \ main loop
d# 2113 d# 2202 cat-lines       \ reading text from a disk
d# 2366 d# 2405 cat-lines       \ editor initialisation
d# 2438 d# 2485 cat-lines       \ explain
d# 4595 d# 4599 cat-lines       \ @ptr !ptr
d# 4867 d# 4869 cat-lines       \ emptytext?
" C1SC240.TXT" cat-file
d# 1 d# 1268 cat-lines          \ decimal arithmetic and number parsing
\ ( 1269-1270 is  toggle , which nothing uses and which needs  off  and
\ on  applied to an address on the stack; a range must not start inside it )
d# 1272 d# 2260 cat-lines       \ calc
fload dict.fth
" B1SC240.TXT" cat-file
d# 4923 d# 5022 cat-lines       \ command table, entry points
fload start.fth
