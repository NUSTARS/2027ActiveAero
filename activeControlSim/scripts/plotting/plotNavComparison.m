function plotNavComparison(out, flightLog, blueRaven)
%PLOTNAVCOMPARISON  Overlay simulated nav estimates on the ones the flight
%   computer logged, and optionally on Blue Raven altimeter data.
%
%   plotNavComparison(out, flightLog)
%   plotNavComparison(out, flightLog, blueRaven)
%     out         navUnitTest sim output (out.simout.navigation_bus)
%     flightLog   flight-computer log table with a t_s column
%     blueRaven   struct from loadBlueRaven, or [] for none
%   All are left in the workspace by scripts/unitTests/runNavUnitTest.m.
%
%   Logs recorded without nav_* columns show the simulated trace alone.
%
%   OUTPUT
%     Figures 201-203: startup, the first 60 s of the log
%     Figures 211-213: flight, 20 s before launch to 20 s after lockout
%                      (skipped if the log has no launch)
%   Within each set: attitude/rates/acceleration, NED velocity/position,
%   then biases/flight mode/dynamic pressure.

if nargin < 3, blueRaven = []; end
nav = out.simout.navigation_bus;

% ------------------------------------------------------ time windows
% Launch is the first sample out of IDLE, lockout the first in LOCKOUT. If
% sim and log disagree, the window covers both.
tEnd_s = flightLog.t_s(end);
[launch_s, lockout_s] = flightEvents_local( ...
    nav.flightMode_enum.Time, double(column_local(nav.flightMode_enum, 1)));
if ismember('nav_flightMode_enum', flightLog.Properties.VariableNames)
    [a, b] = flightEvents_local(flightLog.t_s, flightLog.nav_flightMode_enum);
    launch_s  = min(launch_s, a);    % min/max ignore NaN (event not found)
    lockout_s = max(lockout_s, b);
end
if isnan(lockout_s), lockout_s = tEnd_s; end

drawSet_local(200, 'startup', nav, flightLog, blueRaven, [0, min(60, tEnd_s)]);
if isnan(launch_s)
    fprintf('No launch in this log, plotting startup only.\n');
else
    drawSet_local(210, 'flight', nav, flightLog, blueRaven, ...
        [max(launch_s - 20, 0), min(lockout_s + 5, tEnd_s)]);
end

end

% ======================================================================
function [launch_s, lockout_s] = flightEvents_local(t_s, mode)
    % Times of the first non-IDLE and first LOCKOUT samples, NaN if never.
    launch_s  = min([t_s(mode ~= 0); NaN]);
    lockout_s = min([t_s(mode == double(flightMode.LOCKOUT)); NaN]);
end

% ======================================================================
function drawSet_local(figBase, setName, nav, flightLog, blueRaven, tWin_s)
    % Each row: nav bus signal, component, y label. Panels fill row by row.
    drawFigure_local(figBase + 1, ['Nav attitude, rates, acceleration: ' setName], {
        'phiEst_rad',        1, 'Phi [rad]'
        'thetaEst_rad',      1, 'Theta [rad]'
        'psiEst_rad',        1, 'Psi [rad]'
        'pEst_rps',          1, 'P [rad/s]'
        'qEst_rps',          1, 'Q [rad/s]'
        'rEst_rps',          1, 'R [rad/s]'
        'xAccEst_mps2',      1, 'Acc X [m/s^2]'
        'yAccEst_mps2',      1, 'Acc Y [m/s^2]'
        'zAccEst_mps2',      1, 'Acc Z [m/s^2]'
        }, nav, flightLog, blueRaven, tWin_s);

    drawFigure_local(figBase + 2, ['Nav velocity and position (NED): ' setName], {
        'xVelEstNed_mps',    1, 'Vel N [m/s]'
        'yVelEstNed_mps',    1, 'Vel E [m/s]'
        'zVelEstNed_mps',    1, 'Vel D [m/s]'
        'xPosEst_m',         1, 'Pos N [m]'
        'yPosEst_m',         1, 'Pos E [m]'
        'zPosEst_m',         1, 'Pos D [m]'
        }, nav, flightLog, blueRaven, tWin_s);

    drawFigure_local(figBase + 3, ['Nav biases, flight mode, dynamic pressure: ' setName], {
        'accelBias_mps2',    1, 'Acc bias X [m/s^2]'
        'accelBias_mps2',    2, 'Acc bias Y [m/s^2]'
        'accelBias_mps2',    3, 'Acc bias Z [m/s^2]'
        'gyroBias_rps',      1, 'Gyro bias X [rad/s]'
        'gyroBias_rps',      2, 'Gyro bias Y [rad/s]'
        'gyroBias_rps',      3, 'Gyro bias Z [rad/s]'
        'llaBias_na',        1, 'Ref latitude [deg]'
        'llaBias_na',        2, 'Ref longitude [deg]'
        'llaBias_na',        3, 'Ref altitude [m]'
        'flightMode_enum',   1, 'Flight mode'
        'altitudeBias_m',    1, 'Baro alt bias [m]'
        'dynPressureEst_Pa', 1, 'Dyn pressure [Pa]'
        }, nav, flightLog, blueRaven, tWin_s);
end

% ======================================================================
function drawFigure_local(figNum, figName, panels, nav, flightLog, blueRaven, tWin_s)
    simColor = [0 0.4470 0.7410];      % same colors as compareFlightData.m
    flColor  = [0.8500 0.3250 0.0980];
    brColor  = [0.4940 0.1840 0.5560];

    fig = figure(figNum); clf(fig); set(fig, 'Name', figName, 'Color', 'w');
    nRows = size(panels, 1) / 3;
    tl = tiledlayout(fig, nRows, 3, 'TileSpacing', 'compact', 'Padding', 'compact');
    title(tl, figName);
    xlabel(tl, 'Log time [s]');
    ax = gobjects(size(panels, 1), 1);

    for i = 1:size(panels, 1)
        [signal, comp, lbl] = panels{i, :};
        ax(i) = nexttile(tl); hold(ax(i), 'on'); grid(ax(i), 'on');

        % Simulated is drawn wide underneath, the recorded data thin on top,
        % so all stay visible where they agree.
        t  = nav.(signal).Time;
        y  = double(column_local(nav.(signal), comp));
        in = t >= tWin_s(1) & t <= tWin_s(2);
        plot(ax(i), t(in), y(in), '-', 'Color', simColor, 'LineWidth', 3, ...
            'DisplayName', 'Simulated');

        logCol = ['nav_' signal];
        if size(nav.(signal).Data, 1) == 3 || size(nav.(signal).Data, 2) == 3
            logCol = [logCol '_' char('w' + comp)]; %#ok<AGROW>  % _x/_y/_z
        end
        if ismember(logCol, flightLog.Properties.VariableNames)
            in = flightLog.t_s >= tWin_s(1) & flightLog.t_s <= tWin_s(2);
            plot(ax(i), flightLog.t_s(in), flightLog.(logCol)(in), '-', ...
                'Color', flColor, 'LineWidth', 1, 'DisplayName', 'Logged');
        end

        if isfield(blueRaven, signal)
            br = blueRaven.(signal);
            in = br.t >= tWin_s(1) & br.t <= tWin_s(2);
            if any(in)
                plot(ax(i), br.t(in), br.y(in), '-', 'Color', brColor, ...
                    'LineWidth', 1, 'DisplayName', 'Blue Raven');
            end
        end

        ylabel(ax(i), lbl);

        % Don't zoom in on rounding differences in a constant signal.
        yl = ylim(ax(i));
        if diff(yl) < 1e-6 * max(abs(yl))
            ylim(ax(i), mean(yl) + [-1 1] * 1e-3 * max(abs(yl)));
        end
    end

    lgd = legend(ax(1), 'Orientation', 'horizontal');
    lgd.Layout.Tile = 'north';
    linkaxes(ax, 'x');
    xlim(ax(1), tWin_s);
end

% ======================================================================
function y = column_local(ts, comp)
    % One component of a logged signal as a column. Simulink logs vectors
    % as either N-by-3 or 3-by-1-by-N.
    d = squeeze(ts.Data);
    if size(d, 1) ~= numel(ts.Time), d = d.'; end
    y = d(:, comp);
end
