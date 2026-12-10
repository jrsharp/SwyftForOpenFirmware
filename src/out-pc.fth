\ Swyft for Open Firmware
\ A PC: collect what the firmware prints.  emit and (type are deferred
\ words here, so they are pointed at the buffer while a command runs.
\ The keyboard is the firmware's for that long (pc-keys.fth).
: cap-emit ( c -- ) dup 0a = if drop 0d then oc+ ;
: cap-type ( addr len -- ) bounds ?do i c@ cap-emit loop ;
' emit behavior constant emit-was   ' (type behavior constant type-was
\ What is printed is not seen until it is done, so it must not stop at
\ every screenful to ask whether to go on.
: pc-cap-on ( -- ) keys-stay @ 0= if keys-out then  no-page  ['] cap-emit to emit  ['] cap-type to (type ;
: pc-cap-off ( -- ) emit-was to emit  type-was to (type  page-mode  keys-stay @ 0= if keys-in then ;
' pc-cap-on to cap-on   ' pc-cap-off to cap-off
