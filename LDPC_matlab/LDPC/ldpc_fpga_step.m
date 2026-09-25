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
