## Author: Lynnix Zou
##
## You may implement the following with any of the instructions in the RV32I instruction set
## and described in the reference sheet. Do not use any of the mul[h][s][u] instructions which
## are *not* described in the reference sheet. Remember to respect the calling convention - if
## you choose to use any of the callee saved registers s[0-11], remember to save them to the
## stack before reusing them (note, you should not need to do this but are free to do so).
##
## [Description]
## Multiplies two 32-bit *unsigned* numbers and provides a 32-bit *unsigned* result
## consisting of the lower 32 bits of the product.
##
## [Arguments]
## a0 = multiplicand
## a1 = multiplier
##
## [Returns]
## a0 = 32-bit product
    .text
    .globl umul
umul:
    # This dummy code adds the two operands and returns the result.
    # Replace with your implementation.
    addi   t0, zero, 0      # acc = 0
    addi   t2, zero, 0      # bit = 0
    addi   t3, zero, 0     # addend = 0
    addi   t1, zero, 0     # i 
    addi   t4, zero, 32     # i = 32 iterations

 add:   # a1
    andi   t2, a1, 1        # bit = a1 & 1
    beq    t2, zero, skip   # if bit == 0 skip add
    sll    t3, a0, t1       # t3 = a0 << i
    add    t0, t0, t3       # acc += t3
skip:
    addi   t1, t1, 1       # i++
    srai   a1, a1, 1        # a1 >>= 1
    bne    t1, t4, add      # if i != 32 repeat

    addi   a0, t0, 0        # move result to a0
    jalr   zero, 0(ra)      # return

