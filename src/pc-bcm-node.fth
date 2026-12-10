\ Swyft for Open Firmware
\ The Dell's network card, as a device: loaded by pc-bcm.fth, and only on
\ a machine that has one.
bc-own!
' bc-leave to linux-leave   ' bc-restart to reset-all
' bc-rate to line-rate   ' bc-stop to cards-shut
dev /pci/pci@1c/ethernet
  " network" device-type
  bc-own 6 encode-bytes " local-mac-address" property
  : open ( -- ok? ) bc-open ;
  : close ( -- ) bc-close ;
  : read ( addr len -- len' | -2 ) bc-read ;
  : write ( addr len -- len' ) bc-write ;
device-end
" net" " /pci/pci@1c/ethernet" $devalias
