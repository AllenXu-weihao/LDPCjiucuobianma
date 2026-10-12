# Build a functional Verilog model for the NanGate cells instantiated
# in the mapped netlist. Pin functions come from the Liberty file.
import pathlib
import re

ROOT = pathlib.Path(r"C:\Users\123\Desktop\LDPC_ICdesign")
LIB = ROOT / "libs" / "nangate45" / "NangateOpenCellLibrary_typical.lib"
NET = ROOT / "reports" / "dc_nangate45_36mhz" / "ldpc_asic_top_mapped.v"
OUT = ROOT / "libs" / "nangate45" / "NangateOpenCellLibrary_func.v"
GOLDEN = ROOT / "tb" / "tb_golden_xsim.csv"
EXPECT = ROOT / "tb" / "tb_saif_expect.vh"

SKIP = {
    "module", "endmodule", "input", "output", "inout", "wire", "reg",
    "assign", "tran", "supply0", "supply1", "begin", "end",
}


def cells_in_netlist(text):
    used = []
    seen = set()
    for line in text.splitlines():
        m = re.match(r"\s*([A-Za-z][A-Za-z0-9_]*)\s+\S+\s*\(", line)
        if not m:
            continue
        name = m.group(1)
        if name in SKIP or name.startswith("ldpc_"):
            continue
        if name not in seen:
            seen.add(name)
            used.append(name)
    return used


def brace_end(text, open_at):
    depth = 0
    i = open_at
    while i < len(text):
        c = text[i]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return i
        i += 1
    raise RuntimeError("unbalanced braces")


def cell_bodies(text):
    bodies = {}
    for m in re.finditer(r"\n\s*cell\s*\(([A-Za-z0-9_]+)\)\s*\{", text):
        open_at = text.find("{", m.start())
        end = brace_end(text, open_at)
        bodies[m.group(1)] = text[open_at + 1:end]
    return bodies


def tokenize(expr):
    s = expr.strip()
    if len(s) >= 2 and s[0] == '"' and s[-1] == '"':
        s = s[1:-1]
    tokens = []
    i = 0
    while i < len(s):
        c = s[i]
        if c.isspace():
            i += 1
            continue
        if c in "*&":
            tokens.append("AND")
            i += 1
            continue
        if c in "+|":
            tokens.append("|")
            i += 1
            continue
        if c in "()^!":
            tokens.append(c)
            i += 1
            continue
        if c == "'":
            tokens.append("POSTNOT")
            i += 1
            continue
        if c.isalnum() or c == "_":
            j = i + 1
            while j < len(s) and (s[j].isalnum() or s[j] == "_"):
                j += 1
            tokens.append(s[i:j])
            i = j
            continue
        raise RuntimeError(f"bad liberty expr {expr!r} at {c!r}")
    return tokens


def parse_expr(expr):
    tokens = tokenize(expr)

    def primary(i):
        if i >= len(tokens):
            raise RuntimeError(expr)
        t = tokens[i]
        if t == "!":
            node, i = primary(i + 1)
            return ("not", node), i
        if t == "(":
            node, i = parse_or(i + 1)
            if i >= len(tokens) or tokens[i] != ")":
                raise RuntimeError(expr)
            i += 1
        elif t in ("0", "1") or re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", t):
            node = t
            i += 1
        else:
            raise RuntimeError(f"{expr} token {t}")
        if i < len(tokens) and tokens[i] == "POSTNOT":
            node = ("not", node)
            i += 1
        return node, i

    def parse_and(i):
        node, i = primary(i)
        while i < len(tokens) and (
            tokens[i] == "AND" or tokens[i] in ("!", "(") or re.fullmatch(r"[A-Za-z0-9_]+", tokens[i])
        ):
            if tokens[i] == "AND":
                i += 1
            rhs, i = primary(i)
            node = ("and", node, rhs)
        return node, i

    def parse_xor(i):
        node, i = parse_and(i)
        while i < len(tokens) and tokens[i] == "^":
            rhs, i = parse_and(i + 1)
            node = ("xor", node, rhs)
        return node, i

    def parse_or(i):
        node, i = parse_xor(i)
        while i < len(tokens) and tokens[i] == "|":
            rhs, i = parse_xor(i + 1)
            node = ("or", node, rhs)
        return node, i

    node, i = parse_or(0)
    if i != len(tokens):
        raise RuntimeError(f"trailing {expr} {tokens[i:]}")
    return node


def emit(node, complement=None):
    if node == "0":
        return "1'b0"
    if node == "1":
        return "1'b1"
    if isinstance(node, str):
        if complement and node == complement:
            return "(~IQ)"
        return node
    op = node[0]
    if op == "not":
        return f"(~{emit(node[1], complement)})"
    sym = {"and": "&", "or": "|", "xor": "^"}[op]
    return f"({emit(node[1], complement)} {sym} {emit(node[2], complement)})"


def quoted_attr(body, name):
    m = re.search(rf"{name}\s*:\s*\"([^\"]*)\"", body)
    return m.group(1) if m else None


def pins_of(body):
    pins = []
    for m in re.finditer(r"(?:^|\n)\s*pin\s*\(([A-Za-z0-9_]+)\)\s*\{", body):
        open_at = body.find("{", m.start())
        end = brace_end(body, open_at)
        chunk = body[open_at + 1:end]
        direction = quoted_attr(chunk, "direction")
        if direction is None:
            dm = re.search(r"direction\s*:\s*([A-Za-z_]+)\s*;", chunk)
            direction = dm.group(1) if dm else None
        function = quoted_attr(chunk, "function")
        three = quoted_attr(chunk, "three_state")
        pins.append((m.group(1), direction, function, three))
    return pins


def seq_group(body, kind):
    m = re.search(rf"(?:^|\n)\s*{kind}\s*\(([^)]*)\)\s*\{{", body)
    if not m:
        return None
    open_at = body.find("{", m.start())
    end = brace_end(body, open_at)
    chunk = body[open_at + 1:end]
    names = [n.strip().strip('"') for n in m.group(1).split(",")]
    return {
        "vars": names,
        "body": chunk,
        "next": quoted_attr(chunk, "next_state") or quoted_attr(chunk, "data_in"),
        "clock": quoted_attr(chunk, "clocked_on") or quoted_attr(chunk, "enable"),
        "clear": quoted_attr(chunk, "clear"),
        "preset": quoted_attr(chunk, "preset"),
        "kind": kind,
    }


def edge(expr):
    expr = expr.strip()
    if expr.startswith("!"):
        return "negedge", expr[1:].strip()
    return "posedge", expr


def gen_module(name, body):
    pins = pins_of(body)
    ports = [(n, d) for n, d, f, t in pins if d in ("input", "output", "inout")]
    ff = seq_group(body, "ff")
    lat = seq_group(body, "latch")
    seq = ff or lat
    lines = [f"module {name} ("]
    lines.append("  " + ", ".join(n for n, _ in ports))
    lines.append(");")
    for n, d in ports:
        if d == "input":
            lines.append(f"  input {n};")
        elif d == "output":
            lines.append(f"  output {n};")
        else:
            lines.append(f"  inout {n};")

    if seq:
        state = seq["vars"][0]
        complement = seq["vars"][1] if len(seq["vars"]) > 1 else None
        lines.append(f"  reg {state};")
        lines.append(f"  initial {state} = 1'b0;")
        sens = []
        tests = []
        if seq["clear"]:
            kind, pin = edge(seq["clear"])
            sens.append(f"{kind} {pin}")
            tests.append((emit(parse_expr(seq["clear"])), "1'b0"))
        if seq["preset"]:
            kind, pin = edge(seq["preset"])
            sens.append(f"{kind} {pin}")
            tests.append((emit(parse_expr(seq["preset"])), "1'b1"))
        if not seq["clock"] or not seq["next"]:
            raise RuntimeError(f"{name} sequential missing clock/data")
        if seq["kind"] == "ff":
            kind, pin = edge(seq["clock"])
            sens.append(f"{kind} {pin}")
            header = " or ".join(sens)
            lines.append(f"  always @({header}) begin")
            for cond, val in tests:
                kw = "if" if cond == tests[0][0] and tests.index((cond, val)) == 0 else "else if"
                lines.append(f"    {kw} ({cond}) {state} <= {val};")
            nxt = emit(parse_expr(seq["next"]))
            if tests:
                lines.append(f"    else {state} <= {nxt};")
            else:
                lines.append(f"    {state} <= {nxt};")
            lines.append("  end")
        else:
            en = emit(parse_expr(seq["clock"]))
            lines.append(f"  always @(*) begin")
            lines.append(f"    if ({en}) {state} = {emit(parse_expr(seq['next']))};")
            lines.append("  end")
        for n, d, function, three in pins:
            if d != "output":
                continue
            if three:
                raise RuntimeError(f"{name} three_state")
            if not function:
                raise RuntimeError(f"{name} pin {n} has no function")
            lines.append(f"  assign {n} = {emit(parse_expr(function), complement)};")
    else:
        for n, d, function, three in pins:
            if d != "output":
                continue
            if three or not function:
                raise RuntimeError(f"{name} pin {n} unsupported")
            lines.append(f"  assign {n} = {emit(parse_expr(function))};")
    lines.append("endmodule")
    lines.append("")
    return "\n".join(lines)


def write_expect():
    # Final iteration of each frame in the RTL golden (iter == 6).
    rows = {}
    text = GOLDEN.read_text(encoding="utf-8")
    for line in text.splitlines()[1:]:
        parts = line.split(",")
        if len(parts) < 43:
            continue
        frame = int(parts[0])
        it = int(parts[1])
        if it != 6:
            continue
        posts = [int(x) & 0x3F for x in parts[2:40]]
        bits = 0
        for i, v in enumerate(posts):
            bits |= v << (6 * i)
        rows[frame] = (bits, int(parts[40]), int(parts[41]), int(parts[42]))
    if len(rows) != 20:
        raise RuntimeError(f"expected 20 final rows, got {len(rows)}")
    out = ["// final posterior/hard/syndrome of the 20-frame golden, iter 6"]
    for f in range(20):
        post, hard, syn, synw = rows[f]
        out.append(f"localparam [227:0] EXP_POST_{f} = 228'h{post:057x};")
        out.append(f"localparam [37:0] EXP_HARD_{f} = 38'd{hard};")
        out.append(f"localparam [12:0] EXP_SYN_{f} = 13'd{syn};")
        out.append(f"localparam [3:0] EXP_SYNW_{f} = 4'd{synw};")
    out.append("function [227:0] exp_post;")
    out.append("  input integer f;")
    out.append("  begin")
    out.append("    case (f)")
    for f in range(20):
        out.append(f"      {f}: exp_post = EXP_POST_{f};")
    out.append("      default: exp_post = {228{1'bx}};")
    out.append("    endcase")
    out.append("  end")
    out.append("endfunction")
    out.append("function [37:0] exp_hard;")
    out.append("  input integer f;")
    out.append("  begin")
    out.append("    case (f)")
    for f in range(20):
        out.append(f"      {f}: exp_hard = EXP_HARD_{f};")
    out.append("      default: exp_hard = {38{1'bx}};")
    out.append("    endcase")
    out.append("  end")
    out.append("endfunction")
    out.append("function [12:0] exp_syn;")
    out.append("  input integer f;")
    out.append("  begin")
    out.append("    case (f)")
    for f in range(20):
        out.append(f"      {f}: exp_syn = EXP_SYN_{f};")
    out.append("      default: exp_syn = {13{1'bx}};")
    out.append("    endcase")
    out.append("  end")
    out.append("endfunction")
    out.append("function [3:0] exp_synw;")
    out.append("  input integer f;")
    out.append("  begin")
    out.append("    case (f)")
    for f in range(20):
        out.append(f"      {f}: exp_synw = EXP_SYNW_{f};")
    out.append("      default: exp_synw = {4{1'bx}};")
    out.append("    endcase")
    out.append("  end")
    out.append("endfunction")
    EXPECT.write_text("\n".join(out) + "\n", encoding="utf-8")


def main():
    net = NET.read_text(encoding="utf-8", errors="replace")
    used = cells_in_netlist(net)
    lib = LIB.read_text(encoding="utf-8", errors="replace")
    bodies = cell_bodies(lib)
    missing = [c for c in used if c not in bodies]
    if missing:
        raise SystemExit("missing cells: " + " ".join(missing))
    parts = [
        "// Functional models generated from NangateOpenCellLibrary_typical.lib",
        "// Simulation only. Sequential cells initialize to 0.",
        "`timescale 1ns/1ps",
        "",
    ]
    for name in used:
        try:
            parts.append(gen_module(name, bodies[name]))
        except Exception as exc:
            raise RuntimeError(f"{name}: {exc}") from exc
    OUT.write_text("\n".join(parts), encoding="utf-8")
    write_expect()
    print(f"CELLS {len(used)}")
    print(" ".join(used))
    print(f"WROTE {OUT}")
    print(f"WROTE {EXPECT}")


if __name__ == "__main__":
    main()
