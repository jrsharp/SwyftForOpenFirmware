\ Swyft for Open Firmware
\ OpenBIOS: collect what the firmware prints.  emit is a deferred word
\ here, so it is pointed at the buffer while a command runs.
: cap-emit ( c -- ) dup 0a = if drop 0d then oc+ ;
: ob-cap-on ( -- ) ['] cap-emit to emit ;
: ob-cap-off ( -- ) ['] io-emit to emit ;
' ob-cap-on to cap-on   ' ob-cap-off to cap-off
