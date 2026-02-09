# 0x00000000
 addi   x2,  x0, 0x400      # sp = 0x400

# 0x00000004
    addi   x10, x0, 2          # a0 = 2

# 0x00000008
    jal    x1,  start     # ra = 0xC, jump to factorial entry 0x10

start:
    addi   x2,  x2, -8         # sp -= 8

# 0x00000014
    sw     x1,  4(x2)          # save ra to stack

# 0x00000018
    sw     x10, 0(x2)          # save a0(n) to stack

# 0x0000001c
    beq    x10, x0, start     # if a0==0 -> base case

# 0x00000020
    addi   x10, x10, -1        # a0 = a0-1

# 0x00000024
    jal    x1,  start     # recursive call factorial(a0-1)

    ebreak
