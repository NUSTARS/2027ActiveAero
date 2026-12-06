%STABILITYANALYSIS  Gain and phase margins of the roll, pitch and yaw
%   control loops at several airspeeds along the coast phase.
%
%   Run runModel first: this reads results/simResults.mat.
%
%   1. Loads the latest saved run to get airspeed vs time.
%   2. Finds the coast-phase time (after max speed, before apogee) where
%      the airspeed equals each value in velList_mps.
%   3. Linearizes the model at those times. The linearizer runs its own sim
%      with the current parameters, so new gains take effect without
%      rerunning runModel.
%   4. Tabulates the margins of the inner (rate) and outer (attitude) loops.
%   5. Plots the Bode diagrams, one figure per axis.
%   6. Plots the saved run's deflection commands, with a dot at each
%      linearization point.
%
%   Leaves in the workspace:
%     results  table: loop, axis, airspeed, gain margin, phase margin, crossover
%     Lfast    {nPts x nAxes} inner-loop transfer functions (slow plant modes removed)
%     Lol      {nPts x nAxes} outer-loop transfer functions
%
%   NOTES
%     - Rerun runModel after changing things like the motor or mass: the
%       snapshot times come from the saved run.
%     - The margins leave out the servo backlash (see BlockSubstitutions).
%     - Any test step you add to the model shows up in the snapshots after
%       it -- disable it before running this.

buildDataDictionaries; 
mdl = "activeControlSim";
load_system(mdl);

velList_mps = [275 250 200 100 50];

axisNames = ["Roll", "Pitch", "Yaw"];
nAxes     = numel(axisNames);
errILPts    = mdl + "/Controller/innerLoop/calcErrorInnerLoop/" + ["3", "1", "2"]; % pError, qError, rError [rad/s]
errOLPts    = mdl + "/Controller/outerLoop/calcErrorOuterLoop/" + ["3", "1", "2"]; % phiError, thetaError, psiError [rad]
finPt = mdl + "/Controller/2"; % fin commands [deg], where the loop is split into controller and plant
loopConnectPt = mdl + "/Controller/outerLoop/1"; % outerLoop_bus (body-rate commands)

% ---- 1. Latest saved run (from runModel) -> airspeed history ----------
repoRoot    = fileparts(fileparts(fileparts(mfilename('fullpath'))));
resultsFile = fullfile(repoRoot, 'results', 'simResults.mat');
if ~isfile(resultsFile)
    error('stabilityAnalysis:noResults', '%s not found -- run runModel first.', resultsFile);
end
saved   = load(resultsFile, 'out');
nominal = saved.out;
env  = nominal.simout.plant_bus.enviroment_bus;   % 'enviroment' spelling matches the bus
tEnv = env.airspeed_mps.Time;
Vair = vecnorm(tsData_local(env.airspeed_mps), 2, 2);
aSnd = tsData_local(env.a_mps);
rho  = tsData_local(env.rho_kgpm3);

% ---- 2. Coast-phase snapshot times ------------------------------------
[~, iMax] = max(Vair);
iApo = iMax + find(diff(Vair(iMax:end)) > 0, 1) - 1;    % first speed minimum after burnout
if isempty(iApo), iApo = numel(Vair); end
[Vc, ia] = unique(Vair(iMax:iApo));                    % monotonic for interp1
tc = tEnv(iMax:iApo);
tc = tc(ia);

tSnap = interp1(Vc, tc, velList_mps);
keep  = ~isnan(tSnap);
if any(~keep)
    warning('linearizeSystem:outOfRange', ...
        'Skipping airspeeds outside the coast range [%.0f, %.0f] m/s: %s', ...
        Vc(1), Vc(end), mat2str(velList_mps(~keep)));
end
velList_mps = velList_mps(keep);
tSnap = tSnap(keep);
nPts  = numel(tSnap);
if nPts == 0
    error('linearizeSystem:noPoints', 'No requested airspeed falls in the coast phase.');
end

% ---- 3. Linearize at every snapshot in one sim ------------------------
% Inner loops: split at the fin commands, with the outer loops opened.
%   C = rate error -> fin commands (controller)
%   G = fin commands -> rate error (servo, plant, sensors, nav)
s2 = slLinearizer(mdl, [errILPts, errOLPts, loopConnectPt, finPt]);
s2.OperatingPoints    = tSnap;
% Backlash linearizes to zero gain inside its deadband, and Sqrt has infinite
% slope at zero, so replace both with fixed gains.
s2.BlockSubstitutions = [ ...
    struct('Name', char(mdl + "/Plant/Servo Model/Backlash"), 'Value', eye(4)); ...
    struct('Name', char(mdl + "/Navigation/Navigation/deadReckoning/Sqrt"), 'Value', 50)];
s2.Options.SampleTime = 0.01;                        % [s] C and G need the same sample time

openPts = [finPt, loopConnectPt];
% The linearizer still test-nudges the Sqrt block before swapping it out, so
% hide that one warning while it runs.
warnState = warning('off', 'Simulink:blocks:BmathSqrtOfNegativeNumber');
C = getIOTransfer(s2, errILPts, finPt, openPts);       % [4 fins x 3 axes x nPts]
G = getIOTransfer(s2, finPt, errILPts, openPts);       % [3 axes x 4 fins x nPts]

Lfast = cell(nPts, nAxes);
for a = 1:nAxes
    for k = 1:nPts
        [~, Gfast] = freqsep(G(a,:,k), 0.5);         % drop plant modes below 0.5 rad/s
        Lfast{k,a} = -Gfast * C(:,a,k);              % minus: G already includes the error's minus sign
    end
end

% Outer loops: opened at one attitude error at a time, everything else closed.
% No freqsep here, the attitude response is itself a slow mode.
Lol = cell(nPts, nAxes);
for a = 1:nAxes
    T = getLoopTransfer(s2, errOLPts(a), -1);
    for k = 1:nPts, Lol{k,a} = T(:,:,k); end
end
warning(warnState);


% ---- 4. Margins at the main crossover ---------------------------------
loopNames = ["Inner", "Outer"];
loops     = {Lfast, Lol};
wMin      = [1, 0.5];                   % [rad/s] ignore slow crossovers, per loop
nLoops    = numel(loopNames);
[GM_dB, PM_deg, wc_rps] = deal(nan(nPts, nAxes, nLoops));
for l = 1:nLoops
    for a = 1:nAxes
        for k = 1:nPts
            [GM_dB(k,a,l), PM_deg(k,a,l), wc_rps(k,a,l)] = margins_local(loops{l}{k,a}, wMin(l));
        end
    end
end
[kk, aa, ll] = ndgrid(1:nPts, 1:nAxes, 1:nLoops);
results = table(reshape(loopNames(ll(:)), [], 1), reshape(axisNames(aa(:)), [], 1), reshape(velList_mps(kk(:)), [], 1), ...
    GM_dB(:), PM_deg(:), wc_rps(:), 'VariableNames', {'loop', 'axis', 'airspeed_mps', 'GM_dB', 'PM_deg', 'wc_rps'})

% ---- 5. Margin plots: one figure per axis, inner loop left, outer right
plotRange = {[0.1 300], [0.5 100]};     % [rad/s] per loop
for a = 1:nAxes
    fig = figure('Name', axisNames(a) + " loop margins");
    tBode = tiledlayout(fig, 1, nLoops, 'TileSpacing', 'compact', 'Padding', 'compact');
    for l = 1:nLoops
        sys = loops{l}(:,a);
        for k = 1:nPts, sys{k}.InputName = ''; sys{k}.OutputName = ''; end   % drop the long From/To labels
        bp = bodeplot(tBode, sys{:}, num2cell(plotRange{l}));
        bp.Layout.Tile = l;
        bp.PhaseMatchingEnabled   = true;               % keep the curves on the same 360 deg branch
        bp.PhaseMatchingFrequency = 1;
        bp.PhaseMatchingValue     = -90;
        bp.Characteristics.AllStabilityMargins.Visible = 'on';
        bp.XLimits = plotRange{l};
        bp.Title.String = axisNames(a) + " " + lower(loopNames(l)) + " loop";
        grid(bp, 'on');
        legend(bp, compose('%.0f m/s: GM %.1f dB, PM %.1f deg', velList_mps(:), GM_dB(:,a,l), PM_deg(:,a,l)), 'Location', 'southwest');
    end
end

% ---- 6. Deflection commands (before fin mapping), dots = linearization points
figure('Name', 'Linearization points', 'Color', 'w');
tCmd = tiledlayout(nAxes, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
ptColors = lines(nPts);                 % same colors as the margin plots
for a = 1:nAxes
    cmd  = nominal.simout.controller_bus.innerLoop_bus.(lower(axisNames(a)) + "InnerLoop_bus").control_deg;
    tCtl = cmd.Time;
    dCmd = tsData_local(cmd);
    [~, iSnap] = min(abs(tCtl - tSnap), [], 1);

    ax = nexttile(tCmd); hold(ax, 'on'); grid(ax, 'on');
    plot(ax, tCtl, dCmd, '-', 'Color', [0.5 0.5 0.5], 'LineWidth', 1.2);
    hDot = gobjects(nPts, 1);
    for k = 1:nPts
        hDot(k) = plot(ax, tSnap(k), dCmd(iSnap(k)), 'o', 'MarkerSize', 7, ...
            'MarkerFaceColor', ptColors(k,:), 'MarkerEdgeColor', 'k');
    end
    title(ax, axisNames(a)); ylabel(ax, 'command [deg]');
    if a == nAxes, xlabel(ax, 'Time [s]'); end
end
lgd = legend(hDot, compose('%.0f m/s', velList_mps(:)), 'Orientation', 'horizontal');
lgd.Layout.Tile = 'north';

% ======================================================================
function [gm, pm, wc] = margins_local(L, wMin)
    % smallest gain [dB] and phase [deg] margin above wMin, like margin()
    [gm, pm, wc] = deal(nan);
    m  = allmargin(L);
    g  = 20*log10(m.GainMargin(m.GMFrequency > wMin));
    iP = find(m.PMFrequency > wMin);
    [~, iG] = min(abs(g));
    if ~isempty(iG), gm = g(iG); end
    [~, j] = min(abs(m.PhaseMargin(iP)));
    if ~isempty(j), pm = m.PhaseMargin(iP(j)); wc = m.PMFrequency(iP(j)); end
end

% ======================================================================
function d = tsData_local(ts)
    % timeseries Data as N x m regardless of how Simulink stacked it
    d = squeeze(ts.Data);
    if size(d, 1) ~= numel(ts.Time)
        d = d.';
    end
end
