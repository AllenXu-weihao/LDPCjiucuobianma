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
