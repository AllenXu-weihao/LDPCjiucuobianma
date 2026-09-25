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
