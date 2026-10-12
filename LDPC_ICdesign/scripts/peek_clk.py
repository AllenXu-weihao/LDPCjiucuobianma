from pathlib import Path
v = Path(r"C:\Users\123\Desktop\LDPC_ICdesign\reports\dc_nangate45_36mhz\sim\ldpc_asic_36mhz.vcd")
n = 0
with v.open(encoding="utf-8", errors="replace") as f:
    for line in f:
        if "$var" in line and "clk" in line:
            print(line.rstrip()[:200])
            n += 1
            if n >= 12:
                break
print("shown", n)
