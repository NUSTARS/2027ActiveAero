function F = defineFilterDD()

% ICs

F.filterParams.P0 = blkdiag(1e-2*eye(3), 2e-3*eye(3), 2e-2*eye(3), 4e-4*eye(3), 1e-4*eye(3));
errEuler0 = [0 0 0];
errVel0 = [0 0 0];
errPos0 = [0 0 0];
errAccBias0 = [0 0 0];
errGyroBias0 = [0 0 0];
F.filterParams.errx0 = [errEuler0, errVel0, errPos0, errAccBias0, errGyroBias0];
F.filterParams.order = 1;

% accel
accRate_Hz = 100;
accnoiseDensity_microgpsqHz = 75;
accMarkovGain_na = 0.99995;
accSigmaBias_mg = 0.2;
accSigmaBias_mps2 = accSigmaBias_mg * 0.00981;
accnoiseDensity_mps2psqHz = accnoiseDensity_microgpsqHz * 9.81e-6; % [m/s^2 / sqrt(Hz)]
accPSDGM = 2 * accSigmaBias_mps2 * accSigmaBias_mps2 / (-1/(log(accMarkovGain_na)*accRate_Hz));
accPSDWhite = accnoiseDensity_mps2psqHz * accnoiseDensity_mps2psqHz;
% gyro
gyroRate_Hz = 100;
gyroMarkovGain_na = 0.99995;
gyroNoiseDensity_degpspsqHz = 0.00035; % [deg / s / sqrt(Hz)]
gryoNoiseDensity_radpspsqHz = gyroNoiseDensity_degpspsqHz * 0.01745; % [rad / s / sqrt(Hz)]
gyroPSDWhite = gryoNoiseDensity_radpspsqHz * gryoNoiseDensity_radpspsqHz;
gyroSigmaBias_degphr = 100;
gyroSigmaBias_rps = gyroSigmaBias_degphr * 4.848e-6; % [rad / s]
gyroPSDGM = 2 * gyroSigmaBias_rps * gyroSigmaBias_rps / (-1/(log(gyroMarkovGain_na)*gyroRate_Hz));


F.filterParams.QcBase = blkdiag(gyroPSDWhite*eye(3,3), accPSDWhite*eye(3,3), accPSDGM*eye(3,3), gyroPSDGM*eye(3,3));
F.filterParams.QMultIdle = [1 1 1 1];
F.filterParams.QMultBoost = [5 5 10 10];
F.filterParams.QMultActive = [80 80 80 80];

%F.filterParams.QcBoost = blkdiag(1e-8*eye(3), 1e-4*eye(3), 1e-7*eye(3), 1e-7*eye(3), 5e-9*eye(3));
%F.filterParams.QcActive = blkdiag(1e-8*eye(3), 1e-4*eye(3), 1e-7*eye(3), 1e-7*eye(3), 5e-9*eye(3));
F.filterParams.Qc = blkdiag(1e-8*eye(3), 1e-4*eye(3), 1e-7*eye(3), 1e-7*eye(3), 5e-9*eye(3));
% underweighting
F.filterParams.betaQUEST = 0.9;
F.filterParams.betaGNSS = 0.9;

% GNSS measurement model
sigDummyPosNE_m = 0.1; % [m]
sigDummyPosD_m = 0.2; % [m]
sigDummyVelNE_mps = 0.02; % [mps]
sigDummyVelD_mps = 0.04; % [mps]
varDummyPos_m = [sigDummyPosNE_m^2, sigDummyPosNE_m^2, sigDummyPosD_m^2]; % [m^2]
varDummyVel_mps = [sigDummyVelNE_mps^2, sigDummyVelNE_mps^2, sigDummyVelD_mps^2]; % [m^2/s^2]
varDummyGNSS = blkdiag(diag(varDummyPos_m), diag(varDummyVel_mps)); 
F.filterParams.R_GNSS = varDummyGNSS; % see if it's not diagonal

% QUEST measurement model
sigDummyQUEST_amin = 5; % [arcmin]
sigDummyQUEST_rad = sigDummyQUEST_amin * 0.0002908; % [rad]
varDummyQUEST_rad = sigDummyQUEST_rad^2 * [1 1 1]; % [rad^2]
F.filterParams.R_QUEST = diag(varDummyQUEST_rad);

end