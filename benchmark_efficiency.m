%% benchmark_efficiency.m
% 计算效率基准测试：对一条整轨，分阶段计时并报告吞吐量/内存
% 输出：ATL03读取、ERA5插值/外推、折射率+积分 各阶段耗时、光子数、photons/s

clc; clear; close all

%% 硬件信息
fprintf('=== 硬件 ===\n');
fprintf('CPU: %s\n', string(char(java.lang.System.getProperty('os.arch'))));
try
    [~,sys] = memory; fprintf('可用RAM: %.1f GB\n', sys.PhysicalMemory.Available/1e9);
catch, end
fprintf('\n');

%% 路径（第1条轨：2022-03-01, RGT1053）
atl03_folder = 'D:\Projects\matlab_Projects\大气模型\ICESTat-2\atl03_data\ATL03_20220301_105314_051036_063751\';
nc_path      = 'D:\Projects\matlab_Projects\大气模型\ICESTat-2\era5_data\2022-03-01-global.nc';
gpt35_path   = 'D:\Projects\matlab_Projects\大气模型\ICESTat-2\icesat2code\gpt3_5.grd';
gpt31_path   = 'D:\Projects\matlab_Projects\大气模型\ICESTat-2\icesat2code\gpt3_1.grd';

%% ---- 阶段1：读取ATL03参考光子 (gt2r) ----
tic;
gtx_Mask = [0,0,1,0,0,0];   % 仅强波束 gt2r
h5files = dir(fullfile(atl03_folder,'*.h5'));
Ph_UTC=[]; Ref_Ph_Lat=[]; Ref_Ph_Lon=[]; Ref_Ph_Ht=[]; Ref_PD=[]; Ref_Dt=[];
for i=1:numel(h5files)
    g = read_atl03_gtx_atm_v(fullfile(atl03_folder,h5files(i).name), gtx_Mask, [], [], []);
    Ph_UTC=[Ph_UTC; g.Ph_UTC_Time]; Ref_Ph_Lat=[Ref_Ph_Lat; g.Ref_Ph_Lat];
    Ref_Ph_Lon=[Ref_Ph_Lon; g.Ref_Ph_Lon]; Ref_Ph_Ht=[Ref_Ph_Ht; g.Ref_Ph_Ht];
    Ref_PD=[Ref_PD; g.Ref_PD_total]; Ref_Dt=[Ref_Dt; g.Ref_Dt_time];
end
n_raw = numel(Ref_Ph_Lat);
t1 = toc;
fprintf('阶段1 ATL03读取: %d 参考光子 (gt2r), 耗时 %.1f s\n', n_raw, t1);

%% ---- 稀释：每100条保留1条（与论文一致） ----
step=100;
idx = 1:step:n_raw;
n_use = numel(idx);
% 注意列顺序必须与 ERA5_cal_Meteorological_para 一致：第2列=经度、第3列=纬度、第4列=高程
dataTable_point = table(Ph_UTC(idx), Ref_Ph_Lon(idx), Ref_Ph_Lat(idx), Ref_Ph_Ht(idx), Ref_PD(idx), ...
    'VariableNames', {'Ph_UTC_Time','Ref_Ph_Lon','Ref_Ph_Lat','Ref_Ph_Ht','Ref_PD_total'});
fprintf('稀释后: %d 光子\n', n_use);

%% ---- 阶段2：ERA5插值/外推 ----
tic;
gtx_ph_met = ERA5_cal_Meteorological_para(nc_path, dataTable_point, gpt31_path);
t2 = toc;
fprintf('阶段2 ERA5插值/外推: 耗时 %.1f s (%.1f 光子/s)\n', t2, n_use/t2);

%% ---- 阶段3：折射率+积分 ----
tic;
Atm_delt_L = ICESAT_2_main(gtx_ph_met);
t3 = toc;
fprintf('阶段3 折射率+积分: 耗时 %.1f s (%.1f 光子/s)\n', t3, n_use/t3);

%% ---- 汇总 ----
ttot = t1+t2+t3;
fprintf('\n=== 汇总 ===\n');
fprintf('原始参考光子(gt2r): %d\n', n_raw);
fprintf('参与计算光子: %d\n', n_use);
fprintf('单轨总耗时: %.1f s\n', ttot);
fprintf('端到端吞吐量: %.0f 光子/s\n', n_use/ttot);
fprintf('ERA5输入文件大小: %.2f GB\n', dir(nc_path).bytes/1e9);
fprintf('插值四维场内存(约): %.0f MB\n', ...
    numel(gtx_ph_met.T_i)*8/1e6 + numel(gtx_ph_met.Q_i)*8/1e6 + ...
    numel(gtx_ph_met.P_i)*8/1e6 + numel(gtx_ph_met.H_i)*8/1e6);
