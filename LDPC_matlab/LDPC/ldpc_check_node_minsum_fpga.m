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
