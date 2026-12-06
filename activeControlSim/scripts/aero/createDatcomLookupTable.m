% ------------------------------------------------------------------
% Build aero lookup tables (base coefficients + fin/control contributions)
% for interpolated use in flight simulation.
% ------------------------------------------------------------------

noFinsPath   = 'stardust-nofins-11-19.CSV';   % airframe without fins
withFinsPath = 'stardust-11-19.CSV'; % airframe with fins
tabsPathPos = '11-19-posdelta.out'; % datcom data for tabs
tabsPathNeg = '11-19-negdelta.out'; % datcom data for tabs

% --- Grid sample points for output tables ---
noFinsData   = readtable(noFinsPath);
withFinsData = readtable(withFinsPath);
[~, tabDataPos] = parseDatcomOut(tabsPathPos);
[~, tabDataNeg] = parseDatcomOut(tabsPathNeg);
fullData = sortrows([tabDataPos; tabDataNeg], {'Mach','Delta','Alpha'});

[noFinsData, withFinsData] = flipRocket(noFinsData, withFinsData);
fullData = flipTabs(fullData);

machPoints = sort(unique([fullData.Mach]));
aoaPoints = sort(unique([-fullData.Alpha fullData.Alpha]));
controlPoints = sort(unique([-fullData.Delta fullData.Delta]));

% CP (RAS)
CpBase = interpGrid(noFinsData.Alpha, noFinsData.Mach, noFinsData.CP, aoaPoints, machPoints);

% Fins/Body(RAS) and tabs (DATCOM)
[CaFin, CnFin, CaBase, CnBase] = findFinForce(aoaPoints, machPoints, noFinsData, withFinsData);
[CaTab, CnTab] = findTabForce(aoaPoints, machPoints, controlPoints, fullData);

CaFin = repmat(CaFin, [1 1 numel(controlPoints)]) + CaTab;
CnFin = repmat(CnFin, [1 1 numel(controlPoints)]) + CnTab;

% --- Package and save ---
aeroTables.machPoints     = machPoints;
aeroTables.aoaPoints      = aoaPoints;
aeroTables.controlPoints  = controlPoints;
aeroTables.CpBase         = CpBase;
aeroTables.CaBase         = CaBase;
aeroTables.CnBase         = CnBase;
aeroTables.CnFin          = CnFin;
aeroTables.CaFin          = CaFin;

savePath = fullfile(fileparts(mfilename('fullpath')), '..', '..', 'dataDictionaries', 'aeroTables.mat');
save(savePath, "aeroTables")

% ------------------------------------------------------------------
% findFinForce: compute the fin's contribution to Ca and Cn by
% differencing "with fins" vs "no fins" coefficients (split by 2 fins),
% and pass back the base coefficients too so callers don't need to
% call interpGrid a second time for the same data.
% ------------------------------------------------------------------
function [CaFin, CnFin, CaBase, CnBase] = findFinForce(alphaSamples, machSamples, noFinsData, withFinsData)
    CaBase = interpGrid(noFinsData.Alpha, noFinsData.Mach, noFinsData.CAPower_Off, alphaSamples, machSamples);
    CaFull = interpGrid(withFinsData.Alpha, withFinsData.Mach, withFinsData.CAPower_Off, alphaSamples, machSamples);
    CaFin = (CaFull - CaBase) / 2;   % divide by 2: two fins assumed to contribute equally

    CnBase = interpGrid(noFinsData.Alpha, noFinsData.Mach, noFinsData.CNPower_Off, alphaSamples, machSamples);
    CnFull = interpGrid(withFinsData.Alpha, withFinsData.Mach, withFinsData.CNPower_Off, alphaSamples, machSamples);
    CnFin = (CnFull - CnBase) / 2;
end

% Interpolate tab/control contributions onto the common Mach, angle-of-attack,
% and control-deflection grid for use in the lookup tables.
function [CaTab, CnTab] = findTabForce(alphaSamples, machSamples, deltaSamples, fullData)
    CaTab = interpGrid3D(fullData.Alpha, fullData.Mach, fullData.Delta, ...
        fullData.dCA, alphaSamples, machSamples, deltaSamples) / 2;
    CnTab = interpGrid3D(fullData.Alpha, fullData.Mach, fullData.Delta, ...
        fullData.dCN, alphaSamples, machSamples, deltaSamples) / 2;
end

function fullTable = flipTabs(fullTable)
    %flip table 
    m = fullTable;
    m.Alpha = -m.Alpha;   m.Delta = -m.Delta;
    m.dCL   = -m.dCL;     m.dCN   = -m.dCN;
    % dCDi, dCDmin, dCD, dCA unchanged
    m = m(m.Alpha ~= 0, :);   % keep the original α = 0 rows only once

    fullTable = sortrows([fullTable; m], {'Mach','Delta','Alpha'});

    % Add d = 0
    z = fullTable(fullTable.Delta == 5, :);
    z.Delta(:) = 0;
    z{:, {'dCDi','dCL','dCDmin','dCD','dCN','dCA'}} = 0;

    fullTable = sortrows([fullTable; z], {'Mach','Delta','Alpha'});

end

function [noFinsData, withFinsData] = flipRocket(noFinsData, withFinsData)
m = noFinsData;
m.Alpha = -m.Alpha;
m.CLPower_Off   = -m.CLPower_Off;
m.CLPower_On    = -m.CLPower_On; 
m.CNPower_Off   = -m.CNPower_Off; 
m.CNPower_On   = -m.CNPower_On; 
% rest are unchanged
m = m(m.Alpha ~= 0, :);   % keep the original α = 0 rows only once
noFinsData = sortrows([noFinsData; m], {'Mach','Alpha'});

m = withFinsData;
m.Alpha = -m.Alpha;
m.CLPower_Off   = -m.CLPower_Off;
m.CLPower_On    = -m.CLPower_On; 
m.CNPower_Off   = -m.CNPower_Off; 
m.CNPower_On   = -m.CNPower_On; 
m.CNalpha_0To4Deg__perRad_ = -m.CNalpha_0To4Deg__perRad_;
% rest are unchanged
m = m(m.Alpha ~= 0, :);   % keep the original α = 0 rows only once
withFinsData = sortrows([withFinsData; m], {'Mach','Alpha'});
end


% ------------------------------------------------------------------
% interpGrid: pivot scattered (dataX, dataY, dataZ) samples into a
% regular grid over unique dataX/dataY values, then bilinearly
% interpolate that grid at (xSamples, ySamples).
% ------------------------------------------------------------------
function gridOut = interpGrid(dataX, dataY, dataZ, xSamples, ySamples)
    xUnique = unique(dataX);
    yUnique = unique(dataY);

    gridValues = nan(numel(yUnique), numel(xUnique));
    for i = 1:height(dataX)
        row = yUnique == dataY(i);
        col = xUnique == dataX(i);
        gridValues(row, col) = dataZ(i);
    end

    [Xq, Yq] = meshgrid(xSamples, ySamples);
    gridOut = interp2(xUnique, yUnique, gridValues, Xq, Yq);
end

% ------------------------------------------------------------------
% interpGrid: pivot scattered (dataX, dataY, dataW) samples into a
% regular grid over unique dataX/dataY values, then bilinearly
% interpolate that grid at (xSamples, ySamples).
% ------------------------------------------------------------------
function gridOut = interpGrid3D(dataX, dataY, dataW, dataZ, xSamples, ySamples, wSamples)
xUnique = unique(dataX);
yUnique = unique(dataY);
wUnique = unique(dataW);

gridValues = nan(numel(yUnique), numel(xUnique), numel(wUnique));
for i = 1:height(dataX)
    row = yUnique == dataY(i);
    col = xUnique == dataX(i);
    layer = wUnique == dataW(i);
    gridValues(row, col, layer) = dataZ(i);
end

[Xq, Yq, Wq] = meshgrid(xSamples, ySamples, wSamples);
gridOut = interp3(xUnique, yUnique, wUnique, gridValues, Xq, Yq, Wq);
end