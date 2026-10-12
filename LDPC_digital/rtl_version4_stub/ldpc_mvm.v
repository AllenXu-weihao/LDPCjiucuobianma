// ============================================================================
//  ldpc_mvm —— 【STUB 版 · 仅用于「矩阵乘能耗差值」实验，功能不正确】
// ----------------------------------------------------------------------------
//  这不是可用的解码器。它与 rtl_version4/ldpc_mvm.v 的端口、模块名、状态
//  寄存器结构完全一致，只把「运算逻辑」整块拿掉，用来做差值实验：
//
//      综合 A = rtl_version4       (真 mvm：249 个稀疏加法器 + 饱和)
//      综合 B = rtl_version4_stub  (本文件：同样 798 个快照 FF，0 个加法器)
//      ΔP = SAIF 动态功耗(A) − SAIF 动态功耗(B) = 矩阵乘那 249 个加法器的账
//
//  两次综合除本文件外，RTL / 约束文件 / 综合策略 / 频率全部相同，
//  所以差值只能来自本模块内部的运算逻辑（及其拖动的布线电容）。
//
//  ── 保留了什么（为了让差值"干净"）──────────────────────────────────────
//    · req_q / stage_q 握手寄存器         —— 下游 decoder 的时序骨架不变
//    · x[0:132] 输入快照（133×6 = 798 FF）—— 上游 decoder 看到的负载不变，
//                                             且 FF 数量与真版一致，差值里
//                                             不混入寄存器增减的影响
//    · 输出仍是 6-bit LLR 量级的数据       —— 下游翻转率的量级保持相近
//
//  ── 拿掉了什么（这就是要测的账）─────────────────────────────────────────
//    · A2 的 154 个加法器（边 0..93 每条 2 加；边 94 = p12 度 1，直通 0 个）
//    · A5 的  95 个加法器（逐位 β 累加）
//    · 全部 sat_clip 饱和逻辑（比较器 + 选择器）
//    合计 249 个加法器 + 饱和电路 → 换成一组选线（纯重接线）
//
//  ── 输出映射（替代原来的加法树）─────────────────────────────────────────
//    A2 模式（stage_q=0）：第 k 段 ← x[k]         （直接取 β 快照）
//    A5 模式（stage_q=1）：第 k 段 ← x[95+k%38]   （直接取 lch 快照，循环复用）
//    两种模式都只在 6-bit 输入之间做「选线」，每位代价 = 1 个 2:1 MUX
//    （570 位 ≈ 285 个 LUT6，占全片 ~5%，判读时需从差值中扣除，见 README）
//
//  写法说明：这里刻意采用与真版 ldpc_mvm.v 完全相同的结构 ——
//    「单 always @(*) 块内 95 行逐段常数索引赋值」，不做任何循环 / generate。
//    原因：XSim 2018.3 对「变量做 LHS 向量位选」的行为仿真存在错位问题
//    （ldpc_syndrome.v 曾整片错位），常数索引是唯一在 XSim 与综合器下
//    语义完全一致的写法。
// ============================================================================
`timescale 1ns / 1ps

module ldpc_mvm #(
    parameter integer W = 6
) (
    input  wire             clk,
    input  wire             ce,
    input  wire             rst_n,
    input  wire             request_valid,
    input  wire             stage_a5,
    input  wire [133*W-1:0] mvm_input,
    output reg              mvm_valid,
    output reg  [95*W-1:0]  mvm_data
);

    integer i;
    reg signed [W-1:0] x [0:132];   // 与真版同宽同深：798 个 FF
    reg req_q;
    reg stage_q;

    // ---- 握手 + 输入快照：与 rtl_version4/ldpc_mvm.v 完全一致 ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            req_q   <= 1'b0;
            stage_q <= 1'b0;
            for (i = 0; i < 133; i = i + 1)
                x[i] <= {W{1'b0}};
        end else if (ce) begin
            req_q <= request_valid;
            if (request_valid) begin
                stage_q <= stage_a5;
                for (i = 0; i < 133; i = i + 1)
                    x[i] <= mvm_input[i*W +: W];
            end
        end
    end

    // ---- 输出：95 段选线（无加减、无饱和）----
    // 逐段对应真版里的 mvm_data[k*W +: W] = sat_clip(...)，这里换成三目选线。
    always @(*) begin
        mvm_valid = req_q;
        mvm_data[0*W +: W] = stage_q ? x[95] : x[0];
        mvm_data[1*W +: W] = stage_q ? x[96] : x[1];
        mvm_data[2*W +: W] = stage_q ? x[97] : x[2];
        mvm_data[3*W +: W] = stage_q ? x[98] : x[3];
        mvm_data[4*W +: W] = stage_q ? x[99] : x[4];
        mvm_data[5*W +: W] = stage_q ? x[100] : x[5];
        mvm_data[6*W +: W] = stage_q ? x[101] : x[6];
        mvm_data[7*W +: W] = stage_q ? x[102] : x[7];
        mvm_data[8*W +: W] = stage_q ? x[103] : x[8];
        mvm_data[9*W +: W] = stage_q ? x[104] : x[9];
        mvm_data[10*W +: W] = stage_q ? x[105] : x[10];
        mvm_data[11*W +: W] = stage_q ? x[106] : x[11];
        mvm_data[12*W +: W] = stage_q ? x[107] : x[12];
        mvm_data[13*W +: W] = stage_q ? x[108] : x[13];
        mvm_data[14*W +: W] = stage_q ? x[109] : x[14];
        mvm_data[15*W +: W] = stage_q ? x[110] : x[15];
        mvm_data[16*W +: W] = stage_q ? x[111] : x[16];
        mvm_data[17*W +: W] = stage_q ? x[112] : x[17];
        mvm_data[18*W +: W] = stage_q ? x[113] : x[18];
        mvm_data[19*W +: W] = stage_q ? x[114] : x[19];
        mvm_data[20*W +: W] = stage_q ? x[115] : x[20];
        mvm_data[21*W +: W] = stage_q ? x[116] : x[21];
        mvm_data[22*W +: W] = stage_q ? x[117] : x[22];
        mvm_data[23*W +: W] = stage_q ? x[118] : x[23];
        mvm_data[24*W +: W] = stage_q ? x[119] : x[24];
        mvm_data[25*W +: W] = stage_q ? x[120] : x[25];
        mvm_data[26*W +: W] = stage_q ? x[121] : x[26];
        mvm_data[27*W +: W] = stage_q ? x[122] : x[27];
        mvm_data[28*W +: W] = stage_q ? x[123] : x[28];
        mvm_data[29*W +: W] = stage_q ? x[124] : x[29];
        mvm_data[30*W +: W] = stage_q ? x[125] : x[30];
        mvm_data[31*W +: W] = stage_q ? x[126] : x[31];
        mvm_data[32*W +: W] = stage_q ? x[127] : x[32];
        mvm_data[33*W +: W] = stage_q ? x[128] : x[33];
        mvm_data[34*W +: W] = stage_q ? x[129] : x[34];
        mvm_data[35*W +: W] = stage_q ? x[130] : x[35];
        mvm_data[36*W +: W] = stage_q ? x[131] : x[36];
        mvm_data[37*W +: W] = stage_q ? x[132] : x[37];
        mvm_data[38*W +: W] = stage_q ? x[95] : x[38];
        mvm_data[39*W +: W] = stage_q ? x[96] : x[39];
        mvm_data[40*W +: W] = stage_q ? x[97] : x[40];
        mvm_data[41*W +: W] = stage_q ? x[98] : x[41];
        mvm_data[42*W +: W] = stage_q ? x[99] : x[42];
        mvm_data[43*W +: W] = stage_q ? x[100] : x[43];
        mvm_data[44*W +: W] = stage_q ? x[101] : x[44];
        mvm_data[45*W +: W] = stage_q ? x[102] : x[45];
        mvm_data[46*W +: W] = stage_q ? x[103] : x[46];
        mvm_data[47*W +: W] = stage_q ? x[104] : x[47];
        mvm_data[48*W +: W] = stage_q ? x[105] : x[48];
        mvm_data[49*W +: W] = stage_q ? x[106] : x[49];
        mvm_data[50*W +: W] = stage_q ? x[107] : x[50];
        mvm_data[51*W +: W] = stage_q ? x[108] : x[51];
        mvm_data[52*W +: W] = stage_q ? x[109] : x[52];
        mvm_data[53*W +: W] = stage_q ? x[110] : x[53];
        mvm_data[54*W +: W] = stage_q ? x[111] : x[54];
        mvm_data[55*W +: W] = stage_q ? x[112] : x[55];
        mvm_data[56*W +: W] = stage_q ? x[113] : x[56];
        mvm_data[57*W +: W] = stage_q ? x[114] : x[57];
        mvm_data[58*W +: W] = stage_q ? x[115] : x[58];
        mvm_data[59*W +: W] = stage_q ? x[116] : x[59];
        mvm_data[60*W +: W] = stage_q ? x[117] : x[60];
        mvm_data[61*W +: W] = stage_q ? x[118] : x[61];
        mvm_data[62*W +: W] = stage_q ? x[119] : x[62];
        mvm_data[63*W +: W] = stage_q ? x[120] : x[63];
        mvm_data[64*W +: W] = stage_q ? x[121] : x[64];
        mvm_data[65*W +: W] = stage_q ? x[122] : x[65];
        mvm_data[66*W +: W] = stage_q ? x[123] : x[66];
        mvm_data[67*W +: W] = stage_q ? x[124] : x[67];
        mvm_data[68*W +: W] = stage_q ? x[125] : x[68];
        mvm_data[69*W +: W] = stage_q ? x[126] : x[69];
        mvm_data[70*W +: W] = stage_q ? x[127] : x[70];
        mvm_data[71*W +: W] = stage_q ? x[128] : x[71];
        mvm_data[72*W +: W] = stage_q ? x[129] : x[72];
        mvm_data[73*W +: W] = stage_q ? x[130] : x[73];
        mvm_data[74*W +: W] = stage_q ? x[131] : x[74];
        mvm_data[75*W +: W] = stage_q ? x[132] : x[75];
        mvm_data[76*W +: W] = stage_q ? x[95] : x[76];
        mvm_data[77*W +: W] = stage_q ? x[96] : x[77];
        mvm_data[78*W +: W] = stage_q ? x[97] : x[78];
        mvm_data[79*W +: W] = stage_q ? x[98] : x[79];
        mvm_data[80*W +: W] = stage_q ? x[99] : x[80];
        mvm_data[81*W +: W] = stage_q ? x[100] : x[81];
        mvm_data[82*W +: W] = stage_q ? x[101] : x[82];
        mvm_data[83*W +: W] = stage_q ? x[102] : x[83];
        mvm_data[84*W +: W] = stage_q ? x[103] : x[84];
        mvm_data[85*W +: W] = stage_q ? x[104] : x[85];
        mvm_data[86*W +: W] = stage_q ? x[105] : x[86];
        mvm_data[87*W +: W] = stage_q ? x[106] : x[87];
        mvm_data[88*W +: W] = stage_q ? x[107] : x[88];
        mvm_data[89*W +: W] = stage_q ? x[108] : x[89];
        mvm_data[90*W +: W] = stage_q ? x[109] : x[90];
        mvm_data[91*W +: W] = stage_q ? x[110] : x[91];
        mvm_data[92*W +: W] = stage_q ? x[111] : x[92];
        mvm_data[93*W +: W] = stage_q ? x[112] : x[93];
        mvm_data[94*W +: W] = stage_q ? x[113] : x[94];
    end

endmodule
