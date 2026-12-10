\ Swyft for Open Firmware
\ The WaveLAN card, as a device: loaded by pc-wavelan.fth, and only on a
\ machine with the slot.  Its address is known once there is a card.
' wl-linux to linux-more  ' wl-leave to linux-leave   ' wl-restart to reset-all
' wl-rate to line-rate   ' wl-idle to wire-idle
' wl-lost? to link-lost?   ' wl-shut to cards-shut
dev /pci
new-device
  " wavelan" device-name   " network" device-type
  : open ( -- ok? ) wl-open dup if
    wl-own 6 encode-bytes " local-mac-address" property then ;
  : close ( -- ) wl-close ;
  : read ( addr len -- len' | -2 ) wl-read ;
  : write ( addr len -- len' ) 5ea min tuck wl-send 0= if drop -1 then ;
finish-device
device-end
