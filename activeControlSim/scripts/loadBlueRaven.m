function raven = loadBlueRaven(hrFile, lrFile, flightLog, timeOffset_s, axisSigns, ...
    misalignment_deg, velMisalignment_deg)
%LOADBLUERAVEN  Blue Raven altimeter data in nav's axes, units and time.
%
%   raven = loadBlueRaven(hrFile, lrFile, flightLog, timeOffset_s, axisSigns, ...
%       misalignment_deg, velMisalignment_deg)
%     hrFile, lrFile  Blue Raven high-rate and low-rate CSVs
%     flightLog   flight-computer log table with a t_s column; supplies the
%                 launch time and attitude the Raven data is anchored to
%     timeOffset_s         added to the Raven's flight time to match nav's launch
%     axisSigns            sign taking each Raven axis into the board's
%     misalignment_deg     small rotation about the board's X, Y and Z taking
%                          the Raven's axes into the board's
%     velMisalignment_deg  same, for the low-rate velocity and position
%     raven       struct with one field per nav bus signal the Raven can be
%                 compared with, each a struct with fields t (log time [s])
%                 and y. [] if the files are missing or the log has no launch.
%
%   Same method as scripts/python/plotBoardLog.py, which uses one misalignment
%   for everything.

EULER_PRE_ROTATION = [0.707106781187, 0, -0.707106781187, 0];
G0_MPS2 = 9.80665;
FT_TO_M = 0.3048;

raven = [];
if ~isfile(hrFile) || ~isfile(lrFile)
    fprintf('Blue Raven files not found, skipping: %s, %s\n', hrFile, lrFile);
    return;
end
if ~ismember('nav_flightMode_enum', flightLog.Properties.VariableNames)
    return;
end
k = find(flightLog.nav_flightMode_enum ~= 0, 1);
if isempty(k)
    return;
end
t0_s    = flightLog.t_s(k) + timeOffset_s;
qLaunch = flightLog{k, {'nav_qEst_na_0','nav_qEst_na_1','nav_qEst_na_2','nav_qEst_na_3'}};
qMis    = quatnormalize([1, deg2rad(misalignment_deg) / 2]);
toBoard = @(v) rotate_local(qMis, v .* axisSigns);

% ------------------------------------- high rate: attitude, gyro, accel
H = readColumns_local(hrFile, {'Flight_Time_(s)', 'Gyro_X', 'Gyro_Y', 'Gyro_Z', ...
    'Accel_X', 'Accel_Y', 'Accel_Z', 'Quat_1', 'Quat_2', 'Quat_3', 'Quat_4'});
H = H(H{:, 1} > -1.95, :);   % the first few rows are stale buffer data
t = H{:, 1} + t0_s;

% The Raven's quaternion is identity on the pad, so anchor it to nav's
% launch attitude.
q = H{:, 8:11} .* [1, axisSigns];
q = quatmultiply(quatmultiply(qMis, q), quatconj(qMis));
q = quatmultiply(qLaunch, q);
e = euler_local(quatmultiply(EULER_PRE_ROTATION, q));
w = deg2rad(toBoard(H{:, 2:4}));

% Nav's acceleration excludes gravity; the Raven's accelerometer doesn't.
gravityBdy = rotate_local(quatconj(q), repmat([0 0 G0_MPS2], numel(t), 1));
a = toBoard(H{:, 5:7}) * G0_MPS2 + gravityBdy;

raven = addSignals_local(raven, t, e, {'phiEst_rad', 'thetaEst_rad', 'psiEst_rad'});
raven = addSignals_local(raven, t, w, {'pEst_rps', 'qEst_rps', 'rEst_rps'});
raven = addSignals_local(raven, t, a, {'xAccEst_mps2', 'yAccEst_mps2', 'zAccEst_mps2'});

% ------------------------------------------ low rate: velocity, position
L = readColumns_local(lrFile, {'Time', 'Flight_Time_(s)', ...
    'Velocity_Up', 'Velocity_DR', 'Velocity_CR', ...
    'Inertial_Altitude', 'Inertial_DR_Position', 'Inertial_CR_position'});
% Once Time goes backwards the log only repeats old samples.
k = find(diff(L.Time) < 0, 1);
if ~isempty(k)
    L = L(1:k, :);
end
t = L{:, 2} + t0_s;

% Up, down-range and cross-range are the Raven's -X, -Y and +Z at launch.
qMisLr = quatnormalize([1, deg2rad(velMisalignment_deg) / 2]);
toNed  = @(v) rotate_local(qLaunch, ...
    rotate_local(qMisLr, v .* [-1 -1 1] .* axisSigns * FT_TO_M));
raven = addSignals_local(raven, t, toNed(L{:, 3:5}), ...
    {'xVelEstNed_mps', 'yVelEstNed_mps', 'zVelEstNed_mps'});
raven = addSignals_local(raven, t, toNed(L{:, 6:8}), ...
    {'xPosEst_m', 'yPosEst_m', 'zPosEst_m'});

end

% ======================================================================
function T = readColumns_local(file, names)
    opts = detectImportOptions(file, 'VariableNamingRule', 'preserve');
    opts.SelectedVariableNames = names;
    if ismember('Time', names)
        opts = setvartype(opts, 'Time', 'duration');
        opts = setvaropts(opts, 'Time', 'InputFormat', 'hh:mm:ss.SSS');
    end
    T = readtable(file, opts);
    T = T(:, names);
end

% ======================================================================
function s = addSignals_local(s, t, data, names)
    for i = 1:numel(names)
        s.(names{i}) = struct('t', t, 'y', data(:, i));
    end
end

% ======================================================================
function v = rotate_local(q, v)
    % Rotate row vectors from the body frame to the reference frame of q.
    p = quatmultiply(quatmultiply(q, [zeros(size(v, 1), 1), v]), quatconj(q));
    v = p(:, 2:4);
end

% ======================================================================
function e = euler_local(q)
    % 3-2-1 Euler angles [phi theta psi] from scalar-first quaternions.
    w = q(:,1); x = q(:,2); y = q(:,3); z = q(:,4);
    e = [atan2(2*(w.*x + y.*z), 1 - 2*(x.^2 + y.^2)), ...
         asin(min(max(2*(w.*y - z.*x), -1), 1)), ...
         atan2(2*(w.*z + x.*y), 1 - 2*(y.^2 + z.^2))];
end
