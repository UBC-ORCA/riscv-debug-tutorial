#!/usr/bin/env python3
#Random RV32IM program generator for the debug halt regression, run-random-debug in tools/cva5_debug.mak
#Each program is run once with no halt as the reference, then once per halt cycle with a single halt request
#Every halted run must retire the same program PCs and end with the same registers as the reference
#
#Usage:
#   gen_random_debug_test.py --seed 7 --out test_benches/verilator/debug/random/random_7.S
#   gen_random_debug_test.py --seed 7 --halts 50 --max-cycle 4000
#The second form prints the halt cycles for that seed, one per line, spread across 1 to max-cycle
import argparse
import random
import sys

#Register roles, every generated instruction uses x0 to x31 names only
POOL = [f"x{i}" for i in range(1, 25)]
EPILOGUE_TEMP = "x25"
CHECKSUM = "x26"
LOAD_WORD = "x27"
LOOP_COUNTER = "x28"
#Data region bases, never written by the random body
BASES = ["x31", "x30", "x29"]

#Data regions sit 8 KiB apart, so with an 8 KiB data cache way the three regions share sets and evict each other
REGION_LABELS = ["data_a", "data_b", "data_c"]
REGION_OFFSETS = [0x2000, 0x4000, 0x6000]
REGION_BYTES = 128

#The debug ROM sits at 0x1000, so the program must fit below it
#The last body item can run past the budget, so the epilogue allowance also covers one loop item
CODE_LIMIT_BYTES = 0x1000
PROLOGUE_INSTRUCTIONS = 60
EPILOGUE_INSTRUCTIONS = 80

ALU_RR = ["add", "sub", "sll", "slt", "sltu", "xor", "srl", "sra", "or", "and"]
ALU_RI = ["addi", "slti", "sltiu", "xori", "ori", "andi"]
SHIFT_RI = ["slli", "srli", "srai"]
MUL_OPS = ["mul", "mulh", "mulhsu", "mulhu"]
DIV_OPS = ["div", "divu", "rem", "remu"]
BRANCH_OPS = ["beq", "bne", "blt", "bge", "bltu", "bgeu"]
LOADS = [("lb", 1), ("lbu", 1), ("lh", 2), ("lhu", 2), ("lw", 4)]
STORES = [("sb", 1), ("sh", 2), ("sw", 4)]

INTERESTING = [0, 1, 2, 0xFFFFFFFF, 0xFFFFFFFE, 0x7FFFFFFF, 0x80000000, 0x80000001, 0x0000FFFF, 0xFFFF0000, 0x55555555, 0xAAAAAAAA]


def to_signed(value):
    value &= 0xFFFFFFFF
    return value - (1 << 32) if value & 0x80000000 else value


class Generator:
    def __init__(self, seed, body_instructions):
        self.rng = random.Random(seed)
        self.seed = seed
        self.body_budget = body_instructions
        self.lines = []
        self.instructions = 0
        self.recent = []
        self.label_count = 0
        #Forward labels still to place: [label, items left before it]
        self.pending = []

    def emit(self, text, count=1):
        self.lines.append("    " + text)
        self.instructions += count

    def comment(self, text):
        assert "(" not in text and ")" not in text
        self.lines.append("#" + text)

    def new_label(self, prefix):
        self.label_count += 1
        return f"{prefix}_{self.label_count}"

    def value32(self):
        if self.rng.random() < 0.4:
            return self.rng.choice(INTERESTING)
        if self.rng.random() < 0.5:
            return self.rng.randint(0, 4095) - 2048 & 0xFFFFFFFF
        return self.rng.getrandbits(32)

    def imm12(self):
        if self.rng.random() < 0.3:
            return self.rng.choice([0, 1, -1, 2047, -2048])
        return self.rng.randint(-2048, 2047)

    #Half the sources come from the last few results, which builds dependent chains
    def src(self):
        roll = self.rng.random()
        if roll < 0.05:
            return "x0"
        if roll < 0.5 and self.recent:
            return self.rng.choice(self.recent[-3:])
        return self.rng.choice(POOL)

    def dst(self, allow_x0=True):
        if allow_x0 and self.rng.random() < 0.03:
            return "x0"
        reg = self.rng.choice(POOL)
        self.recent.append(reg)
        self.recent = self.recent[-6:]
        return reg

    def li(self, reg, value):
        self.emit(f"li   {reg}, {to_signed(value)}", 1 if -2048 <= to_signed(value) <= 2047 else 2)

    ################################################
    #Straight-line items, safe inside loop bodies
    def alu_rr(self):
        self.emit(f"{self.rng.choice(ALU_RR):<4} {self.dst()}, {self.src()}, {self.src()}")

    def alu_ri(self):
        if self.rng.random() < 0.3:
            self.emit(f"{self.rng.choice(SHIFT_RI):<4} {self.dst()}, {self.src()}, {self.rng.randint(0, 31)}")
        else:
            #Never writes x0, so it cannot form a termination NOP
            self.emit(f"{self.rng.choice(ALU_RI):<4} {self.dst(allow_x0=False)}, {self.src()}, {self.imm12()}")

    def upper(self):
        op = self.rng.choice(["lui", "auipc"])
        self.emit(f"{op:<4} {self.dst()}, {self.rng.randint(0, 0xFFFFF)}")

    def mul(self):
        self.emit(f"{self.rng.choice(MUL_OPS):<4} {self.dst()}, {self.src()}, {self.src()}")

    def div(self):
        op = self.rng.choice(DIV_OPS)
        roll = self.rng.random()
        if roll < 0.15:
            self.comment("divide by zero")
            self.emit(f"{op:<4} {self.dst()}, {self.src()}, x0")
        elif roll < 0.3:
            self.comment("most negative value divided by -1, the signed overflow case for div and rem")
            dividend = self.rng.choice(POOL)
            divisor = self.rng.choice([r for r in POOL if r != dividend])
            self.emit(f"lui  {dividend}, 0x80000")
            self.emit(f"addi {divisor}, x0, -1")
            self.emit(f"{op:<4} {self.dst()}, {dividend}, {divisor}")
        else:
            self.emit(f"{op:<4} {self.dst()}, {self.src()}, {self.src()}")

    def load(self):
        op, width = self.rng.choice(LOADS)
        offset = self.rng.randrange(0, REGION_BYTES, width)
        self.emit(f"{op:<4} {self.dst()}, {offset}({self.rng.choice(BASES)})")

    def store(self):
        op, width = self.rng.choice(STORES)
        offset = self.rng.randrange(0, REGION_BYTES, width)
        self.emit(f"{op:<4} {self.src()}, {offset}({self.rng.choice(BASES)})")

    def straight_item(self):
        choice = self.rng.choices(
            [self.alu_rr, self.alu_ri, self.upper, self.mul, self.div, self.load, self.store],
            weights=[20, 18, 4, 8, 6, 14, 12])[0]
        choice()

    ################################################
    #Control flow items, forward only so the program always terminates
    def branch(self):
        target = self.new_label("skip")
        self.emit(f"{self.rng.choice(BRANCH_OPS):<4} {self.src()}, {self.src()}, {target}")
        self.pending.append([target, self.rng.randint(1, 6)])

    def jal(self):
        target = self.new_label("jump")
        self.emit(f"jal  {self.dst()}, {target}")
        self.pending.append([target, self.rng.randint(0, 4)])

    def jalr(self):
        target = self.new_label("indirect")
        address = self.rng.choice(POOL)
        self.emit(f"la   {address}, {target}", 2)
        self.emit(f"jalr {self.dst()}, 0({address})")
        self.pending.append([target, self.rng.randint(0, 4)])

    #Short bounded loop, the body has no control flow and never writes the loop counter
    def loop(self):
        iterations = self.rng.randint(2, 5)
        top = self.new_label("loop")
        self.comment(f"loop, {iterations} iterations")
        self.li(LOOP_COUNTER, iterations)
        self.lines.append(f"{top}:")
        for _ in range(self.rng.randint(2, 6)):
            self.straight_item()
        self.emit(f"addi {LOOP_COUNTER}, {LOOP_COUNTER}, -1")
        self.emit(f"bne  {LOOP_COUNTER}, x0, {top}")

    def place_labels(self, flush=False):
        for entry in self.pending:
            entry[1] -= 1
        ready = [e for e in self.pending if flush or e[1] < 0]
        self.pending = [e for e in self.pending if not (flush or e[1] < 0)]
        for label, _ in ready:
            self.lines.append(f"{label}:")

    ################################################
    def body(self):
        while self.instructions < self.body_budget:
            roll = self.rng.random()
            if roll < 0.12:
                self.branch()
            elif roll < 0.15:
                self.jal()
            elif roll < 0.17:
                self.jalr()
            elif roll < 0.21:
                self.loop()
            elif roll < 0.27:
                #Independent run, no source is a recent result
                self.recent = []
                for _ in range(self.rng.randint(3, 6)):
                    self.straight_item()
                    self.recent = []
            else:
                self.straight_item()
            self.place_labels()
        self.place_labels(flush=True)

    def program(self):
        out = []
        out.append(f"#Random RV32IM program for the debug halt regression, seed {self.seed}")
        out.append("#Generated by tools/gen_random_debug_test.py, do not edit")
        out.append("#The program never traps and only branches forward or around bounded loops, so it always ends")
        out.append("#The debug ROM only runs dret")
        out.append("")
        out.append("#Linker relaxation shrinks code after .org is applied, which would move the ROM off HALT_ADDR")
        out.append("    .option norelax")
        out.append("")
        out.append("    .section .text")
        out.append("    .globl _start")
        out.append("_start:")

        prologue = Generator(0, 0)
        prologue.comment("data region bases, held for the whole program")
        for base, label in zip(BASES, REGION_LABELS):
            prologue.emit(f"la   {base}, {label}", 2)
        prologue.comment("random starting values")
        for reg in POOL:
            prologue.li(reg, self.value32())
        for reg in [EPILOGUE_TEMP, CHECKSUM, LOAD_WORD, LOOP_COUNTER]:
            prologue.li(reg, 0)
        out.extend(prologue.lines)

        self.comment("random body")
        self.body()
        out.extend(self.lines)

        #Folds every data word into x26 in order, so a store that was lost or ran twice changes the final registers
        out.append("#checksum of the data regions into x26")
        for base in BASES:
            top = self.new_label("checksum")
            out.append(f"    li   {LOOP_COUNTER}, {REGION_BYTES // 4}")
            out.append(f"{top}:")
            out.append(f"    lw   {LOAD_WORD}, 0({base})")
            out.append(f"    slli {EPILOGUE_TEMP}, {CHECKSUM}, 5")
            out.append(f"    sub  {CHECKSUM}, {EPILOGUE_TEMP}, {CHECKSUM}")
            out.append(f"    add  {CHECKSUM}, {CHECKSUM}, {LOAD_WORD}")
            out.append(f"    addi {base}, {base}, 4")
            out.append(f"    addi {LOOP_COUNTER}, {LOOP_COUNTER}, -1")
            out.append(f"    bne  {LOOP_COUNTER}, x0, {top}")
        out.append("    addi x0, x0, 0xA")
        out.append("pass_loop:")
        out.append("    j    pass_loop")
        out.append("")
        out.append("#Debug ROM, HALT_ADDR and EXCEPTION_ADDR are 8 bytes apart")
        out.append("    .org 0x1000")
        out.append("debug_rom_halt:")
        out.append("    j    halt_handler")
        out.append("    nop")
        out.append("debug_rom_exception:")
        out.append("    j    exception_handler")
        out.append("")
        out.append("halt_handler:")
        out.append("    dret")
        out.append("")
        out.append("#No exception is expected, so end the test as a failure")
        out.append("exception_handler:")
        out.append("    addi x0, x0, 0xF")
        out.append("exception_loop:")
        out.append("    j    exception_loop")
        for label, offset in zip(REGION_LABELS, REGION_OFFSETS):
            out.append("")
            out.append(f"    .org 0x{offset:x}")
            out.append(f"{label}:")
            words = [f"0x{self.rng.getrandbits(32):08x}" for _ in range(REGION_BYTES // 4)]
            for i in range(0, len(words), 8):
                out.append("    .word " + ", ".join(words[i:i + 8]))
        out.append("")
        for line in out:
            if line.lstrip().startswith("#"):
                assert "(" not in line and ")" not in line, line
        return "\n".join(out)


#One halt cycle in each of HALTS equal slices of 1 to max-cycle, so the halts cover the whole run
def halt_cycles(seed, halts, max_cycle):
    rng = random.Random(f"halts-{seed}")
    cycles = []
    for i in range(halts):
        low = 1 + (max_cycle * i) // halts
        high = max(low, (max_cycle * (i + 1)) // halts)
        cycles.append(rng.randint(low, high))
    return cycles


def main():
    parser = argparse.ArgumentParser(description="Random RV32IM program generator for the debug halt regression")
    parser.add_argument("--seed", type=int, required=True)
    parser.add_argument("--out", help="assembly file to write")
    parser.add_argument("--length", type=int, default=600, help="instructions in the random body")
    parser.add_argument("--halts", type=int, help="print this many halt cycles instead of a program")
    parser.add_argument("--max-cycle", type=int, help="last cycle a halt may be requested in")
    args = parser.parse_args()

    if args.halts is not None:
        if not args.max_cycle or args.max_cycle < 1:
            parser.error("--halts needs --max-cycle")
        print("\n".join(str(c) for c in halt_cycles(args.seed, args.halts, args.max_cycle)))
        return

    if not args.out:
        parser.error("--out is required to write a program")
    max_body = CODE_LIMIT_BYTES // 4 - PROLOGUE_INSTRUCTIONS - EPILOGUE_INSTRUCTIONS
    if args.length > max_body:
        parser.error(f"--length must be at most {max_body} so the program fits below the debug ROM")
    with open(args.out, "w", newline="\n") as f:
        f.write(Generator(args.seed, args.length).program())


if __name__ == "__main__":
    sys.exit(main())
