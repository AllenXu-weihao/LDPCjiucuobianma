// 自动生成: python tb_prep_xsim_v4.py —— 请勿手改
// 共 20 帧, 每帧 38x6=228 bit Q4.1 (二补码, 变量 i 占 bit[6*i+:6])
localparam integer TB_N_FRAMES = 20;

function [227:0] tb_frame_data;
    input integer f;
    begin
        case (f)
            0: tb_frame_data = 228'hf7d0fd0c30fd0fd0fd0c30c30fd0fdf43f7df7d0c30fd0c30fd0c30c3;
            1: tb_frame_data = 228'h0c3f430c30fdf7d0c3f43f7df7df430fdf43f7df43f7df43f43f7d0c3;
            2: tb_frame_data = 228'h0fd0fdf430c3f7d0c30c30fd0c30fd0c3f43f430c3f7df7df430c30c3;
            3: tb_frame_data = 228'h0c3f43f7d0c30c30c3f430c3f43f43f7d0c30c30c30c3f7d0fd0fd0fd;
            4: tb_frame_data = 228'hf7d0c30fdf43f7df430c3f430c3f43f7df7df7d0c30c3f7d0fdf43f7d;
            5: tb_frame_data = 228'h0fd0fd0fdf7df7df7df43f43f7df7d0c3f7df430fd0fd0c30c30fdf7d;
            6: tb_frame_data = 228'hf7d0fdf7d0c3f7d0c3f430fd0c30fd0fd0c30fdf43f430c3f7df430fd;
            7: tb_frame_data = 228'hf7d0c30fd0fd0c3f7df43f43f43f7df430c3f43f7d0fd0c3f430c3f7d;
            8: tb_frame_data = 228'h0c3f7df430fd0fdf7df430c3f43f43f7df43f7d0fd0c3f43f430fdf7d;
            9: tb_frame_data = 228'h0c3f7d0fdf7df430fdf7df430c30c3f430c30fdf7df43f43f7df7d0fd;
            10: tb_frame_data = 228'h0fd0c30c30c3f430c3f7d0c3f430fdf7d0fdf43f7d0c3f7d0fdf43f43;
            11: tb_frame_data = 228'h0fdf430c30c3f7d0c30fdf7d0fdf7d0c30c3f7df7d0fdf43f7d0c30fd;
            12: tb_frame_data = 228'h0c3f7d0c3f7df7d0fdf7df430c30c3f7df43f43f7df430c3f43f7d0c3;
            13: tb_frame_data = 228'h0fdf7df430c3f7d0fdf7d0fdf7d0fd0fd0c3f7df7d0fd0c3f43f7df43;
            14: tb_frame_data = 228'h0fdf43f7d0fdf43f43f43f430fd0c3f430c3f430c30fd0c30c3f430c3;
            15: tb_frame_data = 228'h0c30c3f43f43f7df7d0fd0c3f7d0c3f7d0c3f430fdf7df43f43f430fd;
            16: tb_frame_data = 228'h0fd0c30fd0fd0c3f430c30fd0c3f43f7d0c3f7d0fd0fdf7df430fd0c3;
            17: tb_frame_data = 228'hf7d0fd0fdf7d0c30fdf7d0fdf430fdf430c30fd0c30fdf7d0c3f43f43;
            18: tb_frame_data = 228'h0c30c30fdf7df7d0fdf43f7df7d0fd0c3f7df7d0c30c30c30c3f43f43;
            19: tb_frame_data = 228'h0fdf7df43f43f430fd0c3f43f430fdf430fd0fdf7d0c3f7df7df7d0fd;
            default: tb_frame_data = 228'h0;
        endcase
    end
endfunction
