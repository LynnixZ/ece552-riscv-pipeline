.text
main:
  # Buffer
0  li s0, 0x100

# word load/store
test_2:
4  jal reset
8  li t0, 0x12341234
c  sw t0, 0(s0)
10  lw t1, 0(s0)
14  li gp, 2
18  bne t0, t1, fail

# Half-word load/store
test_3:
  jal reset
  li t0, -1234
  sh t0, 0(s0)
  lh t1, 0(s0)
  lhu t2, 0(s0)
  li gp, 3
  bne t0, t1, fail
  li t3, 64302
  bne t2, t3, fail

# Byte load/store
test_4:
  jal reset
  li t0, -123
  sh t0, 0(s0) 28
  lb t1, 0(s0) 2c
  lbu t2, 0(s0)
  li gp, 4
  bne t0, t1, fail
  li t3, 133
  bne t2, t3, fail

pass:
	li a0, 1
	ebreak
fail:
	li a0, 0xdead
	ebreak

reset:
  li t0, 0
  li t1, 0
  li t2, 0
  li t3, 0
  sw zero, 0(s0)
  ret
