L0:  addi x7, x0, 0xf
L1:  addi x1, x0, 10
     nop
     nop
L2:  addi x2, x1, 1
     nop
     nop
L3:  addi x3, x2, 1
     nop
     nop
L4:  addi x4, x3, 1
     nop
     nop
L5:  addi x5, x4, 1
     nop
     nop
L6:  addi x6, x5, 1
     nop
     nop
L7:  beq  x6, x7, L10   // resolved in EX, no flush hardware
     nop                // branch delay slot #1
     nop                // branch delay slot #2
L8:  lui  a0, 0xdead    // will be skipped when branch taken because of delay slots
L9:  ebreak
L10: lui  a0, 0x1
L11: ebreak
