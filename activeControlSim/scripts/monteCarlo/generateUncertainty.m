% function [gainIn, gainOut] = generateUncertainty(inputRange, inflectionPointScale, gains)
% 
%     initialGain = gains(1);    
%     middleGain = gains(2);
%     finalGain = gains(3);
% 
%     inflectionPoint = inflectionPointScale*(inputRange(2) - inputRange(1)) + inputRange(1);
% 
%     gainIn = linspace(inputRange(1), inputRange(2), 20);
%     gainOut = 
% 
% 
% 
% end

x = [0 0.5 1];  y = [1 1.5 -0.75];  s = 0;
[p, x1] = cubic3pt(x, y, s);

xq = linspace(min(x),max(x),200);
plot(x,y,'o', xq, polyval(p, xq - x1))
polyval(polyder(p), 0)            % check: returns s

function [p, x1] = cubic3pt(x, y, s)
% Cubic through (x(1),y(1)), (x(2),y(2)), (x(3),y(3)) with p'(x(1)) = s.
% Returns polyval coefficients in t = x - x1.
x1 = x(1);
t  = x(2:3) - x1;
A  = [t(:).^2, t(:).^3];
r  = y(2:3).' - y(1) - s*t(:);
cd = A \ r;                       % [c; d]
p  = [cd(2) cd(1) s y(1)];        % [d c b a] for polyval
end