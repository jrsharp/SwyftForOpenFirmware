\ Swyft for Open Firmware
\ Apple firmware: how fast the Ethernet cable is, for the light on the
\ ruler.  The firmware does not say, but the chip it drives (Apple's GMAC,
\ after Sun's GEM) passes questions on to the one at the cable, whose
\ registers are the same in every make: 1 is the link, 4 and 5 what the
\ two ends offered each other, 9 and a the same for a gigabit.
\ The chip has its clock only while the device is open, and reading it
\ without one stops the machine: so nothing is read before the first call
\ ( wire-ih , apple-line.fth), which leaves the device open.
hex
0 value lk-regs   -1 value lk-phy   variable lk-tried
: lk-prop ( name len phandle -- n | 0 )
  get-package-property if 0 else decode-int nip nip then ;
: lk-gmac? ( phandle -- f )            \ one of those chips?
  dup " vendor-id" rot lk-prop 106b <> if drop false exit then
  " device-id" rot lk-prop
  dup 21 = over 24 = or over 32 = or over 4c = or over 51 = or swap 6b = or ;
: lk-phys ( phandle -- addr | 0 )      \ where its registers are
  " assigned-addresses" rot get-package-property if 0 exit then
  begin dup 0> while
    decode-int >r decode-int drop decode-int >r decode-int drop decode-int drop
    r> r> 30000ff and 2000010 = if nip nip exit then  drop
  repeat nip ;
: lk-map ( phys -- virt )              \ uncached, as a device has to be
  8000 1000 " claim" " mmu" chosen-ih $call-method
  dup >r 8000 2a " map" " mmu" chosen-ih $call-method r> ;
\ Its registers have their low byte first.  (Plain  l@  will do: a question
\ and its answer are in one register, and the rest are written in order.)
: lk-flip ( n -- n' )
  dup 18 rshift  over 8 rshift ff00 and or
  over ff00 and 8 lshift or  swap ff and 18 lshift or ;
: lk@ ( reg -- n ) lk-regs + l@ lk-flip ;
: lk! ( n reg -- ) swap lk-flip swap lk-regs + l! ;
: lk-ask ( reg phy -- n )              \ ffff: no answer
  17 lshift swap 12 lshift or 60020000 or 620c lk!
  2000 0 do
    620c lk@ dup 10000 and if ffff and unloop exit then  drop
  loop ffff ;
: phy@ ( reg -- n ) lk-phy lk-ask ;
: lk-find ( -- )                       \ the one at the cable, of 32
  20 0 do 2 i lk-ask dup 0<> swap ffff <> and if
    i to lk-phy leave then loop ;
: lk-speed ( -- n )
  1 phy@ drop  1 phy@ 4 and 0= if 0 exit then      \ (it remembers a break)
  1 phy@ 100 and if                    \ it knows of a gigabit
    9 phy@ a phy@ 2 rshift and 300 and if d# 1000 exit then then
  4 phy@ 5 phy@ and dup 380 and if drop d# 100 exit then
  60 and if d# 10 else 0 then ;
\ The firmware may ask in another manner (by hand, or all the time): the
\ register that says so is put back as it was.
: lk-read ( -- n )
  6210 lk@ dup >r  6 invert and 6210 lk!
  lk-phy 0< if lk-find then
  lk-phy 0< if 0 else lk-speed then  r> 6210 lk! ;
: lk-start ( phandle -- )
  dup lk-gmac? 0= if drop exit then
  lk-phys ?dup if lk-map to lk-regs then ;
: apple-rate ( -- n )
  wire-ih 0= if 0 exit then
  lk-tried @ 0= if lk-tried on
    wire-ih ihandle>phandle ['] lk-start catch if drop then then
  lk-regs if lk-read else 0 then ;
' apple-rate to line-rate
