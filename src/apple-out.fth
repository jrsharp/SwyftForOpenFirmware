\ Swyft for Open Firmware
\ Apple firmware: collect what the firmware prints.  A device node whose
\ write method fills the buffer stands in for the console while a
\ command runs (stdout holds the console's instance handle).
" /" find-device
new-device
  " swyft-out" device-name
  : open ( -- ok? ) true ;
  : close ( -- ) ;
  : write ( addr len -- actual ) tuck o+ ;
  : read ( addr len -- actual ) 2drop -2 ;
finish-device
device-end
0 value cap-ih   0 value con-ih
\ The firmware's  type  and  emit  go to stdout only while its value
\ use-console?  is true; otherwise they write to the screen themselves.
\ It is false when the Mac starts straight into the editor, before the
\ firmware's prompt has ever come up, so it is made true for as long as
\ the output is being collected.  (Looked up by name, for a firmware
\ that has no such word.)
0 value uc-was   0 value cap?
: uc@ ( -- f ) " use-console?" $find if execute else 2drop true then ;
: uc! ( f -- )
  " use-console?" $find if drop " to use-console?" evaluate
  else 2drop drop then ;
\ The firmware stops at every screenful ("More?") and waits for a key,
\ even when what it prints is being collected; with lines/page at 0 it
\ does not.
0 value lp-was
: lp@ ( -- n ) " lines/page" $find if execute else 2drop 0 then ;
: lp! ( n -- )
  " lines/page" $find if drop " to lines/page" evaluate
  else 2drop drop then ;
: ap-cap-on ( -- )
  cap-ih 0= if " /swyft-out" open-dev to cap-ih then
  cap-ih 0= if exit then
  cap? if exit then
  stdout @ to con-ih  cap-ih stdout !  uc@ to uc-was  true uc!
  lp@ to lp-was  0 lp!
  true to cap? ;
: ap-cap-off ( -- )
  cap? if lp-was lp!  uc-was uc!  con-ih stdout !  false to cap? then ;
' ap-cap-on to cap-on   ' ap-cap-off to cap-off
