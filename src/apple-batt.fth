\ Swyft for Open Firmware
\ Apple firmware: how full the battery is, for the gauge on the ruler.
\ A PowerBook's power manager node has a word for it that Apple does not
\ document,  battery-power% ( battery# -- percent ) .  It answers 0 both
\ for a battery that is flat and for one that is not there, so a Mac
\ that has the word always has a gauge, which reads empty in either
\ case.  A Mac without the node, or without the word, has no battery as
\ far as the gauge is concerned.
0 value pmu-ih
: batt% ( n -- percent ) " battery-power%" pmu-ih $call-method ;
: apple-battery? ( -- charge full true | false )
  pmu-ih 0= if " via-pmu" open-dev to pmu-ih then
  pmu-ih 0= if false exit then
  1 batt%  2 batt%  max  d# 100 true ;  \ a PowerBook may have two
' apple-battery? to battery?

\ The PowerBook G4 17" calls it  pmu-battery-power%  and has it in
\ another node, so the device tree is searched for that one.  It is run
\ as it was tried by hand at the ok prompt, without opening the node.
0 value batt-xt
: find-batt ( phandle -- xt true | false )  \ there, beside it or below
  begin ?dup while
    >r  " pmu-battery-power%" r@ find-method if r> drop true exit then
    r@ child recurse if r> drop true exit then
    r> peer
  repeat false ;
: run-batt ( n -- percent ) batt-xt execute ;
: batt-or-0 ( n -- percent ) ['] run-batt catch if drop 0 then ;
: other-battery? ( -- charge full true )
  1 run-batt  2 batt-or-0  max  d# 100 true ;
: use-other ( -- )
  " /" find-package 0= if exit then
  find-batt if to batt-xt  ['] other-battery? to battery? then ;
' use-other catch drop
