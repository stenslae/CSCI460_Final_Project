# SHELLCODE NOTES FOR LINUX

## 86-64 ASM

Weird asm:
op dst, src
just think backwards, but objumps default AT&T is mov src,dst
c=1 when there is a borrow that happens
32 bit writes zero top half
jl/jge (signed), jb/jae (unsigned)
clr r5 is mov #0, r5. no clr opcode
x86 instructions are 1-15 bytes
shifts are sar, shl, shr, rol, and ror, no rra rla shorthand (shl rax, 2)
    mul imul write into rdx:rax, div needs rdx zeroed
add dst, src ->  dst += src
rax-r15, rsp=stack, rip=pc
byte word dword qword chosen by reg name (al ax eax rax)
rflags: sf (N) zf(z) cf(c) of(v), plus DF PF AF
push call ret, grows down -> normal stack
syscall, # in rax

rax 64 bits, eax is 32 low zero top 32, ax or al replaces low 16, 8 leaves rest alone
rax holds ret value from function in sysv calling convention, syscall number onl inux held here.
opcodes are lowercase
reg -> registering name (lowercase)
#number
[reg + disp]
[rip + disp]
[base + index*scale + disp] -> addr calc before cpu memory access:
RFLAGS: CF ZF SF OF

## 86-64 Shellcode

### General Structure

Not fun like arm 32. opcode tells decoder of modrm byte follows, which tells if sib byte follows. decoded ltr.

REXis prefix byte 0100WRXB where W=1 is 64 ibt operand and R/X/B are high bits that extend 3 bit register fields to reach r8-r15

modRM [mod:2][reg:3][rm:3], encodes 2 operands.

sib is [base + index*scale + disp] byte.

avoiding null bytes is more common here, fields can have it, xor rax,rax works

## ARM 32 ASM

Same weird asm syntax as 86-64, but 32 bits and no AT&T + Intel like separation. RISC load/store. fixed 4 (ARM) instr len, 2-4 for thumb. little endian. 16 GP registers (r0-r15, 3 special).

op dst, src
3 (dst = a xor b)
    virtual mem + MMU
    svc instead of syscall, num in r7
CPSR: NZCV

## ARM 32 Shellcode

### General Structure

shellcode makes a 32 bit word
each section of the 32 bit word described below

you get the 01010101010 bits from below, then convert to hex, say 0x012FFF1, then craft it like \xf1\xff\x12\x00.

uh oh 0x00 is nul terminator. can cut off paylaods. if code copies payload doesnt look for terminators (memcpy, read copy_from_user) nulls go through fine. techines to avoid:
- zero register with xor instead of mov reg, 0.
- load small values with sign-extended push push imm8 then pop instead of wide immediate with zero bytes.
- pick instruction encodings with nonzero bytes (svc #1 instead of svc #0 thumb).

### Conditions Codes (Bits 31-28)

greatest: condition codes, operation only runs from NZCV flags (31-28)
refresh: negative (N), zero (Z), carry (C), V (overflow)
    - 0000 eq (Z=1)
    - 0001 ne (Z=0)
    - 0010 cs/hs unsigned >= (C=1)
    - 0011 cc/lo unsigned < (C=0)
    - 0100 mi negative (N=1)
    - 0101 PL positive or zero (N=0)
    - 0110 vs overflow (V=1)
    - 0111 vc no overflow (V=0)
    - 1000 hi unsigned > (C=1 and Z=0)
    - 1001 ls unsigned <= (C=0 or Z=1)
    - 1010 ge signed >= (N=V)
    - 1011 lt signed < (N!=V)
    - 1100 gt signed > (Z=0 and N=V)
    - 1101 le signed <= (Z=1 or N!=V)
    - 1110 al always
    - 1111 nv dont use

### Instruction Class (Bits 27-26)

00 (bit 27-26) -> instruction class. CPU uses them to decode rest of word.
    - 00 data processing, multiply, etc. (ADD, SUB, MOV, CMP, MUL, LDRH/STRH)
    - 01 single load/store (LDR, STR, LDRB)
    - 10 block transfer or branch, bit 25 pick (LDM/STM if bit 25=0,
                                                B/BL if 25=1)
    - 11 coprocessor or sw isr (SVC svc #imm, coprocessor ops)

### Data Processing Instruction (Instruction Class 00)

General Format (besides funky ones):
conditional flags, condition code (00), immediate flag, opcode, s flag, src,
dst, rotation bit, immediate

4    2  1 4    1 4    4    4    8
XXXX 00 I OPCD S SRCR DSTR ROTA IMMEDATE

#### Immediate Flag (Bit 25)

Use this if ur using # in asm, itll go in the rota imm registers

FOR INSTRUCTION CLASS 00 (data proc.):
I (bit 25) -> immediate flag
    - 1, operand is immediate value
    - 0, operand is register

#### Opcodes (Bit 24-21)

opcodes (bits 24-21) for 00 instruction class (data processing):
    - 0000 AND (Rn and op2)
    - 0001 EOR (Rn exclusive or op2)
    - 0010 SUB (Rn - op2)
    - 0011 RSB (op2 - Rn)
    - 0100 ADD (Rn + op2)
    - 0101 ADC (Rn + op2 + C)
    - 0110 SBC (Rn - op2 + C -1)
    - 0111 RSC (op2 - Rn + C - 1)
    - 1000 TST (flags from Rn and op2)
    - 1001 TEQ (flags from Rn xor op2)
    - 1010 CMP (flags from Rn - op2)
    - 1011 CMN (flags from Rn + op2)
    - 1100 ORR (Rd = Rn or op2)
    - 1101 MOV (Rd = op2)
    - 1110 BIC (Rd = Rn and ~op2)
    - 1111 MVN (Rd = ~op2)

#### S Flag (Bit 20)

S (bit 20) -> update NZCV flags or not?
    - 0, go to Rd flags stay same
    - 1, go to Rd and flags update

#### Src (Bits 19-16), DST (Bits 15-12)
Rn (bit 19-16) -> first source register
Rd (bit 15-12) -> destination register (CMP, CMN, TST, TEQ have no dst, its
                  ignored so usually 0)
    - 0000 r0
    ...
    - 0111 r7
    - 1000 r8
    - 1001 r9
    ...
    - 1101 r13 (sp)
    - 1110 r14 (lr)
    - 1111 r15 (pc)

### Rot (Bits 11-8), Imm8 (Bits 7-0)
12 bit immediate for operand2 when I=1:
rotate (11-8) -> value rotated right by 2x rotate (0, 2, 4... 30)
imm8 (7-0) -> 8 bit value, 0x00 to 0xff
#1 (imm 0x01, rot 0) #0xff000000 (rot 0x04 x 2, imm 0xff), #0x3f8 (0xf imm,
                                                                  0xf rot x 2)

### Funky Tack Ons for Instruction Class 00

#### MUL, MLA
- MUL, MLA: Bits 25-22 = 0000. Bits 7-4=1001
    - 21: A, 1=accumulate (MLA, adds Rn), 0=MUL
    - 20: S, 1=update flags, 0=dont
    - 19-16: Rd, destination like above normal
    - 15-12: Rn, accumulator only for MLA MUL is just 0000
    - 11-8: Rs, second multiplier
    - 3-0: Rm, first multiplier

#### SWP, SWPB
- SWP, SWPB: Bits 25-23=010. Bits 11-4=00001001
    - 22: B -> 1=byte swap (SWPB), 0=SWP
    - 21-20: 00 fixed
    - 19-16: Rn address register (normal like above, just mem location)
    - 15-12: Rd destination, rx old mem value
    - 3-0: Rm source, written into memory

#### BX, BLX
    - This ones fixed at 0xE12FFF00 31-8:
        - 1110 (cond, always), 00 (instruction class here), 010010111111111111
    - 7-4: BX is 0001, 0011 is BLX
    - 3-0: Rm, register holding target ADDR

## Single Load (Instruction Class 01)

### Immediate Flag (Bit 25)
I (bit 25) -> immediate flag
    - 1, operand is a register
    - 0, operand is a 12 bit immediate

### Flag Bits for Operation Type (Bits 24-20)
    - Bit 24: P (pre/post) offset applied after access 0, 1 offest applied
              access.
    - Bit 23: U (up/down) subtract offset 0, 1 add offset
    - Bit 22: B (byte/word) word access 0, byte access 1
    - Bit 21: W (writeback) dont update Rn 0, update Rn with addr used 1
    - Bit 20: L (load/store) store 0, load 1

Examples/logic for this:
BL chose opcode:
LDR (L=1 B=0) load 32 bit word
STR (L=0, B=0) store 32 bit word
LDRB (L=1, B=1) load 1 byte, zero-extended
STRB (L=0, B=1) store low byte

P/W pick addressing mode:
[r0], P=1, U=1, W=0, offset = 0
[r0, #4] P=1, U=1 (add offset), offest = 4
[r0, #-4] P=1, U=0 (subtract offset), offset = 4
[r0, #4]! P=1, U=1, W=1 (writeback from !)
[r0], #4 P=0, U=1, W=0 (offset after bracket)
[r0, r2] I=1, Rm=r2 in bits 3-0

### Rn (Bits 19-16), Rd (Bits 15-12)

Rn, register where address is built from, Rd is register that gets loaded or
stored:
    - 0000 r0
    ...
    - 0111 r7
    - 1000 r8
    - 1001 r9
    ...
    - 1101 r13 (sp)
    - 1110 r14 (lr)
    - 1111 r15 (pc)

### Offset (Bits 11-0)

If I is enabled:
    - 11-7: Shift amount, 0-31, optional lsl #n
    - 6-5: Shift type, 00 LSL, 01 LSR, 10 ASR, 11 ROR
    - 4: always zero
    - 3-0: Rm offset register

If I is disabled (0), its an immediate. Plain 12 bit unsigned number:
    - Bit 23 U says if its added or subtracted
    - Bits 11-0 just put a number here

## Block Transfer/Branch (Instruction Class 10)

### Transfer or Branch Flag (Bit 25)
(bit 25) -> transfer or branch?
    - 1 B/BL branch
    - 0 LDM/STM

### LDM/STM Transfer Layout (Bit 24-0)

#### Flags (Bits 24-20)
    - 24 (P): pre/post, 1=addr adjusted before transfer, 0=addr adjusted after
    - 23 (U): up/down, 1=addr goes up, 0=addr goes down
    - 22 (S): PSR/user, usually 0, 1 means exeption return/user bank address
    - 21 (W): writeback, 1=update base register Rn
    - 20 (L): load/store, 1=LDM, 0=STM

#### Rn (Bits 19-16)
    - basic base register

#### Register List (Bits 15-0)
    - Bit n is set, register Rn transferred

### Branch Layout (Bit 24-0)

#### Link Flag (Bit 24)

    L, 0=B, 1=BL (saves ret address in lr)

#### Immediate (Bits 23-0)
    - 23-0, is imm24 which is the signed offset, shifted left 2 bits
    - target is PC + 8 + (imm24 << 2), sign extedned. offset in words. multiple
    of 4 in arm mode.

## Coprocess/ISR (Instruction Class 11)

### Command Type (Bits 25-24)

    - 11: SVC (sw interrupt)
    - 10: CDP, MRC, MCR (coproc operations)
    - 0X: LDC, STC (coproc load/store)

### SVC (Bits 23-0) - this ones what matters more generally
    - 23-0, comment field, syscall is read from r7

### CDP, MRC, MCR (Bits 23-0)

#### CDP (Bit 4=0)
    - 23-20, opc1, coproc specific opcode
    - 19-16, CRn coproc register, first source
    - 15-12, CRd coproc register, dst
    - 11-8, cp_num, which coproc
    - 7-5 opc2, coproc specific opcode
    - 4, 0 selects cdp
    - 3-0 CRm coproc register, second source

#### MRC, MCR move to/fro register (Bit 4=1)
    - 23-21, opc1 coproc specific opcode
    - 20, L, 1=MRC (coproc to arm), 0=MCR (arm to coproc)
    - 19-16, CRn coproc reg
    - 15-12 Rd ARM reg
    - 11-8, which coproc
    - 7-5, opc2 coproc specifc opcode
    - 4 1 select mrc/mcr
    - 3-0 CRm coproc register

### LDC, STC
    - 24 (P) pre/post
    - 23 (U) up/down
    - 22 (N) long (1 is long transfer, double word)
    - 21 (W) writeback
    - 20 (L) load/store, 1=LDC, 0=STC
    - 19-16 Rn base reg
    - 15-12 CRd coproc reg
    - 11-8 cp_num which coproc?
    - 7-0 offset, 9bit scaled by 4

## Thumb ARM 16 Shellcode

Uses 16 bits, if arm asm has .thumb in asm you put this after it

### Instruction Class (Bits 15-13)
    - 000 shift by immediate, add/sub register
    - 001 mov/cmp/add/sub with 8 bit immediate
    - 010 data processing register, BX/MOV high-register, LDR literal, load /
      store register offset
    - 011 load/store word/byte, immediate offset
    - 100 load/store halfword, SP-relative load/store
    - 101 adr, add sp, push/pop
    - 110 ldm/stm, conditional branch, svc
    - 111 unconditional branch, or start of 32 bit thumb 2 instruction

### Instruction Class 000

#### Opcode (Bits 12-11)
    - 00: LSL (shift left by immediate)
    - 01: LSR (shift right by immediate)
    - 10: ASR (shift right arith by immediate)
    - 11: add/subtract register

#### Shifts for Immediate, Immediate Value (Bits 10-6)
    - shift amount 0 to 31

#### Rm (Bits 5-3) and Rd (Bits 2-0) for Shifts for Immediate
    - normal r0-r7

#### Add/Subtract (opcode 11), Immediate Flag (Bit 10)
    - I: 0=register oprand, 1=3 bit immediate

#### Add/Subtract (opcode 11), Operation (Bit 9)
    - Op: 0=add, 1=sub

#### Add/Subtract (opcode 11), Rm/imm3 (Bits 8-6)
    - Register number or immediate value

#### Add/Subtract (opcode 11), Rn (Bits 5-3), Rd (2-0)
    - Run of the mill r0-r7

### Instruction Class 001

#### Opcode (Bits 12-11)
    - 00: MOV
    - 01: CMP
    - 10: ADD
    - 11: SUB

#### Rdn (Bits 10-8)
    - r0-r7 only, 3 bits (000-111)

#### Imm8 (Bits 7-0)
    - immediate value

### Instruction Class 010

#### Subgroup (Bits 12-10)
    - 000: Data processing, register
    - 001: Special data and BX/BLX
    - 01X: LDR literal (PC relative)
    - 1XX: Load/Store register offset

#### Subgroup 000 Data Processing register
    - Opcodes (bits 9-6):
        - 0000: AND
        - 0001: EOR
        - 0010: LSL (reg)
        - 0011: LSR (reg)
        - 0100: ASR (reg)
        - 0101: ADC
        - 0110: SBC
        - 0111: ROR (reg)
        - 1000: TST
        - 1001: RSB
        - 1010: CMP
        - 1011: CMN
        - 1100: ORR
        - 1101: MUL
        - 1110: BIC
        - 1111: MVN
    - Rn 5-3, Rdn 2-0

#### Subgroup 001 Special data and BX/BLX
    - Opcodes (Bits 9-8)
        - 00: ADD
        - 01: CMP
        - 10: MOV
        - 11: BX/BLX
    - DN:Rdn: bit 7 and 2-0
    - Rm: 6-3

##### 01X LDR literal
    - 7-0 are imm8 scaled by 4 and added to pc
    - Rt: Bits 10-8
    - Base is pc

#### 1XX Load/Store Register Offset
    - 11-9 Op:
        - 000 STR
        - 001 STRH
        - 010 STRB
        - 011 LDRSB
        - 100 LDR
        - 101 LDRH
        - 110 LDRB
        - 111 LDRSH
    - 8-6 Rm, 5-3 Rn, 2-0 Rt

### Instruction Class 011
    - 12-11 Op: (12=B, 1 byte, 0 word, 11=L 1=load, 0=store)
        - 00: STR
        - 01: LDR
        - 10: STRB
        - 11: LDRB
    - 10-6 imm5 (offset)
        - STR, LDR, offset is imm5x4
        - Byte (STRB, LDRB) offset is imm5 itself
    - 5-3 Rn (base register r0-r7)
    - 2-0 Rt (data register r0-r7)

### Instruction Class 100
    - 12 = 0, halfword load/store, immediate offset (1000, L, imm5 Rn Rt)
    - 12 = 1: SP relative load/store (1001 L Rt imm8)

### Instruction Class 101
    - 12=0 ADR(11=0) and ADD(11=1), Rd, SP (imm8)
    - 12=1, misc, bits 11-8
        - 0000 ADD/SUB SP, op(1) imm7(7), offset/4
        - 010x PUSH M = push lr, reglist (8)
        - 110x POP, P=pop pc, reglist(8)
        - 1110 BKPT (imm8)
        - 1111 IT, hints nop, firstcond(4) mask (4)

### Instruction Class 110
    - 12=0 LDM/STM (L, Rn, reglist)
        - 11 - L - 1=LDMIA, 0=STMIA
        - 10-8 Rn base reg
        - 7-0 reglist one bit per reg
    - 12=1 conditional branch, UDF, SVC (cond imm8)
        - 11-8: 0000-1101 conditional B, 1110 UDF, 1111 SVC
        - 7-0 imm8 (offset imm8x2, sign-extended from PC + 4)

### Instruction Class 111
    - 00: B
        - 10-0 imm11 offset/2, sign extended
    - 01 11: coprocessor SIMD load/store multiple and dual, multiply, register
        data processsing families
    - 10: modified immediate and plain immediate data faimilies + branch misc faimilies:
        - B<cond>.W, S cond(4) imm6, then 10 J1 0 J2 imm11
        - B.W S imm10, 10 J1 1 J2 imm11
        - BL S imm10, 11 J1 1 J2 imm11
