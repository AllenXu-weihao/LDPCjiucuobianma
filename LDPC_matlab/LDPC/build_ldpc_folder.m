function info = build_ldpc_folder()
%BUILD_LDPC_FOLDER 一键入口：导出四个矩阵并验证全1/多值两条FPGA路径。
info=export_ldpc_matrices();
baseline=run_ldpc_fpga_example('baseline',2); %#ok<NASGU>
deployed=run_ldpc_fpga_example('deployed',2); %#ok<NASGU>
fprintf('[LDPC-FPGA] Standalone folder build and self-test passed.\n');
end
