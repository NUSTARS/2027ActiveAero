function P = definePlantDD()
%DEFINEPLANTDD  Assemble the plant model's parameters into one
%   struct, grouped by field (vehicleParams, icParams, envParams,
%   aeroParams). No Simulink calls here -- just data.
%

%% Constants
in2m = 1/39.37;

%% Vehicle Params
P.vehicleParams.mass_kg = 17.5;                        % [kg]
P.vehicleParams.area_m2 = 0.018;                      % [m^2]
P.vehicleParams.cg_m = 71.33*in2m;                          % [m]
P.vehicleParams.inertia_kgm2 = diag([0.053, 8.41, 8.41]); % [kg*m^2]

%% Simulation Params
P.simParams.dt_s = 1/100; % [s] Simulation time step

%% ICs
P.icParams.velBdy_mps  = [0.001, 0.1, 0.2];   % [m/s]
P.icParams.rateBdy_rps = [0, 0, 0];      % [rad/s]
P.icParams.posNed_m    = [0, 0, 0];      % [m]

% Rail angle. icParams.eul_rad is derived from this in derivePlantDD.m.
%P.icParams.eulIC_rad = [0.0, 0.01, 0.0];
P.icParams.eulIC_rad = [-0.5395 0.2640 0.2240];   % [rad], [roll pitch yaw] (3-2-1), in the rotated frame (not bdy or NED)

%% Enviornment
P.envParams.gravityNed_mps2 = [0, 0, 9.81];   % [m/s^2]
% assuming these won't change enough to make a significant difference
% geodetic lon and lat
P.envParams.lon_deg = -87.6767064830923; % [deg]
P.envParams.lat_deg = 42.0569355774686; % [deg]
lat_rad = deg2rad(P.envParams.lat_deg);
P.envParams.lat_rad = lat_rad;
P.envParams.groundAlt_m = 182; % [m] above ellipsoid surface (sea level)
P.envParams.date_y = decyear('01-September-2026','dd-mmm-yyyy'); % [y] year + fraction of year
R0 = 6378137; % [m]
e = 0.0818191908425; % [na] % eccentricity of earth
% meridian radius of curvature
P.envParams.RN_m = R0*(1 - e^2)/(1 - e^2*(sin(lat_rad)))^(3/2); % [m]
% transverse radius of curvature
P.envParams.RE_m = R0/sqrt(1 - e^2*sin(lat_rad)); % [m]
omegaie_rps = 7.292115e-5; % [rad/s]
% earth rotation rate in ecef axes
P.envParams.Omegaiee_rps = omegaie_rps * [0 -1 0; 1 0 0; 0 0 0]; % [rad/s]
% earth rotation rate in local ned axes
P.envParams.Omegaien_rps = omegaie_rps * [0 sin(lat_rad) 0; -sin(lat_rad) 0 -cos(lat_rad); 0 cos(lat_rad) 0]; % [rad/s]




% Wind Simulations
P.windParams.type       = 0;          % 0 = constant, 1 = stochastic
P.windParams.constantNed_mps = [5; 0; 0]; % [m/s]

% Motor Parameters
P.motorParams.thrustDataFile = 'AeroTech_M1315W.csv'; % [N] Motor thrust data file name
P.motorParams.startUpDelay = 20; % [s] Motor start up delay 
P.motorParams.thrustData = readmatrix(P.motorParams.thrustDataFile);
P.motorParams.time = P.motorParams.thrustData(:,1);
P.motorParams.thrustScaling_na = 1.0;


%% Aero Lookup Tables
P.aeroParams.aeroFileName = 'aeroTables.mat';
% Multipliers on the tables loaded in derivePlantDD (disperse these, not
% the tables -- derivePlantDD reloads the tables from aeroFileName)
P.aeroParams.finStaticScale_na = 1.0;
P.aeroParams.finControlScale_na = 1.0;
P.aeroParams.finStaticInputScale_na = 1.0;
P.aeroParams.finControlInputScale_na = 1.0;
P.aeroParams.bodyScale_na = 1.0;
P.aeroParams.CpBaseShift_m = 0.0;


%% Fin Moments
% Convention for Fins 1-4: +Y, +Z, -Y, -Z
finCP_m = in2m*[105; 5; 0]; % should be in +Y

% Calculate moment arms for each individual fun (going CCW)
rot90Matrix = [1 0 0; 0 0 -1; 0 1 0];

P.aeroParams.finCP1_m = finCP_m;
P.aeroParams.finCP2_m = rot90Matrix*P.aeroParams.finCP1_m;
P.aeroParams.finCP3_m = rot90Matrix*P.aeroParams.finCP2_m;
P.aeroParams.finCP4_m = rot90Matrix*P.aeroParams.finCP3_m;

P.aeroParams.finAngles1_rad = [0, 0, 0];
P.aeroParams.finAngles2_rad = [pi/2, 0, 0];
P.aeroParams.finAngles3_rad = [pi, 0, 0];
P.aeroParams.finAngles4_rad = [3*pi/2, 0, 0];

%% Derived values
P = derivePlantDD(P);

end
