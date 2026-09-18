%% fit_elevation_model.m
% 高程依赖二次经验模型：拟合、独立验证、空间留出及残差分组统计
clc; clear; close all

%% 1. 加载数据
load('D:\Projects\matlab_Projects\大气模型\ICESTat-2\results_global\delt_L_2.mat');
position=readtable('D:\Projects\matlab_Projects\大气模型\ICESTat-2\results_global\global_point_h.csv');
tt_tbl=readtable('D:\Projects\matlab_Projects\大气模型\ICESTat-2\results_global\global_tt.csv');

lon=position.Longitude;
lat=position.Latitude;
dem=position.dem;
pdd=delt_L_2(:,1);
tt=tt_tbl.tt;

% 剔除海洋掩膜、异常延迟及无效值
id=(dem~=1)&(pdd>0)&(pdd<3.0)&isfinite(dem)&isfinite(pdd)&isfinite(lat)&isfinite(tt);
h=dem(id); y=pdd(id); latS=lat(id); ttS=tt(id);
N=numel(h);
fprintf('样本量 N = %d\n\n',N);

%% 2. 线性 / 二次拟合
X1=[ones(N,1),h];
X2=[ones(N,1),h,h.^2];

c1=X1\y;
c2=X2\y;

yhat1=X1*c1;
yhat2=X2*c2;

r1=y-yhat1;
r2=y-yhat2;

calc_R2=@(obs,pred) 1-sum((obs-pred).^2)/sum((obs-mean(obs)).^2);
calc_RMSE=@(obs,pred) sqrt(mean((obs-pred).^2));
AIC=@(r,k,n) n*log(sum(r.^2)/n)+2*k;
BIC=@(r,k,n) n*log(sum(r.^2)/n)+k*log(n);

R2_lin=calc_R2(y,yhat1);
R2_quad=calc_R2(y,yhat2);
RMSE_lin=calc_RMSE(y,yhat1);
RMSE_quad=calc_RMSE(y,yhat2);
adjR2_quad=1-(1-R2_quad)*(N-1)/(N-3);

fprintf('线性: intercept=%.4f m  gamma=%.4f mm/m  R2=%.5f  RMSE=%.4f m\n',...
    c1(1),c1(2)*1000,R2_lin,RMSE_lin);

fprintf('二次: a=%.4f m  b=%.8f m/m (%.4f mm/m)  c=%.4e m/m^2\n',...
    c2(1),c2(2),c2(2)*1000,c2(3));

fprintf('      R2=%.5f  adjR2=%.5f  RMSE=%.4f m\n',...
    R2_quad,adjR2_quad,RMSE_quad);

fprintf('      AIC: lin=%.0f quad=%.0f | BIC: lin=%.0f quad=%.0f\n',...
    AIC(r1,2,N),AIC(r2,3,N),BIC(r1,2,N),BIC(r2,3,N));

fprintf('残差: mean=%.5f m  std=%.5f m  min=%.4f m  max=%.4f m\n\n',...
    mean(r2),std(r2),min(r2),max(r2));

%% 3. 随机70/30独立验证
rng(42);
idx=randperm(N);
ntr=round(0.7*N);
tr=idx(1:ntr);
te=idx(ntr+1:end);

c_tr=X2(tr,:)\y(tr);
y_te_pred=X2(te,:)*c_tr;
r_te=y(te)-y_te_pred;

R2_te=calc_R2(y(te),y_te_pred);
RMSE_te=calc_RMSE(y(te),y_te_pred);

fprintf('[随机70/30] train=%d test=%d  test R2=%.5f  RMSE=%.4f m  bias=%.5f m\n',...
    numel(tr),numel(te),R2_te,RMSE_te,mean(r_te));

%% 4. 空间留出验证
% 非极地训练，极地检验
idP=abs(latS)>=60;
idNP=~idP;

c_sp=X2(idNP,:)\y(idNP);
y_po_pred=X2(idP,:)*c_sp;
r_po=y(idP)-y_po_pred;

R2_po=calc_R2(y(idP),y_po_pred);
RMSE_po=calc_RMSE(y(idP),y_po_pred);

fprintf('[空间留出] train非极地=%d test极地=%d  test R2=%.5f  RMSE=%.4f m  bias=%.5f m\n\n',...
    sum(idNP),sum(idP),R2_po,RMSE_po,mean(r_po));

%% 5. 残差分组统计
fprintf('================ 残差分组统计 ================\n');

% ---------- 高程 ----------
fprintf('\n按高程区间:\n');
bins_h=[0 500;500 1000;1000 2000;2000 3000;3000 4000;4000 7000];

for i=1:size(bins_h,1)
    lo=bins_h(i,1);
    hi=bins_h(i,2);
    idx_bin=h>lo & h<=hi;
    print_stats(r2(idx_bin),sprintf('%d-%d m',lo,hi));
end

% ---------- 纬度 ----------
fprintf('\n按纬度带:\n');
bins_lat=[-90 -60;-60 -30;-30 0;0 30;30 60;60 90];

for i=1:size(bins_lat,1)
    lo=bins_lat(i,1);
    hi=bins_lat(i,2);
    idx_bin=latS>=lo & latS<hi;
    print_stats(r2(idx_bin),sprintf('lat %+d..%+d',lo,hi));
end

% ---------- 极地/非极地 ----------
fprintf('\n按地表区域:\n');
print_stats(r2(abs(latS)>=60),'极地 |lat|>=60');
print_stats(r2(abs(latS)<60),'非极地 |lat|<60');

% ---------- 温度 ----------
fprintf('\n按近地表温度:\n');
bins_T=[-999 250;250 270;270 285;285 300;300 999];

for i=1:size(bins_T,1)
    lo=bins_T(i,1);
    hi=bins_T(i,2);
    idx_bin=ttS>lo & ttS<=hi;
    print_stats(r2(idx_bin),sprintf('T %.0f-%.0f K',lo,hi));
end

%% 6. 绘图
hfit=linspace(max(0,min(h)),min(7000,max(h)),500)';

figure('Color','w','Position',[80 80 1000 380]);

subplot(1,2,1);
scatter(h,y,3,'r','filled','MarkerFaceAlpha',0.12); hold on;
plot(hfit,[ones(size(hfit)) hfit hfit.^2]*c2,'b-','LineWidth',1.6);
plot(hfit,[ones(size(hfit)) hfit]*c1,'k--','LineWidth',1.2);
xlabel('Elevation (m)');
ylabel('Path delay (m)');
grid on; box on;
legend({'Global land grid','Quadratic','Linear'},'Location','northeast');
title(sprintf('\\DeltaL = %.4f %+.3e h %+.3e h^2',c2(1),c2(2),c2(3)));

subplot(1,2,2);
histogram(r2*100,'Normalization','pdf','FaceColor',[.2 .45 .75],'EdgeColor','none');
xline(0,'k--','LineWidth',1);
xlabel('Residual (cm)');
ylabel('Probability density');
grid on; box on;
title(sprintf('Residuals: mean = %.2f cm, std = %.2f cm',...
    mean(r2)*100,std(r2)*100));

outfig='D:\Projects\matlab_Projects\大气模型\ICESTat-2\figure\global\elevation_fit_residual.png';
exportgraphics(gcf,outfig,'Resolution',300);
fprintf('\n图已保存：%s\n',outfig);

%% ============================================================
% 局部函数：残差统计
%% ============================================================
function print_stats(sub,name)
if isempty(sub)
    fprintf('  %-24s n=%7d  无有效样本\n',name,0);
    return
end
rmse=sqrt(mean(sub.^2));
fprintf('  %-24s n=%7d  mean=%+6.2f  std=%5.2f  RMSE=%5.2f cm\n',...
    name,numel(sub),mean(sub)*100,std(sub)*100,rmse*100);
end