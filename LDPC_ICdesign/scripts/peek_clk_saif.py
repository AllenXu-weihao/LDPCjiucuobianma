from pathlib import Path
p = Path(r"C:\Users\123\Desktop\LDPC_ICdesign\reports\dc_nangate45_36mhz\ldpc_asic_36mhz.saif")
n = 0
with p.open(encoding="utf-8") as f:
    for line in f:
        if "(clk " in line:
            print(line.strip()[:220])
            n += 1
            if n >= 6:
                break
print("shown", n)
