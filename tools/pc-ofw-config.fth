purpose: Configuration for Swyft: loaded by GRUB, which sets the graphics mode
create grub-loaded
create serial-console
create resident-packages
create addresses-assigned  \ Don't reassign PCI addresses
create use-timestamp-counter
create use-pci-isa
create use-isa-ide
create use-elf
create use-watch-all
create use-null-nvram

\ The firmware is put well above where GRUB loads it and its modules
h#  3a0.0000 constant fw-pa
h#   20.0000 constant /fw-ram
h#  3c0.0000 constant heap-base
h#   20.0000 constant heap-size
\ Below 16 MB, which is all the floppy controller's DMA can reach (it reports
\ success regardless); above GRUB's modules, and clear of the hole some
\ chipsets leave at 15 MB
h#   d0.0000 constant dma-base
h#   20.0000 constant dma-size
fload ${BP}/cpu/x86/pc/biosload/addrs.fth
