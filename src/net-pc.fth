\ Swyft for Open Firmware
\ The network on FirmWorks' own firmware: its stack is there already, and
\ the firmware runs its timers itself.  tcp is its name for TCP over the
\ first network card.
hex
variable net-until
: alarms ( -- ) ;
: net-path ( -- addr len ) " tcp:" ;
: net-dial ( -- addr len ) " connect" ;
fload net-line.fth
