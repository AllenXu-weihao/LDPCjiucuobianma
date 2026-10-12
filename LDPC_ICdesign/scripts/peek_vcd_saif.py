from pathlib import Path

vcd = Path(r"C:\Users\123\Desktop\LDPC_ICdesign\reports\dc_nangate45_36mhz\sim\ldpc_asic_36mhz.vcd")
net = Path(r"C:\Users\123\Desktop\LDPC_ICdesign\reports\dc_nangate45_36mhz\ldpc_asic_top_mapped.v")

print("--- VCD header scopes ---")
n = 0
with vcd.open(encoding="utf-8", errors="replace") as f:
    for i, line in enumerate(f):
        s = line.strip()
        if s.startswith("$scope") or s.startswith("$timescale") or s.startswith("$enddefinitions"):
            print(i, s[:160])
            n += 1
            if n > 30:
                break

print("--- dumpon context ---")
with vcd.open(encoding="utf-8", errors="replace") as f:
    prev = []
    for i, line in enumerate(f):
        if "$dumpon" in line:
            print("at", i)
            for p in prev[-8:]:
                print(p[:160])
            print(line.rstrip()[:160])
            for _ in range(12):
                print(next(f).rstrip()[:160])
            break
        prev.append(f"{i}:{line.rstrip()}")
        if len(prev) > 8:
            prev.pop(0)

print("--- netlist u_core ---")
with net.open(encoding="utf-8", errors="replace") as f:
    hits = 0
    for i, line in enumerate(f, 1):
        if "u_core" in line or "u_dec" in line or "u_mvm" in line:
            if "ldpc_" in line or "INSTANCE" in line or line.strip().startswith("ldpc") or " u_" in line:
                print(i, line.rstrip()[:200])
                hits += 1
                if hits > 20:
                    break
