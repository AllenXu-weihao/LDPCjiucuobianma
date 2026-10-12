# Stream a gate-level VCD into a backward SAIF for Design Compiler.
# The recording window is the $dumpon .. $dumpoff pair in the VCD.
import pathlib
import re

VCD = pathlib.Path(r"C:\Users\123\Desktop\LDPC_ICdesign\reports\dc_nangate45_36mhz\sim\ldpc_asic_36mhz.vcd")
SAIF = pathlib.Path(r"C:\Users\123\Desktop\LDPC_ICdesign\reports\dc_nangate45_36mhz\ldpc_asic_36mhz.saif")
NET = pathlib.Path(r"C:\Users\123\Desktop\LDPC_ICdesign\reports\dc_nangate45_36mhz\ldpc_asic_top_mapped.v")
NET_SAIF = pathlib.Path(r"C:\Users\123\Desktop\LDPC_ICdesign\reports\dc_nangate45_36mhz\ldpc_asic_top_mapped_saif.v")


def timescale_to_ns(token):
    num = ""
    unit = ""
    for ch in token.replace(" ", ""):
        if ch.isdigit() or ch == ".":
            num += ch
        elif ch.isalpha():
            unit += ch
    scale = float(num) if num else 1.0
    mult = {"s": 1e9, "ms": 1e6, "us": 1e3, "ns": 1.0, "ps": 1e-3, "fs": 1e-6}[unit.lower()]
    return scale * mult


def sanitize(name):
    name = name.strip()
    if name.startswith("\\"):
        name = name[1:].strip()
    name = name.replace("/", "_").replace("[", "_").replace("]", "")
    if not name or not (name[0].isalpha() or name[0] == "_"):
        name = "n_" + name
    return name


def saif_name(name):
    return sanitize(name)


def add_time(info, dt):
    if dt <= 0:
        return
    val = info["val"]
    if val == "1":
        info["t1"] += dt
    elif val == "0":
        info["t0"] += dt
    else:
        info["tx"] += dt


def main():
    id_info = {}  # vcd id -> list of net records (aliases share an id)
    stack = []
    timescale_ns = None
    want_timescale = False
    in_defs = True
    recording = False
    window_start = None
    window_end = None
    cur_time = 0

    with VCD.open("r", encoding="utf-8", errors="replace") as fh:
        for raw in fh:
            line = raw.strip()
            if not line:
                continue
            if want_timescale:
                if line.startswith("$end"):
                    want_timescale = False
                    continue
                timescale_ns = timescale_to_ns(line.split()[0])
                want_timescale = False
                continue
            if in_defs:
                if line.startswith("$timescale"):
                    rest = line[len("$timescale"):].replace("$end", "").strip()
                    if rest:
                        timescale_ns = timescale_to_ns(rest.split()[0])
                    else:
                        want_timescale = True
                elif line.startswith("$scope"):
                    stack.append(line.split()[2])
                elif line.startswith("$upscope"):
                    if stack:
                        stack.pop()
                elif line.startswith("$var"):
                    bits = line.split()
                    width = int(bits[2])
                    ident = bits[3]
                    if bits[4].startswith("\\"):
                        name = line.split(None, 4)[4]
                        name = name.rsplit("$end", 1)[0].strip()
                    else:
                        name = bits[4]
                    if width == 1:
                        rec = {
                            "path": tuple(stack),
                            "name": name,
                            "val": "x",
                            "since": None,
                            "t0": 0,
                            "t1": 0,
                            "tx": 0,
                            "tc": 0,
                        }
                        id_info.setdefault(ident, []).append(rec)
                elif line.startswith("$enddefinitions"):
                    in_defs = False
                continue

            if line.startswith("#"):
                cur_time = int(line[1:])
                continue
            if line.startswith("$dumpon"):
                recording = True
                window_start = cur_time
                for group in id_info.values():
                    for info in group:
                        info["since"] = cur_time
                continue
            if line.startswith("$dumpoff"):
                if recording:
                    for group in id_info.values():
                        for info in group:
                            if info["since"] is not None:
                                add_time(info, cur_time - info["since"])
                                info["since"] = None
                    window_end = cur_time
                recording = False
                continue
            if line.startswith("$"):
                continue
            if line[0] in "01xzXZ":
                val = line[0].lower()
                group = id_info.get(line[1:])
                if not group:
                    continue
                for info in group:
                    if recording and info["since"] is not None:
                        add_time(info, cur_time - info["since"])
                        old = info["val"]
                        if old in "01" and val in "01" and old != val:
                            info["tc"] += 1
                        info["since"] = cur_time
                    info["val"] = val

    if recording and window_start is not None:
        for group in id_info.values():
            for info in group:
                if info["since"] is not None:
                    add_time(info, cur_time - info["since"])
        window_end = cur_time
    if window_start is None or window_end is None:
        raise SystemExit("no $dumpon/$dumpoff window in VCD")
    if timescale_ns is None:
        timescale_ns = 1.0

    duration_units = window_end - window_start
    print(f"TIMESCALE_NS_PER_UNIT={timescale_ns}")
    print(f"WINDOW_UNITS={duration_units}")
    print(f"DURATION_NS={duration_units * timescale_ns}")
    flat = [info for group in id_info.values() for info in group]
    print(f"IDS={len(id_info)} NETS={len(flat)}")
    print(f"TOGGLED={sum(1 for n in flat if n['tc'])}")

    tree = {}
    for info in flat:
        node = tree
        for scope in info["path"]:
            node = node.setdefault(scope, {})
        node.setdefault("__nets__", []).append(info)

    def emit(node, indent, out):
        pad = "  " * indent
        nets_here = node.get("__nets__", [])
        if nets_here:
            out.append(f"{pad}(NET")
            for info in nets_here:
                out.append(
                    f"{pad}  ({saif_name(info['name'])} "
                    f"(T0 {info['t0']}) (T1 {info['t1']}) (TX {info['tx']}) "
                    f"(TC {info['tc']}) (IG 0))"
                )
            out.append(f"{pad})")
        for scope, child in node.items():
            if scope == "__nets__":
                continue
            out.append(f"{pad}(INSTANCE {saif_name(scope)}")
            emit(child, indent + 1, out)
            out.append(f"{pad})")

    body = []
    design = tree.get("tb_saif_asic_gate", {}).get("dut", tree)
    body.append("  (INSTANCE ldpc_asic_top_W6_DEPLOYED1")
    emit(design, 2, body)
    body.append("  )")
    text = "\n".join([
        "(SAIFILE",
        "(SAIFVERSION \"2.0\")",
        "(DIRECTION \"backward\")",
        "(DESIGN \"ldpc_asic_top_W6_DEPLOYED1\")",
        "(DATE \"2026-10-12\")",
        "(VENDOR \"local\")",
        "(PROGRAM_NAME \"vcd2saif\")",
        "(VERSION \"1\")",
        "(DIVIDER .)",
        "(TIMESCALE 1 ps)",
        f"(DURATION {duration_units})",
        *body,
        ")",
        "",
    ])
    SAIF.write_text(text, encoding="utf-8")
    print(f"WROTE {SAIF} bytes={SAIF.stat().st_size}")
    rewrite_netlist()


def rewrite_netlist():
    text = NET.read_text(encoding="utf-8", errors="replace")
    seen = {}

    def repl(match):
        raw = match.group(1)
        new = sanitize(raw)
        prev = seen.get(new)
        if prev is not None and prev != raw:
            raise SystemExit(f"name collision {raw} vs {prev} -> {new}")
        seen[new] = raw
        return new

    rewritten = re.sub(r"\\(\S+)", repl, text)
    NET_SAIF.write_text(rewritten, encoding="utf-8")
    print(f"REWROTE {NET_SAIF} escaped={len(seen)}")


if __name__ == "__main__":
    main()
