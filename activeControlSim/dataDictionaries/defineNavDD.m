function N = defineNavDD()
%DEFINENAVDD  Assemble the nav model's parameters into one
%   struct, grouped by field. No Simulink calls here -- just data.
%


%% Launch Site Conditions
lat0_deg = 42.0569355774686;
lon0_deg = -87.6767064830923;
groundAlt_m = 848;
date_y = decyear('01-September-2026','dd-mmm-yyyy');

%% Basic Nav Params
N.navControl.useNav_b = true;
N.navControl.useKalman_b = false;
N.navControl.dt_s = 1/100;
navIC_bus = struct();

% Assume upright when turned on
navIC_bus.qEst_na    = [0.707106781187, 0, 0.707106781187, 0];

N.navControl.eulerCalcPreRotation = [0.707106781187, 0, -0.707106781187, 0];
N.navControl.eulerCalcPreRotationInv = quatinv(N.navControl.eulerCalcPreRotation);
N.navControl.gravityNed_mps2 = [0, 0, 9.81];
N.navControl.rhoConst_kgpm3 = 1.225; 

navIC_bus.llaBias_na = [lat0_deg, lon0_deg, groundAlt_m];   % pad reference

N.gpsConversion.M0_m = 6378137*(1-6.69437999014E-3)/(1-6.69437999014E-3*sind(lat0_deg)^2)^1.5;
N.gpsConversion.N0_m = 6378137/(1-6.69437999014E-3*sind(lat0_deg)^2)^0.5;


%% State Machine
N.navStates.debounce_s = 0.1;
N.navStates.boostThreshold_mps2 = 35;
N.navStates.coastThresholdxAcc_mps2 = 0; 
N.navStates.coastThresholdAlt_m = 200;
N.navStates.controlTresholdPitchYaw_rad = 1.0;
N.navStates.controlTresholdPitchYawRate_rps = 3.0;

%% Comp Filter
N.navComp.filterDelay_na = 500;
N.navComp.biasWindowSamples = 1000;

N.navComp.attitudeGain = 0.999;
N.navComp.velGain = 0.8;
N.navComp.posGain = 0.8;
N.navComp.GPSValidityMaxDiff_mps = 30;

%% QUEST
N.navQUEST.magNorthVec_na = wrldmagm(groundAlt_m, lat0_deg, lon0_deg, date_y);
N.navQUEST.weights = [0.4 0.6];
N.navQUEST.minVelocity_mps = 30;

%% Kalman Filter

% Initial uncertainty (1-sigma)
P0 = diag([0.1  0.1  0.3 ...      % attitude [rad], larger for heading
           0.1  0.1  0.1 ...      % velocity [m/s]
           3    3    5   ...      % position [m]
           0.05 0.05 0.05 ...     % accel bias [m/s^2]
           0.01 0.01 0.01].^2);   % gyro bias [rad/s]
% Process noise, per time step
gyroNoise = deg2rad(0.01);            % [rad/s/sqrt(Hz)]
accNoise  = 0.02;                     % [m/s^2/sqrt(Hz)]
accBiasQ  = 2*(0.2e-3*9.81)^2/200;    % 0.2 mg, 200 s
gyroBiasQ = 2*(100*4.848e-6)^2/200;   % 100 deg/hr, 200 s

N.navKalman.Q = N.navControl.dt_s * diag([gyroNoise^2*[0.1 0.1 0.1], accNoise^2*[1 1 1], 0 0 0, accBiasQ*[0.01 0.01 0.01], gyroBiasQ*[0.01 0.01 0.01]]);

% Attitude (QUEST) + GPS noise (1-sigma): attitude [rad], position [m], velocity [m/s]
N.navKalman.R = diag([0.01 0.01 0.01  3 3 5  0.1 0.1 0.3].^2);

navIC_bus.kalman_bus = struct('P_plus', P0);                % nested bus = nested struct
N.navKalman.betaUnderweight = 0.1;

H = zeros(9, 15);
H(1:3, 1:3) = -eye(3);   % attitude
H(4:6, 7:9) = -eye(3);   % position
H(7:9, 4:6) = -eye(3);   % velocity
N.navKalman.H = H;

N.navControl.navIC_bus = navIC_bus; %% Assign IC once built


%% Kalman Filter stuff - TODO
% % ICs
% 
% F.filterParams.P0 = blkdiag(1e-2*eye(3), 2e-3*eye(3), 2e-2*eye(3), 4e-4*eye(3), 1e-4*eye(3));
% errEuler0 = [0 0 0];
% errVel0 = [0 0 0];
% errPos0 = [0 0 0];
% errAccBias0 = [0 0 0];
% errGyroBias0 = [0 0 0];
% F.filterParams.errx0 = [errEuler0, errVel0, errPos0, errAccBias0, errGyroBias0];
% F.filterParams.order = 1;
% 
% % accel
% accRate_Hz = 100;
% accnoiseDensity_microgpsqHz = 75;
% accMarkovGain_na = 0.99995;
% accSigmaBias_mg = 0.2;
% accSigmaBias_mps2 = accSigmaBias_mg * 0.00981;
% accnoiseDensity_mps2psqHz = accnoiseDensity_microgpsqHz * 9.81e-6; % [m/s^2 / sqrt(Hz)]
% accPSDGM = 2 * accSigmaBias_mps2 * accSigmaBias_mps2 / (-1/(log(accMarkovGain_na)*accRate_Hz));
% accPSDWhite = accnoiseDensity_mps2psqHz * accnoiseDensity_mps2psqHz;
% % gyro
% gyroRate_Hz = 100;
% gyroMarkovGain_na = 0.99995;
% gyroNoiseDensity_degpspsqHz = 0.00035; % [deg / s / sqrt(Hz)]
% gryoNoiseDensity_radpspsqHz = gyroNoiseDensity_degpspsqHz * 0.01745; % [rad / s / sqrt(Hz)]
% gyroPSDWhite = gryoNoiseDensity_radpspsqHz * gryoNoiseDensity_radpspsqHz;
% gyroSigmaBias_degphr = 100;
% gyroSigmaBias_rps = gyroSigmaBias_degphr * 4.848e-6; % [rad / s]
% gyroPSDGM = 2 * gyroSigmaBias_rps * gyroSigmaBias_rps / (-1/(log(gyroMarkovGain_na)*gyroRate_Hz));
% 
% 
% F.filterParams.QcBase = blkdiag(gyroPSDWhite*eye(3,3), accPSDWhite*eye(3,3), accPSDGM*eye(3,3), gyroPSDGM*eye(3,3));
% F.filterParams.QMultIdle = [1 1 1 1];
% F.filterParams.QMultBoost = [5 5 10 10];
% F.filterParams.QMultActive = [80 80 80 80];
% 
% %F.filterParams.QcBoost = blkdiag(1e-8*eye(3), 1e-4*eye(3), 1e-7*eye(3), 1e-7*eye(3), 5e-9*eye(3));
% %F.filterParams.QcActive = blkdiag(1e-8*eye(3), 1e-4*eye(3), 1e-7*eye(3), 1e-7*eye(3), 5e-9*eye(3));
% F.filterParams.Qc = blkdiag(1e-8*eye(3), 1e-4*eye(3), 1e-7*eye(3), 1e-7*eye(3), 5e-9*eye(3));
% % underweighting
% F.filterParams.betaQUEST = 0.9;
% F.filterParams.betaGNSS = 0.9;
% 
% % GNSS measurement model
% sigDummyPosNE_m = 0.1; % [m]
% sigDummyPosD_m = 0.2; % [m]
% sigDummyVelNE_mps = 0.02; % [mps]
% sigDummyVelD_mps = 0.04; % [mps]
% varDummyPos_m = [sigDummyPosNE_m^2, sigDummyPosNE_m^2, sigDummyPosD_m^2]; % [m^2]
% varDummyVel_mps = [sigDummyVelNE_mps^2, sigDummyVelNE_mps^2, sigDummyVelD_mps^2]; % [m^2/s^2]
% varDummyGNSS = blkdiag(diag(varDummyPos_m), diag(varDummyVel_mps)); 
% F.filterParams.R_GNSS = varDummyGNSS; % see if it's not diagonal
% 
% % QUEST measurement model
% sigDummyQUEST_amin = 5; % [arcmin]
% sigDummyQUEST_rad = sigDummyQUEST_amin * 0.0002908; % [rad]
% varDummyQUEST_rad = sigDummyQUEST_rad^2 * [1 1 1]; % [rad^2]
% F.filterParams.R_QUEST = diag(varDummyQUEST_rad);

end
