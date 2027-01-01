function C = defineControllerDD()
%DEFINECONTROLLERDD  Assemble the controller model's parameters into one
%   struct, grouped by field. No Simulink calls here -- just data.
%

%% Guidance (attitude commands)
C.guidanceParams.phiCmd_rad   = 0.0; % [rad] commanded roll angle
C.guidanceParams.thetaCmd_rad = 0.0; % [rad] commanded pitch angle
C.guidanceParams.psiCmd_rad   = 0.0; % [rad] commanded yaw angle

%% Inner Loop (rate-loop PID output -> fin deflection limits)

load("plantTable.mat");

C.innerLoopParams.plantBreakpts = plantTable.dynPressure_Pa;
C.innerLoopParams.plantNum = zeros(size(plantTable.num));
C.innerLoopParams.plantDen = zeros(size(plantTable.den));

for k = 1:size(plantTable.num,1)
    sys = c2d(tf(plantTable.num(k,:), plantTable.den(k,:)), 0.01, 'tustin');
    C.innerLoopParams.plantNum(k,:) = cell2mat(sys.Numerator);
    C.innerLoopParams.plantDen(k,:) = cell2mat(sys.Denominator);
end

C.innerLoopParams.upRateLimitPitchYaw_dps = 180;  % [deg/s] max fin deflection rate
C.innerLoopParams.loRateLimitPitchYaw_dps = -180; % [deg/s] min fin deflection rate
C.innerLoopParams.upLimitPitchYaw_deg     = 45;   % [deg] max fin deflection angle
C.innerLoopParams.loLimitPitchYaw_deg     = -45;  % [deg] min fin deflection angle

C.innerLoopParams.upRateLimitRoll_dps = 90;  % [deg/s] max fin deflection rate
C.innerLoopParams.loRateLimitRoll_dps = -90; % [deg/s] min fin deflection rate
C.innerLoopParams.upLimitRoll_deg     = 10;   % [deg] max fin deflection angle
C.innerLoopParams.loLimitRoll_deg     = -10;  % [deg] min fin deflection angle

C.innerLoopParams.fbkGainBreakpoints_Pa = [0 30e3 75e3];

C.innerLoopParams.fbkGainPitchYawP_na = 200*[1.5 1.25 1.0];
C.innerLoopParams.fbkGainPitchYawI_na = 3000*[0.5 0.75 1.0];
C.innerLoopParams.fbkGainPitchYawD_na = 0*[1.5 1.25 1.0];
C.innerLoopParams.fbkGainPitchYawN_na = [1 1 1];

C.innerLoopParams.fbkGainRollP_na = 15*[1.1 1.05 1.0];
C.innerLoopParams.fbkGainRollI_na = 0.1*[2.0 1.2 1.0];
C.innerLoopParams.fbkGainRollD_na = [0 0 0];
C.innerLoopParams.fbkGainRollN_na = [1 1 1];

%% Outer Loop (attitude-loop PID output -> body rate command limits/gains)
C.outerLoopParams.upRateLimitPitchYawRate_rps2 = 0.5;    % [rad/s^2] max pitch/yaw rate-command slew rate
C.outerLoopParams.loRateLimitPitchYawRate_rps2 = -0.5;   % [rad/s^2] min pitch/yaw rate-command slew rate
C.outerLoopParams.upLimitPitchYawRate_rps      = 0.4;    % [rad/s] max commanded pitch/yaw rate
C.outerLoopParams.loLimitPitchYawRate_rps      = -0.4;   % [rad/s] min commanded pitch/yaw rate
C.outerLoopParams.pitchYawGains                = [1.3, 0.1, 0, 1]; % [P, I, D, N] pitch/yaw outer-loop PID gains

C.outerLoopParams.upRateLimitRollRate_rps2 = 5;    % [rad/s^2] max roll rate-command slew rate
C.outerLoopParams.loRateLimitRollRate_rps2 = -5;   % [rad/s^2] min roll rate-command slew rate
C.outerLoopParams.upLimitRollRate_rps      = 2;    % [rad/s] max commanded roll rate
C.outerLoopParams.loLimitRollRate_rps      = -2;   % [rad/s] min commanded roll rate
C.outerLoopParams.rollGains                = [3, 0, 0, 100]; % [P, I, D, N] roll outer-loop PID gains

%% Adaptive Augmenting Control
C.aacParams.dt_s = 0.01;

[C.aacParams.errLPFNum_na, C.aacParams.errLPFDen_na] = butter(4, 0.25/50);
C.aacParams.specAvgLength_na = 25;
C.aacParams.errAvgLength_na = 100;
[C.aacParams.specHPFNum_na, C.aacParams.specHPFDen_na] = butter(2, 7/50, 'high');

C.aacParams.ktMax_na = 1.25;
C.aacParams.ktMin_na = 0.25;
% C.aacParams.ktMax_na = 1.0;
% C.aacParams.ktMin_na = 1.0;
C.aacParams.A_na = 30;
C.aacParams.eps_na = 1e-3;

C.aacParams.increaseLimit_na = 0.2;
C.aacParams.decreaseLimit_na = 0.3;
C.aacParams.a_na = 150.0;
C.aacParams.alpha_na = 15.0;
C.aacParams.beta_na = 0.075;

end
