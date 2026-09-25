# LDPC MATLAB 母源导读

**地位：MATLAB 是金标、母源、出发点。**  
Python、Verilog、RRAM 布局只能等价实现或硬件映射，数值或握手对不上时，以本目录 `LDPC/` 里的 `.m` 为准，而不是反过来改 MATLAB 去迁就实现。

本文把 **7 份 MATLAB 原文完整贴出**，并按执行位置做导读。源码路径：`LDPC_matlab/LDPC/`。同目录 HTML：`LDPC_MATLAB母源导读.html`。

---

## 0. 母源清单（执行位置）

| 文件 | 作用 | 执行位置 |
|------|------|----------|
| `build_ldpc_folder.m` | 导出矩阵并运行两条 CPU 自检路径 | 离线 MATLAB |
| `export_ldpc_matrices.m` | 从部署包导出 A2/A5 全 1 版和多值版 | 离线 MATLAB |
| `ldpc_fpga_init.m` | 初始化 FPGA 状态、迭代次数和 95 个 beta 寄存器 | FPGA 控制参考 |
| `ldpc_fpga_step.m` | 译码状态机：A2、Min-Sum、A5、判决和迭代 | FPGA 控制参考 |
| `ldpc_check_node_minsum_fpga.m` | 校验节点符号积、最小值、次小值 | FPGA 数字逻辑 |
| `ldpc_array_mvm.m` | `x × A` 的软件阵列接口 | 上板后替换为 HE-100 接口 |
| `run_ldpc_fpga_example.m` | request/valid 顶层调用范例 | MATLAB 验证平台 |

冻结码：`N=38`，`K=25`，`M=13`，边数 `E=95`。  
乘法约定写在包里：`row output = row input * matrix`，即 **`y = x * A`**，A2 为 133×95，A5 为 133×38。

```text
133 维输入 = 95 个边消息 beta + 38 个信道 LLR
A2: 133×95  → 95 个 alpha（变量节点外信息）
数字 Min-Sum → 95 个 betaRaw（校验节点）
A5: 133×38  → 38 个后验 LLR
硬判决 bit = (posterior < 0)，再算 nnz(H*bits mod 2)
```

`baseline`：A2/A5 有效元全为 1。  
`deployed`：同尺寸，消息行可含 0.5，信道行仍为 1。边权不另开 95×95 阵列。

---

## 1. `build_ldpc_folder.m` — 离线一键入口

### 1.1 原文

```matlab
function info = build_ldpc_folder()
%BUILD_LDPC_FOLDER 一键入口：导出四个矩阵并验证全1/多值两条FPGA路径。
info=export_ldpc_matrices();
baseline=run_ldpc_fpga_example('baseline',2); %#ok<NASGU>
deployed=run_ldpc_fpga_example('deployed',2); %#ok<NASGU>
fprintf('[LDPC-FPGA] Standalone folder build and self-test passed.\n');
end
```

### 1.2 导读

- 不上板。只证明：**导出的包能被状态机跑通**。
- 先 `export_ldpc_matrices` 写出 `matrices/`，再各跑 2 轮 `baseline` / `deployed`。
- 自检失败应停在 MATLAB，不要用残缺矩阵去烧 RRAM 或综合 Verilog。

---

## 2. `export_ldpc_matrices.m` — 矩阵母源如何生成

### 2.1 原文

```matlab
function info = export_ldpc_matrices(outputDir,deploymentFile)
%EXPORT_LDPC_MATRICES 导出LDPC两套同尺寸忆阻器矩阵。
% 全1版：A2=133x95，A5=133x38，所有有效连接均为1。
% 多值版：尺寸完全不变，把95个校验边权吸收到A2/A5前95个消息输入行；
%         后38个本地信道LLR输入行仍为1。

here = fileparts(mfilename('fullpath'));
projectRoot = fileparts(fileparts(here));
if nargin<1 || isempty(outputDir), outputDir=fullfile(here,'matrices'); end
if nargin<2 || isempty(deploymentFile)
    deploymentFile=fullfile(projectRoot,'model','deployment', ...
        'five_task_deployment.mat');
end
assert(isfile(deploymentFile),'Deployment file not found: %s',deploymentFile);
if ~isfolder(outputDir), mkdir(outputDir); end

s=load(deploymentFile,'deployment'); d=s.deployment;
base=d.base{3}; deployed=d.trained{3};
A2_all_one=operand(base.matrix,'A2','G2');
A5_all_one=operand(base.matrix,'A5','G5');
assert(all(nonzeros(A2_all_one)==1)&&all(nonzeros(A5_all_one)==1), ...
    'LDPC baseline graph operands must be one on every active edge.');

edgeCount=base.matrix.meta.messageStateCount;
checkScale=full(double(deployed.cfg.ldpcCheckScale(:).'));
if isscalar(checkScale), checkScale=repmat(checkScale,1,edgeCount); end
assert(numel(checkScale)==edgeCount&&all(isfinite(checkScale)), ...
    'Expected one finite check scale per LDPC edge.');
edgeScaleMatrix=spdiags(checkScale(:),0,edgeCount,edgeCount);

% 原算法先得到 betaEffective=edgeScale*betaRaw，再送入下一轮A2和本轮A5。
% 根据结合律，把edgeScale左乘到A2/A5的前edgeCount行：
% betaRaw*(edgeScale*A_message) == betaEffective*A_message。
% 因而多值矩阵仍保持与全1矩阵完全相同的物理规模和端口地址。
A2_multivalue=[edgeScaleMatrix*A2_all_one(1:edgeCount,:); ...
    A2_all_one(edgeCount+1:end,:)];
A5_multivalue=[edgeScaleMatrix*A5_all_one(1:edgeCount,:); ...
    A5_all_one(edgeCount+1:end,:)];
assert(isequal(size(A2_multivalue),size(A2_all_one))&& ...
    isequal(size(A5_multivalue),size(A5_all_one)), ...
    'Absorbing edge weights must not change A2/A5 dimensions.');

ldpcPackage=struct();
ldpcPackage.equation='row output = row input * matrix';
ldpcPackage.allOne=struct('A2',A2_all_one,'A5',A5_all_one);
deployedLevels=unique(nonzeros([A2_multivalue(:);A5_multivalue(:)])).';
ldpcPackage.multivalue=struct('A2',A2_multivalue, ...
    'A5',A5_multivalue,'edgeWeights',checkScale, ...
    'levels',deployedLevels);
ldpcPackage.graph=struct('H',base.matrix.H,'byCheck',{base.matrix.byCheck}, ...
    'N',size(base.matrix.H,2),'M',size(base.matrix.H,1), ...
    'K',size(base.matrix.H,2)-size(base.matrix.H,1), ...
    'edgeCount',edgeCount);
ldpcPackage.control=struct( ...
    'channelScale',deployed.cfg.ldpcChannelScale, ...
    'alphaBetaScale',deployed.cfg.ldpcBetaToAlphaScale, ...
    'checkOffset',deployed.cfg.ldpcCheckOffset, ...
    'posteriorBetaScale',deployed.cfg.ldpcPosteriorBetaScale, ...
    'posteriorChannelScale',deployed.cfg.ldpcPosteriorChannelScale, ...
    'damping',deployed.cfg.ldpcDamp, ...
    'llrClip',deployed.cfg.ldpcLlrClip);
ldpcPackage.metadata=struct('schemaVersion','standalone-ldpc-fpga-v1', ...
    'created',char(datetime('now')),'source',deploymentFile, ...
    'note',['Both branches retain A2=133x95 and A5=133x38. In the ' ...
    'multivalue branch, check-edge weights are absorbed into the first 95 rows.']);

packageFile=fullfile(outputDir,'ldpc_fpga_package.mat');
save(packageFile,'ldpcPackage','-v7.3');
save(fullfile(outputDir,'ldpc_A2_all_one.mat'),'A2_all_one','-v7.3');
save(fullfile(outputDir,'ldpc_A5_all_one.mat'),'A5_all_one','-v7.3');
save(fullfile(outputDir,'ldpc_A2_multivalue.mat'), ...
    'A2_multivalue','checkScale','-v7.3');
save(fullfile(outputDir,'ldpc_A5_multivalue.mat'), ...
    'A5_multivalue','checkScale','-v7.3');
writematrix(full(A2_all_one),fullfile(outputDir,'ldpc_A2_all_one.csv'));
writematrix(full(A5_all_one),fullfile(outputDir,'ldpc_A5_all_one.csv'));
writematrix(full(A2_multivalue), ...
    fullfile(outputDir,'ldpc_A2_multivalue.csv'));
writematrix(full(A5_multivalue), ...
    fullfile(outputDir,'ldpc_A5_multivalue.csv'));

name={'A2_all_one';'A5_all_one';'A2_multivalue';'A5_multivalue'};
rows=[size(A2_all_one,1);size(A5_all_one,1); ...
    size(A2_multivalue,1);size(A5_multivalue,1)];
columns=[size(A2_all_one,2);size(A5_all_one,2); ...
    size(A2_multivalue,2);size(A5_multivalue,2)];
nonzeroCount=[nnz(A2_all_one);nnz(A5_all_one); ...
    nnz(A2_multivalue);nnz(A5_multivalue)];
activeLevels={unique(nonzeros(A2_all_one)).';unique(nonzeros(A5_all_one)).'; ...
    unique(nonzeros(A2_multivalue)).';unique(nonzeros(A5_multivalue)).'};
location=repmat({'memristor'},4,1);
manifest=table(name,rows,columns,nonzeroCount,activeLevels,location);
writetable(manifest,fullfile(outputDir,'ldpc_matrix_manifest.csv'));

info=struct('packageFile',packageFile,'outputDir',outputDir, ...
    'manifest',manifest,'checkEdgeLevels',unique(checkScale));
fprintf('[LDPC-FPGA] Exported matrices to %s\n',outputDir);
disp(manifest);
fprintf('[LDPC-FPGA] Multi-value A2/A5 active levels: %s\n', ...
    mat2str(deployedLevels));
end

function A=operand(matrix,publicName,legacyName)
if isfield(matrix,publicName), A=matrix.(publicName); else, A=matrix.(legacyName); end
A=sparse(double(A));
end
```

### 2.2 导读

**任务槽：** `d.base{3}` / `d.trained{3}` 是五任务部署里的 **第 3 个任务 = LDPC**。图连接来自 `base`，边权与 scale 来自 `trained`。

**全 1 矩阵：** 只编码 Tanner 图的“谁和谁相连”。`operand` 兼容字段名 `A2`/`G2`、`A5`/`G5`。非零必须全是 1。

**结合律（母源注释的核心）：**

```text
原算法：betaEffective = edgeScale .* betaRaw
         再让 betaEffective 去乘 A 的消息行

等价：把 diag(edgeScale) 乘到 A 的前 95 行
      仍送 betaRaw，阵列里已经含 0.5

betaRaw * (diag(w) * A_msg)  ==  (betaRaw * diag(w)) * A_msg
```

后 38 行是信道 LLR，**不乘边权**，保持 1。因此：

- 端口、地址、133 输入 / 95 或 38 输出，两套矩阵完全相同；
- 金标数值以 **`deployed` + 多值 A2/A5** 为准；`baseline` 只验证图连对不对。

**包内必须带走的金标字段：**

| 字段 | 含义 |
|------|------|
| `equation` | 必须 `y = x * A`，禁止悄改成 `A*x` |
| `graph.H` | 13×38 模 2 校验，不是 MAC |
| `graph.byCheck` | Min-Sum 每个校验连哪些全局边 |
| `graph.N/M/K/edgeCount` | 38 / 13 / 25 / 95 |
| `control.*` | 数字增益、offset、damping、clip |
| `multivalue.edgeWeights` | 95 个边权；`step` 里 deployed 分支还要用 |

导出路径默认 `LDPC/matrices/`。当前工作区已有 CSV；若本机没有 `five_task_deployment.mat`，**不要改稀疏结构**，沿用已冻结 CSV。

---

## 3. `ldpc_fpga_init.m` — 寄存器初值

### 3.1 原文

```matlab
function state = ldpc_fpga_init(packageFile,iterations,mode)
%LDPC_FPGA_INIT FPGA寄存器/状态初始化。
% 加载矩阵地址、校验节点连接表和控制参数，并清零95个beta寄存器。
if nargin<2 || isempty(iterations), iterations=6; end
if nargin<3 || isempty(mode), mode='deployed'; end
assert(any(strcmpi(mode,{'deployed','baseline'})), ...
    'mode must be deployed or baseline.');
s=load(packageFile,'ldpcPackage'); p=s.ldpcPackage;
state=struct('package',p,'mode',lower(mode),'phase','IDLE', ...
    'iterations',iterations,'iteration',0,'Lch',[], ...
    'betaInput',zeros(1,p.graph.edgeCount),'posterior',[], ...
    'hardBits',[],'syndromeWeight',[]);
end
```

### 3.2 导读

对应 FPGA 上电 / 配置寄存器：

- `phase = IDLE`，等 `start`。
- `betaInput` 长度 = `edgeCount` = 95，全 0：第一轮 A2 只有信道 LLR 有贡献。
- `mode` 只选矩阵分支，**不改状态机**。
- 默认迭代 6。Verilog 若默认不同，以本函数为准。

---

## 4. `ldpc_fpga_step.m` — 主状态机（最重要的母源）

每次调用只推进一步。硬件含义：一个握手拍。

### 4.1 原文

```matlab
function [state,out] = ldpc_fpga_step(state,in)
%LDPC_FPGA_STEP LDPC硬件主控制状态机，每次调用推进一个握手状态。
% baseline：A2全1 -> 数字Min-Sum -> A5全1。
% deployed：A2多值 -> 数字Min-Sum -> A5多值。
% 多值矩阵已吸收95个校验边权，因此不再增加95x95的Wcheck阵列。
if nargin<2 || isempty(in), in=struct(); end
p=state.package; c=p.control;
out=empty_output();

switch state.phase
    case 'IDLE'
        % [控制操作0] 锁存38个信道LLR，清零消息存储器。
        if flag(in,'start')
            state.Lch=double(in.Lch(:).');
            assert(numel(state.Lch)==p.graph.N, ...
                'LDPC expects %d channel LLR values.',p.graph.N);
            state.betaInput=zeros(1,p.graph.edgeCount);
            state.iteration=1;
            state.syndromeWeight=zeros(1,state.iterations);
            state.phase='ISSUE_A2';
        end

    case 'ISSUE_A2'
        % [阵列操作1] 拼接95个beta和38个LLR，发起133x95的A2乘法。
        learnedLch=c.channelScale*state.Lch;
        out=request(out,'A2',[c.alphaBetaScale*state.betaInput,learnedLch]);
        state.phase='WAIT_A2';

    case 'WAIT_A2'
        % [数字操作2] A2返回95个alpha，执行符号积、最小值和次小值。
        if flag(in,'mvmValid')
            alpha=take(in.mvmData,p.graph.edgeCount);
            betaRaw=ldpc_check_node_minsum_fpga(alpha,p.graph.byCheck);

            % deployed分支的边权已经写入下一次A2/A5的前95行。
            % 为了让offset、clip、damping仍与原算法等价，先在有效加权域
            % 处理，再除回矩阵输入域。当前部署offset=0、damping=1。
            edgeWeight=ones(1,p.graph.edgeCount);
            offset=0; damping=1;
            if strcmpi(state.mode,'deployed')
                edgeWeight=p.multivalue.edgeWeights;
                offset=c.checkOffset;
                damping=c.damping;
            end
            effectiveRaw=edgeWeight.*betaRaw;
            if offset>0
                effectiveRaw=sign(effectiveRaw).*max(abs(effectiveRaw)-offset,0);
            end
            effectiveRaw=clip(effectiveRaw,c.llrClip);
            previousEffective=edgeWeight.*state.betaInput;
            nextEffective=(1-damping)*previousEffective+damping*effectiveRaw;
            state.betaInput=zeros(size(nextEffective));
            active=edgeWeight~=0;
            state.betaInput(active)=nextEffective(active)./edgeWeight(active);
            state.phase='ISSUE_A5';
        end

    case 'ISSUE_A5'
        % [阵列操作3] 拼接95个beta和38个LLR，发起133x38的A5乘法。
        learnedLch=c.channelScale*state.Lch;
        x=[c.posteriorBetaScale*state.betaInput, ...
            c.posteriorChannelScale*learnedLch];
        out=request(out,'A5',x);
        state.phase='WAIT_A5';

    case 'WAIT_A5'
        % [数字操作4] A5返回38个后验LLR，硬判决并计算校验综合。
        if flag(in,'mvmValid')
            state.posterior=clip(take(in.mvmData,p.graph.N),c.llrClip);
            state.hardBits=state.posterior<0;
            state.syndromeWeight(state.iteration)= ...
                nnz(mod(p.graph.H*double(state.hardBits(:)),2));
            out.iterationValid=true;
            out.iteration=state.iteration;
            out.posterior=state.posterior;
            out.hardBits=state.hardBits;
            if state.iteration<state.iterations
                state.iteration=state.iteration+1;
                state.phase='ISSUE_A2';
            else
                state.phase='DONE';
                out.resultValid=true;
                out.syndromeWeight=state.syndromeWeight;
            end
        end

    case 'DONE'
        % [控制操作5] 保持resultValid，等待上层读取或重新初始化。
        out.resultValid=true;
        out.posterior=state.posterior;
        out.hardBits=state.hardBits;
        out.syndromeWeight=state.syndromeWeight;
    otherwise
        error('Unknown LDPC FPGA phase: %s',state.phase);
end
out.phase=state.phase;
end

function out=empty_output()
out=struct('requestValid',false,'stage','','mvmInput',[], ...
    'iterationValid',false,'iteration',0,'resultValid',false, ...
    'posterior',[],'hardBits',[],'syndromeWeight',[],'phase','');
end

function out=request(out,stage,x)
% 阵列请求总线：stage选择矩阵，mvmInput送入DAC缓存。
out.requestValid=true; out.stage=stage; out.mvmInput=double(x(:).');
end

function value=take(value,count)
% ADC返回数据裁成当前阶段的有效输出长度。
value=double(value(:).');
assert(numel(value)>=count,'Array response is shorter than expected.');
value=value(1:count);
end

function value=clip(value,limit)
% 定点实现时对应饱和器。
value=min(max(value,-limit),limit);
end

function value=flag(s,name)
% valid信号读取辅助函数。
value=isfield(s,name)&&logical(s.(name));
end
```

### 4.2 导读（按 phase）

```text
IDLE --start--> ISSUE_A2 --> WAIT_A2 --mvmValid--> ISSUE_A5
ISSUE_A5 --> WAIT_A5 --mvmValid--> ISSUE_A2 或 DONE
```

**IDLE / 控制 0**  
锁存 `Lch` 必须长度 `N=38`。LLR 约定：**正 → 更像发 0，负 → 更像发 1**。`beta` 再清零，`iteration=1`。

**ISSUE_A2 / 阵列 1**  
`mvmInput = [alphaBetaScale * betaInput, channelScale * Lch]`，长度 133。  
`stage='A2'`。金标乘法在下一拍由阵列（或 `ldpc_array_mvm`）完成。

**WAIT_A2 / 数字 2**  
`take(..., 95)` 得到 `alpha`。Min-Sum 得到 **未乘边权** 的 `betaRaw`。

随后在 **有效加权域** 做 offset / clip / damping，再 **除回** `edgeWeight` 存进 `betaInput`：

```text
effective = clip( w * betaRaw )     % 若 offset>0 先减幅度
betaInput = effective ./ w          % 给下一拍 A2/A5 的“矩阵输入域”
```

原因：多值 A2/A5 前 95 行已经含 `w`。若寄存器里再存 `w*beta`，会乘两次。  
当前部署通常 `offset=0`、`damping=1`、`w=0.5`，于是 `betaInput ≈ betaRaw`（clip 发生在 `w*betaRaw` 上，饱和后再除，极限是 `llrClip/w`）。

实现 Verilog 时：clip 的域必须与这里一致，不能只 clip `betaRaw` 到 50 就当金标。

**ISSUE_A5 / 阵列 3**  
输入仍 133 维，但是 **本轮已更新的** `betaInput`，另有 `posteriorBetaScale`、`posteriorChannelScale`。

**WAIT_A5 / 数字 4**  
取 38 个数，再 `clip`。`hardBits = posterior < 0`（逻辑 1 表示比特 1）。  
综合：`nnz(mod(H * double(hardBits(:)), 2))` —— **模 2 加法，不是实数 MAC**。  
未到迭代次数则回 `ISSUE_A2`；到了则 `DONE`，`resultValid=1`。信息位金标为 **`hardBits(1:25)`**（MATLAB 1-based，对应 Verilog `hard_bits[24:0]`）。

**辅助函数**

- `request`：金标握手，`mvmInput` 行向量 double。
- `take`：ADC 可能更长，只切当前阶段宽度。
- `clip`：对称饱和，注释写明对应定点饱和器。
- `flag`：缺字段 = 0，空拍推进。

---

## 5. `ldpc_check_node_minsum_fpga.m` — 校验节点金标

### 5.1 原文

```matlab
function beta = ldpc_check_node_minsum_fpga(alpha,byCheck)
%LDPC_CHECK_NODE_MINSUM_FPGA FPGA数字校验节点，不在忆阻器内完成。
% 对每个校验节点并行完成：符号乘积、最小值、次小值和排除目标边。
% 输入/输出均为1x95，输出是尚未乘逐边权重的原始beta消息。
alpha=double(alpha(:).'); beta=zeros(size(alpha));
for check=1:numel(byCheck)
    edge=byCheck{check}; value=alpha(edge);
    signValue=sign(value); signValue(signValue==0)=1;
    totalSign=prod(signValue);
    magnitude=abs(value);
    [minimumValue,minimumPosition]=min(magnitude);
    other=magnitude; other(minimumPosition)=inf;
    secondMinimum=min(other);
    for q=1:numel(edge)
        selected=minimumValue;
        if q==minimumPosition, selected=secondMinimum; end
        beta(edge(q))=totalSign*signValue(q)*selected;
    end
end
end
```

### 5.2 导读

- **禁止** 用一层 RRAM 代替：这是符号积、min、次小，不是 `sum x_k w_k`。
- `sign(0)` 在 MATLAB 为 0，母源强制改成 **+1**（零 LLR 当正）。Verilog 用符号位则 0 已是非负，与此一致。
- `[min, idx] = min(magnitude)`：并列最小时取 **第一次出现**。比较必须用严格 `<`，不能 `<=` 把并列项挤到后面。
- `totalSign * signValue(q)` = 排除边 `q` 后的符号积（因为 `s_q^2 = 1`）。
- 幅度：发给最小值边用 **次小**，其余用 **最小**。
- 输出是 `betaRaw`，尚未乘 `edgeWeights`。

数值例子：`alpha = [+5, -1.2, +3]` → `beta = [-1.2, +3, -1.2]`。

---

## 6. `ldpc_array_mvm.m` — 阵列金标接口

### 6.1 原文

```matlab
function y = ldpc_array_mvm(ldpcPackage,stage,x,mode)
%LDPC_ARRAY_MVM 忆阻器阵列接口：只完成行向量乘矩阵 y=x*A。
% baseline选择A2/A5全1矩阵；deployed选择同尺寸A2/A5多值矩阵。
% FPGA实际实现时，本函数替换为DAC-忆阻器阵列-ADC的握手接口。
if nargin<4 || isempty(mode), mode='deployed'; end
if strcmpi(mode,'baseline'), branch=ldpcPackage.allOne;
else, branch=ldpcPackage.multivalue;
end
switch upper(stage)
    case 'A2', A=branch.A2;
    case 'A5', A=branch.A5;
    otherwise
        error('Unknown LDPC array stage: %s',stage);
end
x=double(x(:).');
assert(numel(x)==size(A,1),'%s expects %d inputs.',stage,size(A,1));
y=x*A;
end
```

### 6.2 导读

金标只有一行：**`y = x * A`**。

| `stage` | `size(A)` | `length(x)` | `length(y)` |
|---------|-----------|-------------|-------------|
| `A2` | 133×95 | 133 | 95 |
| `A5` | 133×38 | 133 | 38 |

- `baseline` → `allOne`；其它（含默认 `deployed`）→ `multivalue`。
- 上板后函数体换成 DAC–阵列–ADC；**维度、stage 名字、行向量约定不得改**。
- 若 HE-100 存的是全 1，要把 `0.5` 放到前 95 个输入上，这是结合律的另一写法，须与 Python `endpoint_equivalent_cpu` 对齐，并仍能复现本函数在 `deployed` 下的 `y`。

---

## 7. `run_ldpc_fpga_example.m` — 验证平台金标时序

### 7.1 原文

```matlab
function result = run_ldpc_fpga_example(mode,iterations,Lch)
%RUN_LDPC_FPGA_EXAMPLE 顶层调用示例，演示FPGA request/valid握手。
% 1) start锁存LLR；2)控制器发出A2/A5请求；3)阵列返回mvmValid；
% 4)重复指定迭代数；5)resultValid时读取硬判决和综合重量。
here=fileparts(mfilename('fullpath'));
packageFile=fullfile(here,'matrices','ldpc_fpga_package.mat');
if ~isfile(packageFile), export_ldpc_matrices(); end
s=load(packageFile,'ldpcPackage'); p=s.ldpcPackage;
if nargin<1 || isempty(mode), mode='deployed'; end
if nargin<2 || isempty(iterations), iterations=6; end
if nargin<3 || isempty(Lch)
    % Positive LLR represents an all-zero transmitted codeword example.
    Lch=2*ones(1,p.graph.N);
end

state=ldpc_fpga_init(packageFile,iterations,mode);
[state,out]=ldpc_fpga_step(state,struct('start',true,'Lch',Lch));
for cycle=1:10+iterations*12
    if out.resultValid, break; end
    if out.requestValid
        % 实际上板时，这一行替换成“向忆阻器控制器发送stage和mvmInput”，
        % ADC数据有效后再把mvmValid及mvmData送回状态机。
        y=ldpc_array_mvm(state.package,out.stage,out.mvmInput,state.mode);
        input=struct('mvmValid',true,'mvmData',y);
    else
        input=struct();
    end
    [state,out]=ldpc_fpga_step(state,input);
end
assert(out.resultValid,'LDPC FPGA controller timed out.');
result=struct('mode',mode,'iterations',iterations, ...
    'posterior',out.posterior,'hardBits',out.hardBits, ...
    'syndromeWeight',out.syndromeWeight,'cycles',cycle);
fprintf('[LDPC-FPGA] mode=%s, iterations=%d, final syndrome=%d, cycles=%d\n', ...
    mode,iterations,out.syndromeWeight(end),cycle);
end
```

### 7.2 导读

这是 **request/valid 时序的金标故事**：

1. `init` → `step(start,Lch)` 进入 `ISSUE_A2` 并在该拍给出 `requestValid`。
2. 上层看见请求就做一次 MVM，下一拍用 `mvmValid` 喂 `WAIT_*`。
3. 软件里 MVM 当拍算完；板上允许 ADC 延迟，状态机必须停在 `WAIT_*`。
4. 默认 `Lch = 2` 共 38 个数：全零码字、正 LLR 演示。金标应对 `hardBits` 全 0、综合 0（无噪、正 LLR 足够大时）。
5. 返回的 `syndromeWeight` 是 **每一轮** 的向量；打印用 `end` 即最后一轮。
6. 默认 `mode='deployed'`：验证平台默认走多值矩阵，不是全 1。

超时上界 `10+iterations*12` 只是软件看门狗，不是硬件周期预算。

---

## 8. 调用金标（从 MATLAB 出发）

```matlab
cd('LDPC_matlab/LDPC');

info = build_ldpc_folder();                 % 导出 + 2 轮双路径自检
baseline = run_ldpc_fpga_example('baseline',6);
deployed = run_ldpc_fpga_example('deployed',6);

Lch = your_llr_vector;                      % 1×38
result = run_ldpc_fpga_example('deployed',6,Lch);
decodedInformationBits = result.hardBits(1:25);
syndromeWeight = result.syndromeWeight;
```

下游对照顺序：

1. MATLAB `deployed` 的 `posterior` / `hardBits` / `syndromeWeight`
2. Python `multivalue_cpu` 必须与 1 对齐
3. Python `endpoint_equivalent_cpu` 与 1 在结合律下对齐（全 1 阵列 + 输入乘 0.5）
4. Verilog + 行为级 MVM 对齐定点后的 1 或 3
5. 真 RRAM MVM 替换 `ldpc_array_mvm`，数字核仍对齐 `ldpc_fpga_step` + Min-Sum

---

## 9. 一句话：谁说了算

| 问题 | 看哪段 MATLAB |
|------|----------------|
| 乘的是 `x*A` 还是 `A*x` | `export` 的 `equation`；`ldpc_array_mvm` 的 `y=x*A` |
| 133 个数怎么拼 | `ISSUE_A2` / `ISSUE_A5` |
| 边权乘在阵列还是寄存器 | `export` 结合律 + `WAIT_A2` 除回 `w` |
| Min-Sum 并列最小值 | `min(...)` 第一个下标 |
| 零 LLR 符号 | `signValue(signValue==0)=1` |
| 比特 0/1 | `posterior<0` 为 1 |
| 信息位 | `hardBits(1:25)` |
| 迭代默认 | `init` 与 example 均为 6 |
| 阵列替掉以后还留什么 | `step` 的数字分支 + `minsum` + `H` 模 2 |

相关图解见同目录 `LDPC_RRAM流程图.md`。本文只保证 **原文可核对、导读可对照实现**。
