\ Swyft for Open Firmware
\ Self-test of the code generator on this firmware.  Each test builds a
\ definition the way the compiler will and runs it; a wrong or missing
\ number, or an error, right here means  xt,  in the platform layer or
\ the definition builder in kernel.fth does not suit this firmware.
hex
cr ." swyft: self-test (want 7 5 6 9 3): "
: st1 7 lit, ;
' st1 build-with execute .
: st2 5 lit, e->r e-r> ;
' st2 build-with execute .
: st3                                  \ a leave-style loop, counting to 6
  0 lit, 1 lit, 0 lit, e-do
    ['] 1+ xt, ['] dup xt, 6 lit, ['] = xt, e-if e-leave e-then
  0 lit, e-+loop ;
' st3 build-with execute .
: st4                                  \ exit from inside a loop
  1 lit, 0 lit, e-do 9 lit, e-unloop e-exit 0 lit, e-+loop ;
' st4 build-with execute .
: st5                                  \ the software loop stack
  0 lit, 3 lit, 0 lit, ['] (do) xt, 1 lit, 0 lit, e-do
    ['] 1+ xt, ['] (loop) xt, e-if e-leave e-then 0 lit, e-+loop
  ['] (undo) xt, ;
' st5 build-with execute .
