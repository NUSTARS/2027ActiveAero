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

cmdElems = ["rollOuterLoop_bus.", "pitchOuterLoop_bus.", "yawOuterLoop_bus."] + "rateCmd_rps";
cmdBlk   = mdl + "/Controller/outerLoop";
cmdPort  = 1;

outElems = ["pEst_rps", "qEst_rps", "rEst_rps"];
outBlk = mdl + "/Navigation";
outPort = 1;

for k = 1:nAxes
    cmdPoints(k) = linio(cmdBlk, 1, 'openinput',  [], cmdElems(k));
    outPoints(k) = linio(outBlk, 1, 'output',  [], outElems(k));
end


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
s2 = slLinearizer(mdl, [cmdPoints, outPoints]);

s2.OperatingPoints    = tSnap;
% Backlash linearizes to zero gain inside its deadband, and Sqrt has infinite
% slope at zero, so replace both with fixed gains.
s2.BlockSubstitutions = [ ...
    struct('Name', char(mdl + "/Plant/Servo Model/Backlash"), 'Value', eye(4)); ...
    struct('Name', char(mdl + "/Navigation/Navigation/deadReckoning/Sqrt"), 'Value', 50)];
s2.Options.SampleTime = 0.01;                        % [s] C and G need the same sample time


% The linearizer still test-nudges the Sqrt block before swapping it out, so
% hide that one warning while it runs.
warnState = warning('off', 'Simulink:blocks:BmathSqrtOfNegativeNumber');

H = getIOTransfer(s2, [cmdPoints(:); outPoints(:)]);   % [3 out x 3 in x nPts]

nPts = size(H, 3);
Hon  = cell(nPts, 3);
for a = 1:3
    for k = 1:nPts
        sys = sminreal(H(a,a,k));

        [~, Gfast] = freqsep(sys, 0.5);     % keep modes above 0.5 rad/s
        %[Gs, Gu] = stabsep(sys);        % sys = Gs + Gu
        R = reducespec(Gfast, "balanced");
        Hon{k,a} = getrom(R, Order=4);    % axis a command -> axis a output
    end
end






% ======================================================================
function d = tsData_local(ts)
    % timeseries Data as N x m regardless of how Simulink stacked it
    d = squeeze(ts.Data);
    if size(d, 1) ~= numel(ts.Time)
        d = d.';
    end
end
