function matlab_gold_batch()
%MATLAB_GOLD_BATCH 自包含 MATLAB 母源金标：deployed 流程 + multivalue 矩阵。
% 不依赖 ldpc_fpga_package.mat（其导出需要外部 deployment 文件）。
% 输入: sim_v3/vectors_real.csv   (F x 38 真实LLR)
%       sim_v3/graph_edges.csv    (95 x 2: bit_index, check_index, 0-based)
%       sim_v3/H_matrix.csv       (13 x 38)
%       LDPC_matlab/LDPC/matrices/ldpc_A2_multivalue.csv (133x95)
%       LDPC_matlab/LDPC/matrices/ldpc_A5_multivalue.csv (133x38)
% 输出: sim_v3/matlab_gold_sws.csv  (F x 6 每迭代伴随式重量)
%       sim_v3/matlab_gold_hard.csv (F x 38 最终硬判决)
here    = fileparts(mfilename('fullpath'));
digital = fileparts(here);
mats    = fullfile(digital, '..', 'LDPC_matlab', 'LDPC', 'matrices');
addpath(fullfile(digital, '..', 'LDPC_matlab', 'LDPC'));

E = readmatrix(fullfile(here, 'graph_edges.csv'));      % (95,2) 0-based
Hm = readmatrix(fullfile(here, 'H_matrix.csv'));        % (13,38)
A2m = readmatrix(fullfile(mats, 'ldpc_A2_multivalue.csv'));
A5m = readmatrix(fullfile(mats, 'ldpc_A5_multivalue.csv'));
assert(all(size(A2m) == [133 95]) && all(size(A5m) == [133 38]), 'matrix size');

% byCheck{c+1}: 校验 c 的边列表(1-based, 升序=Python/RTL 顺序)
% CSV 第 r 行 = 0-based 边 r-1，故行号即 1-based 边号，不再 +1
byCheck = cell(1, 13);
for c = 0:12
    byCheck{c+1} = find(E(:,2) == c)';
end
% edgeWeights(e+1): A5 第 e 行(0-based)唯一非零元 = 该边被吸收的边权
edgeWeights = zeros(1, 95);
bitOfEdge = E(:,1)';                     % 0-based
for e = 0:94
    row = A5m(e+1, :);
    nz = find(row);
    assert(numel(nz) == 1, 'A5 edge row %d must have exactly one nonzero', e);
    assert(nz(1) == bitOfEdge(e+1) + 1, 'A5 edge %d points to wrong bit', e);
    edgeWeights(e+1) = row(nz(1));
end
fprintf('edgeWeights: min=%g max=%g (expect 0.5)\n', min(edgeWeights), max(edgeWeights));

V = readmatrix(fullfile(here, 'vectors_real.csv'));
F = size(V, 1);
sws  = zeros(F, 6);
hard = zeros(F, 38);
for f = 1:F
    Lch = V(f, :);
    betaInput = zeros(1, 95);
    sw = zeros(1, 6);
    hb = zeros(1, 38);
    for it = 1:6
        alpha = [betaInput, Lch] * A2m;
        betaRaw = ldpc_check_node_minsum_fpga(alpha, byCheck);
        effectiveRaw = min(max(edgeWeights .* betaRaw, -50), 50);
        active = edgeWeights ~= 0;
        betaInput = zeros(1, 95);
        betaInput(active) = effectiveRaw(active) ./ edgeWeights(active);
        posterior = min(max([betaInput, Lch] * A5m, -50), 50);
        hb = double(posterior < 0);
        sw(it) = nnz(mod(Hm * hb', 2));
    end
    sws(f, :) = sw;
    hard(f, :) = hb;
end
writematrix(sws,  fullfile(here, 'matlab_gold_sws.csv'));
writematrix(hard, fullfile(here, 'matlab_gold_hard.csv'));
fprintf('matlab gold done: %d frames\n', F);
end
