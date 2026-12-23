%RUNNAVUNITTEST  Replay a recorded flight log through navUnitTest.slx.
%
%   A script, like runModel.m -- it leaves four variables in the workspace:
%     sensorData_bus  the log formatted as a sensor_bus (struct of
%                     timeseries), read by the model's From Workspace block
%     out             sim output; nav estimates are in
%                     out.simout.navigation_bus
%     flightLog       the log itself, on the sim's time grid
%     blueRaven       Blue Raven data in nav's axes and time ([] if none)
%   and plots simulated nav estimates against both. To redraw without
%   re-simulating: plotNavComparison(out, flightLog, blueRaven)
%
%   Choose the log and Blue Raven settings in the user settings below.
%
%   Parameters come straight from defineNavDD/defineBusDD, so edits there
%   are picked up without rebuilding navParams.sldd. Solver and block
%   settings are applied for this run only; the .slx is not modified.

repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));

% ------------------------------------------------------- user settings
% Flight-computer log to replay.
flightFile = fullfile(repoRoot, 'data', 'nov-flight', 'FLIGHT_DATA.csv');

% Blue Raven high-rate and low-rate logs, in the same folder as flightFile.
blueRavenHrFile = 'blue-raven-data-hr.csv';
blueRavenLrFile = 'blue-raven-data-lr.csv';

% Seconds added to the Blue Raven's flight time so it lines up with nav's
% launch. Depends on the flight.
blueRavenTimeOffset_s = 0.1;

% Sign taking each Blue Raven axis (X, Y, Z) into the board's axes. Depends on
% the mounting.
blueRavenAxisSigns = [-1 1 -1];

% Small rotation [deg] about the board's X, Y and Z axes taking the Blue
% Raven's axes into the board's. Depends on the mounting.
blueRavenMisalignment_deg = [0 1.71 0.17];     % attitude, rates, acceleration
% Velocity and position fit best with the tilt about Z instead of Y. This is
% empirical, from the Nov flight only.
blueRavenVelMisalignment_deg = [0 0.17 1.71];  % velocity, position
% ---------------------------------------------------------------------

fprintf('Building data dictionaries...\n');
buildDataDictionaries;

% A base workspace variable named like a navParams.sldd entry conflicts with it.
clear navParams

navDefs   = defineNavDD();
busTypes  = defineBusDD();
dt_s      = navDefs.navControl.dt_s;

fprintf('Formatting %s...\n', flightFile);
[sensorData_bus, tEnd_s, flightLog] = flightLogToSensorBus_local(flightFile, dt_s);

% Set sim params
simIn = Simulink.SimulationInput('navUnitTest');
simIn = simIn.setModelParameter('SolverType', 'Fixed-step', 'Solver', 'ode4', ...
    'FixedStep', num2str(dt_s, 17), 'StopTime', num2str(tEnd_s, 17));
simIn = simIn.setBlockParameter( ...
    sprintf('navUnitTest/From\nWorkspace'), 'OutDataTypeStr', 'Bus: sensor_bus', ...
    sprintf('navUnitTest/From\nWorkspace'), 'SampleTime', num2str(dt_s, 17), ...
    sprintf('navUnitTest/From\nWorkspace'), 'Interpolate', 'off', ...
    sprintf('navUnitTest/From\nWorkspace'), 'OutputAfterFinalValue', 'Holding final value');
simIn = simIn.setVariable('sensorData_bus', sensorData_bus);
for defs = {navDefs, busTypes}
    for name = fieldnames(defs{1})'
        simIn = simIn.setVariable(name{1}, defs{1}.(name{1}));
    end
end

fprintf('Simulating navUnitTest for %.1f s...\n', tEnd_s);
out = sim(simIn);
if ~isempty(out.ErrorMessage)
    error('runNavUnitTest:simFailed', 'Simulation failed: %s', out.ErrorMessage);
end

blueRaven = loadBlueRaven(fullfile(fileparts(flightFile), blueRavenHrFile), ...
    fullfile(fileparts(flightFile), blueRavenLrFile), flightLog, ...
    blueRavenTimeOffset_s, blueRavenAxisSigns, ...
    blueRavenMisalignment_deg, blueRavenVelMisalignment_deg);
plotNavComparison(out, flightLog, blueRaven);

clear flightFile blueRavenHrFile blueRavenLrFile blueRavenTimeOffset_s ...
    blueRavenAxisSigns blueRavenMisalignment_deg ...
    blueRavenVelMisalignment_deg navDefs busTypes dt_s tEnd_s simIn defs name

% ======================================================================
function [bus, tEnd_s, T] = flightLogToSensorBus_local(csvFile, dt_s)
    % Convert a flight-computer CSV to a sensor_bus struct of timeseries on
    % a uniform dt_s grid, in the units the firmware feeds the nav model.
    T = readtable(csvFile);
    has = @(name) ismember(name, T.Properties.VariableNames);

    % Newer logs store the time since the previous packet, older ones an
    % absolute timestamp.
    if has('timestamp_us_delta')
        tLog_s = cumsum(T.timestamp_us_delta) * 1e-6;
    else
        tLog_s = T.timestamp_us * 1e-6;
    end
    tLog_s = tLog_s - tLog_s(1);

    % Nearest packet to each model step: absorbs timestamp jitter and fills
    % dropped packets without blending samples.
    nSteps = floor(tLog_s(end) / dt_s);
    t_s    = (0:nSteps)' * dt_s;
    row    = interp1(tLog_s, (1:height(T))', t_s, 'nearest');
    T      = T(row, :);
    T.t_s  = t_s;
    tEnd_s = t_s(end);

    % Use whichever IMU / barometer was actually logged.
    imu = 'lsm';
    if ~any(T.lsm_accel_x), imu = 'bmi'; end
    baro = 'bmp581_pressure';
    if ~any(T.(baro)), baro = 'bmp585_pressure'; end
    fprintf('  IMU: %s, baro: %s, %.1f s of data\n', imu, baro, tEnd_s);

    if has('gps_valid')
        gpsFix = T.gps_valid ~= 0;
    else
        gpsFix = T.gnss_fix_type >= 3;
    end

    ts   = @(data) timeseries(data, t_s);
    xyz  = @(sensor) [T.([sensor '_x']), T.([sensor '_y']), T.([sensor '_z'])];
    none = zeros(numel(t_s), 3);

    % Not recorded in flight (and not used by navigation): truth, mag.
    bus.truth_bus.gyroBiasTrue_rps = ts(none);
    bus.truth_bus.accBiasTrue_mps2 = ts(none);
    bus.fBdyMeas_mps2  = ts(xyz([imu '_accel']));
    bus.wBdyMeas_rps   = ts(deg2rad(xyz([imu '_gyro'])));
    bus.magBdyMeas_nT  = ts(none);
    bus.baroMeas_Pa    = ts(T.(baro));   % as logged, no unit conversion
    bus.velNedMeas_mps = ts([T.velocity_north, T.velocity_east, T.velocity_down]);
    bus.gpsLLA_na      = ts([T.latitude, T.longitude, T.altitude]);
    bus.gpsFix_b       = ts(gpsFix);
end
