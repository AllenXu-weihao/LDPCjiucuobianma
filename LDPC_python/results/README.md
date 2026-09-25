# results目录说明

本目录只存实际上板实验结果。每次实验必须新建时间戳子目录，不覆盖历史结果。

建议结构：

```text
YYYYMMDD_HHMMSS_实验名称/
├── 00_conditions/       参数、代码SHA256、板卡和时间
├── 01_weight_target/    设定权重和地址
├── 02_weight_readback/  写前、写后多次读回和中值
├── 03_mvm/              输入、CPU金标、RRAM原始及标定结果
├── 04_iteration_trace/  每轮alpha、beta、posterior和syndrome
├── 05_ber_fer/          BER、FER、帧数和置信区间
└── final_report.json
```

不得只保存BER图片。原始输入、原始ADC/MVM输出、权重读回和运行参数必须一起保存。
