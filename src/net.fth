\ Swyft for Open Firmware
\ The network as the phone's line.  TCP/IP is FirmWorks' network stack,
\ from the ofw/inet directory of their Open Firmware (MIT licence;
\ tools/fetch-ref.sh fetches it and tools/mkdist.sh copies the files in
\ as fw-NAME.fth, unchanged).  If the files are not there, there is no
\ line, and nothing else is different.  Loaded last, because the words
\ ofw-shim.fth defines for the stack would get in the way of our own.
hex
: net-files? ( -- f )
  srcdev fl-buf swap move  " fw-tcp.fth" fl-buf srcdev nip + swap move
  fl-buf srcdev nip 0a + file? ;
: ?net ( -- ) net-files? if " fload net-fw.fth" evaluate then ;
?net
