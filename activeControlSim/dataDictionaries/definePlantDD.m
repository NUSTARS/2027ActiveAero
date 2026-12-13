function P = definePlantDD()
%DEFINEPLANTDD  Assemble the plant model's parameters into one
%   struct, grouped by field (vehicleParams, icParams, envParams,
%   aeroParams). No Simulink calls here -- just data.
%

%% Constants
in2m = 1/39.37;

%% Vehicle Params
P.vehicleParams.length_m = 2.8956;
P.vehicleParams.mass_kg = 21.55;                       
P.vehicleParams.area_m2 = 0.018;                      
P.vehicleParams.cg_m = 64.97*in2m;                         
P.vehicleParams.inertia_kgm2 = diag([0.1, 13.97, 13.97]);

%% Simulation Params
P.simParams.dt_s = 1/100; % [s] Simulation time step

%% ICs
P.icParams.velBdy_mps  = [0, 0, 0];   % [m/s]
P.icParams.rateBdy_rps = [0, 0, 0];      % [rad/s]
P.icParams.posNed_m    = [0, 0, 0];      % [m]

% Rail angle. icParams.eul_rad is derived from this in derivePlantDD.m.
P.icParams.eulIC_rad = [0.0, 0.1, 0.0];
%P.icParams.eulIC_rad = [-0.5395 0.2640 0.2240];   % [rad], [roll pitch yaw] (3-2-1), in the rotated frame (not bdy or NED)

%% Environment
P.envParams.gravityNed_mps2 = [0, 0, 9.81];   % [m/s^2]
% assuming these won't change enough to make a significant difference
% geodetic lon and lat
P.envParams.lon_deg = -87.6767064830923; % [deg]
P.envParams.lat_deg = 42.0569355774686; % [deg]
P.envParams.groundAlt_m = 848; % [m] above ellipsoid surface (sea level)
P.envParams.date_y = decyear('01-September-2026','dd-mmm-yyyy'); % [y] year + fraction of year

% Wind Simulations
P.windParams.useWindShear_b = false;
P.windParams.useWindTurbulence_b = false;
P.windParams.constantNed_mps = [0; 0; 0];
P.windParams.lowAltWindSpeed_mps = 0;
P.windParams.lowAltWindDir_deg = 90; % CW from north

% Motor Parameters
P.motorParams.thrustDataFile = 'AeroTech_M2500T.csv'; % [N] Motor thrust data file name
P.motorParams.startUpDelay = 20; % [s] Motor start up delay 
P.motorParams.thrustData = readmatrix(P.motorParams.thrustDataFile);
P.motorParams.time = P.motorParams.thrustData(:,1);
P.motorParams.thrustScaling_na = 1.0;

% Mass parameters
P.varMassParams.massDataFile = 'massM2500.csv';
P.varMassParams.startUpDelay = 20;
P.varMassParams.massData = readmatrix(P.varMassParams.massDataFile);
P.varMassParams.time = P.varMassParams.massData(:,1);
P.varMassParams.massScaling_na = 1.0;

% Inertia parameters
P.varMassParams.inertiaDataFile = 'inertiaM2500.csv';
P.varMassParams.startUpDelay = 20;
P.varMassParams.inertiaData = readmatrix(P.varMassParams.inertiaDataFile);
P.varMassParams.time = P.varMassParams.inertiaData(:,1);
P.varMassParams.inertiaScaling_na = 1.0;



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
finCP_m = in2m*[106; 6.25; 0]; % should be in +Y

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
