%% AxoGraph Viewer v2
% AY edit 06-08-26 (with lots of help from Gemini)

function AxoGraphViewer_v2()
    clc;
    clear all;
    close all;

    % =========================================================================
    % USER CONFIGURATION: Set your default data directory here
    % =========================================================================
    defaultDir = ''; 
    % =========================================================================

    % 1. Navigate to default directory and load data safely
    oldDir = pwd; 
    if ~isempty(defaultDir) && isfolder(defaultDir)
        cd(defaultDir);
    else
        if ~isempty(defaultDir)
            warning('The specified default directory was not found. Falling back to current folder.');
        end
        defaultDir = pwd; 
    end
    
    try
        [data, hd] = importaxographx(defaultDir);
    catch
        [data, hd] = importaxographx();
    end
    
    cd(oldDir); 
    
    % 2. Package everything into a local application structure
    st.data_time = data(:, 1);
    st.data_signal = data(:, 2:end);
    st.original_data_signal = data(:, 2:end); 
    
    st.nChans = size(unique({hd.YCol.title}), 2) - 1;
    st.nSweeps = size(st.data_signal, 2) / st.nChans;
    
    chan_names = {hd.YCol(2:end).title}; 
    st.chan_names = chan_names(1:st.nChans);
    
    % DYNAMIC UNIT DETECTOR: Convert current traces from Amperes to pA automatically
    for chan = 1:st.nChans
        current_name = st.chan_names{chan};
        if contains(lower(current_name), 'current') || contains(lower(current_name), 'in')
            chan_cols = chan : st.nChans : size(st.data_signal, 2);
            if max(abs(st.data_signal(:, chan_cols)), [], 'all') < 1e-3
                st.data_signal(:, chan_cols) = st.data_signal(:, chan_cols) * 1e12;
                st.original_data_signal(:, chan_cols) = st.original_data_signal(:, chan_cols) * 1e12;
            end
        end
    end
    
    st.i = 1;               
    st.activeChan = 1;      
    st.exclude_sweeps = [];
    st.is_previewing_average = false;
    st.is_overlay_mode = false; 
    st.avgData = [];

    %% Coordinate Math for Centering the Figure
    screenGeom = get(0, 'ScreenSize'); 
    scrW = screenGeom(3);
    scrH = screenGeom(4);
    
    figW = 800; 
    figH = 600;
    figLeft = (scrW - figW) / 2;
    figBottom = (scrH - figH) / 2;

    %% Setup Figure and Layout
    st.fig = figure('Name', 'MatLabxoGraph v2 - Sweep #1', ...
                    'NumberTitle', 'off', ...
                    'Position', [figLeft, figBottom, figW, figH], ...
                    'DoubleBuffer', 'on', ...
                    'Visible', 'off'); 

    st.t = tiledlayout(st.fig, st.nChans, 1);
    title(st.t, "MatLabxoGraph v2");
    subtitle(st.t, "[< / >] Sweeps, [C] Chan, [L] List, [Q] Quit");

    st.ax = [];
    st.p = [];
    for chan = 1:st.nChans
        st.ax(chan) = nexttile(st.t);
        
        current_name = st.chan_names{chan};
        if contains(lower(current_name), 'current') || contains(lower(current_name), 'in')
            y_label_str = sprintf('%s (pA)', current_name);
        else
            y_label_str = current_name;
        end
        
        st.p(chan) = plot(st.ax(chan), st.data_time, st.data_signal(:, chan), 'Color', [0.6 0.6 0.6]); 
        ylabel(st.ax(chan), y_label_str);
        axis(st.ax(chan), 'auto'); 
        set(st.ax(chan), 'SortMethod', 'depth'); 
    end
    
    linkaxes(st.ax, 'x');
    set(st.fig, 'UserData', st);
    set(st.fig, 'WindowKeyPressFcn', @myKeyPressCallback);
    
    updatePlotDisplay(st.fig);
    set(st.fig, 'Visible', 'on'); 
end

%% --- The Keypress Callback Function ---
function myKeyPressCallback(src, event)
    st = get(src, 'UserData');
    keyPressed = event.Character; 

    if isempty(keyPressed)
        keyPressed = event.Key;
    end

    if st.is_previewing_average
        switch keyPressed
            case 'e'
                exportCurrentLayoutAsSVG(st.t, st.i);
                return;
            case 'l'
                openFunctionListWindow(src);
                return;
            otherwise
                st.is_previewing_average = false;
                set(src, 'UserData', st); 
                updatePlotDisplay(src);
                return;
        end
    end

    switch keyPressed
        case {'return', char(13), 'enter'} 
            st.is_overlay_mode = ~st.is_overlay_mode;
            set(src, 'UserData', st);
            updatePlotDisplay(src);

        case 'c'
            st.activeChan = st.activeChan + 1;
            if st.activeChan > st.nChans, st.activeChan = 1; end
            set(src, 'UserData', st);
            updatePlotDisplay(src);
            
        case 'b'
            subtractBaseline(src);
            
        case '1'
            normalizeTraces(src);
            
        case 'f'
            lowPassFilter(src);
            
        case 'r'
            confirmAndResetData(src);
            
        case 'l'
            openFunctionListWindow(src);
            
        case {'<', ',', 'leftarrow'}
            st.is_overlay_mode = false; 
            st.i = st.i - 1;
            if st.i < 1, st.i = 1; end
            set(src, 'UserData', st);
            updatePlotDisplay(src);
            
        case {'>', '.', 'rightarrow'}
            st.is_overlay_mode = false; 
            st.i = st.i + 1;
            if st.i > st.nSweeps, st.i = st.nSweeps; end
            set(src, 'UserData', st);
            updatePlotDisplay(src);
            
        case 'x'
            if ~any(st.exclude_sweeps == st.i)
                st.exclude_sweeps = [st.exclude_sweeps, st.i];
            else
                st.exclude_sweeps(st.exclude_sweeps == st.i) = [];
            end
            set(src, 'UserData', st);
            updatePlotDisplay(src);
            
        case 'a'
            [isAveraged, avgData] = computeSweepAverage(st.data_signal, st.exclude_sweeps, st.nSweeps, st.nChans);
            if isAveraged
                st.avgData = avgData;
                st.is_previewing_average = true;
                st.is_overlay_mode = false; 
                set(src, 'UserData', st);
                updatePlotDisplay(src);
            end
            
        case 'e'
            exportCurrentLayoutAsSVG(st.t, st.i);
            
        case 'q'
            disp('Exited viewer.');
            delete(src); 
    end
end

%% --- Render Helper ---
function updatePlotDisplay(figHandle)
    st = get(figHandle, 'UserData');
    
    delete(findall(figHandle, 'Tag', 'calc_shade'));
    drawnow;
    
    for chan = 1:st.nChans
        if isgraphics(st.ax(chan))
            allLines = findobj(st.ax(chan), 'Type', 'line');
            for idx = 1:length(allLines)
                if allLines(idx) ~= st.p(chan)
                    delete(allLines(idx));
                end
            end
        end
    end
    
    % BRANCH 1: Previewing Average Trace Window
    if st.is_previewing_average
        for chan = 1:st.nChans
            if ~isgraphics(st.p(chan))
                hold(st.ax(chan), 'on');
                st.p(chan) = plot(st.ax(chan), st.data_time, zeros(size(st.data_time)), 'LineWidth', 1.0);
                hold(st.ax(chan), 'off');
            end
            
            set(st.p(chan), 'YData', st.avgData(:, chan));
            if chan == st.activeChan
                set(st.p(chan), 'Color', 'blue', 'LineWidth', 1.5); 
            else
                set(st.p(chan), 'Color', [0.7 0.7 1.0], 'LineWidth', 1.0); 
            end
            axis(st.ax(chan), 'auto');
        end
        set(st.fig, 'Name', 'MatLabxoGraph v2 - DISPLAYING AVERAGED TRACE ([E] Export, [L] Functions, [Any Key] Exit)');

    % BRANCH 2: Standard Overlay Mode View Window
    elseif st.is_overlay_mode
        valid_sweeps = setdiff(1:st.nSweeps, st.exclude_sweeps);
        
        for chan = 1:st.nChans
            if ~isgraphics(st.p(chan))
                hold(st.ax(chan), 'on');
                st.p(chan) = plot(st.ax(chan), st.data_time, zeros(size(st.data_time)), 'LineWidth', 1.0);
            end
            
            hold(st.ax(chan), 'on');
            for sw = valid_sweeps
                col_idx = (sw - 1) * st.nChans + chan;
                
                if sw == st.i
                    set(st.p(chan), 'YData', st.data_signal(:, col_idx));
                    if chan == st.activeChan
                        set(st.p(chan), 'Color', [0.0 0.0 0.0], 'LineWidth', 1.5);
                    else
                        set(st.p(chan), 'Color', [0.4 0.4 0.4], 'LineWidth', 1.0);
                    end
                    uistack(st.p(chan), 'top');
                else
                    if chan == st.activeChan
                        plot(st.ax(chan), st.data_time, st.data_signal(:, col_idx), 'Color', [0.0 0.45 0.74 0.35], 'LineWidth', 0.8);
                    else
                        plot(st.ax(chan), st.data_time, st.data_signal(:, col_idx), 'Color', [0.7 0.7 0.7 0.25], 'LineWidth', 0.5);
                    end
                end
            end
            hold(st.ax(chan), 'off');
            axis(st.ax(chan), 'auto');
        end
        
        set(st.fig, 'Name', sprintf('MatLabxoGraph v2 - OVERLAYING UNEXCLUDED SWEEPS (Active Channel: %s)', st.chan_names{st.activeChan}));
        
    % BRANCH 3: Single Sweep Mode View Window (Standard Mode)
    else
        is_excluded = any(st.exclude_sweeps == st.i);
        status_str = '';
        if is_excluded, status_str = ' [EXCLUDED]'; end
        
        for chan = 1:st.nChans
            if ~isgraphics(st.p(chan))
                hold(st.ax(chan), 'on');
                st.p(chan) = plot(st.ax(chan), st.data_time, zeros(size(st.data_time)), 'LineWidth', 1.0);
                hold(st.ax(chan), 'off');
            end
            
            col_idx = (st.i - 1) * st.nChans + chan; 
            set(st.p(chan), 'YData', st.data_signal(:, col_idx));
            
            if is_excluded
                if chan == st.activeChan
                    set(st.p(chan), 'Color', [1.0 0.2 0.2], 'LineWidth', 1.5); 
                else
                    set(st.p(chan), 'Color', [0.85 0.7 0.7], 'LineWidth', 1.0); 
                end
            else
                if chan == st.activeChan
                    set(st.p(chan), 'Color', [0.0 0.0 0.0], 'LineWidth', 1.5); 
                else
                    set(st.p(chan), 'Color', [0.75 0.75 0.75], 'LineWidth', 1.0); 
                end
            end
            
            axis(st.ax(chan), 'auto'); 
        end
        
        set(st.fig, 'Name', sprintf('MatLabxoGraph v2 - Sweep #%d/%d | Active Channel: %s%s', ...
            st.i, st.nSweeps, st.chan_names{st.activeChan}, status_str));
    end
    drawnow limitrate;
end

%% --- UI Windows & Routing Callbacks ---
function openFunctionListWindow(mainFigHandle)
    mainPos = get(mainFigHandle, 'Position'); 
    listW = 300; listH = 480;
    listLeft = mainPos(1) - listW - 10; 
    listBottom = mainPos(2) + (mainPos(4) - listH)/2; 
    if listLeft < 1, listLeft = 10; end
    
    listFig = uifigure('Name', 'Available Functions', 'Position', [listLeft, listBottom, listW, listH]);
    uilabel(listFig, 'Text', 'Select a function to execute:', 'Position', [20, 445, 260, 20], 'FontWeight', 'bold');
    functionNames = {'Average Traces'; 'Subtract Baseline'; 'Normalize Traces'; 'Low Pass Filter'; 'Calculate Peaks'; 'Measure SD & AUC'; 'Reset to Imported Data'; 'Export Current Sweep to SVG'; 'Export Current Sweep to CSV'; 'Reset Axis Scaling'};
    uilistbox(listFig, 'Items', functionNames, 'Position', [20, 60, 260, 370], ...
        'ValueChangedFcn', @(src, event) functionSelectedCallback(src.Value, mainFigHandle));
    uibutton(listFig, 'Text', 'Close', 'Position', [100, 15, 100, 30], 'ButtonPushedFcn', @(src, event) delete(listFig));
end

function functionSelectedCallback(selectedFunction, mainFigHandle)
    st = get(mainFigHandle, 'UserData');
    switch selectedFunction
        case 'Average Traces'
            uialert(mainFigHandle, 'Press key [A] on your main window to run custom range averaging.', 'Shortcut Info');
        case 'Subtract Baseline'
            subtractBaseline(mainFigHandle);
        case 'Normalize Traces'
            normalizeTraces(mainFigHandle);
        case 'Low Pass Filter'
            lowPassFilter(mainFigHandle);
        case 'Calculate Peaks'
            calculatePeaks(mainFigHandle);
        case 'Measure SD & AUC'
            measureSDAndAUC(mainFigHandle);
        case 'Reset to Imported Data'
            confirmAndResetData(mainFigHandle);
        case 'Export Current Sweep to SVG'
            exportCurrentLayoutAsSVG(st.t, st.i);
        case 'Export Current Sweep to CSV'
            exportCurrentSweepToCSV(st.data_time, st.data_signal, st.i, st.nChans, st.chan_names);
        case 'Reset Axis Scaling'
            for chan = 1:st.nChans, axis(st.ax(chan), 'auto'); end
    end
end

%% --- REUSABLE INTERACTIVE SHADING HELPER FUNCTION ---
function [time_range, success] = selectTimeRangeWithShading(mainFigHandle, targetAx, promptStr, dialogTitle, defaultRangeStr)
    st = get(mainFigHandle, 'UserData');
    success = false;
    time_range = [];
    user_confirmed = false;
    current_range_str = defaultRangeStr;
    
    while ~user_confirmed
        answer = inputdlg({promptStr}, dialogTitle, [1 50], {current_range_str});
        if isempty(answer)
            delete(findall(targetAx, 'Tag', 'calc_shade'));
            drawnow;
            return; 
        end
        
        current_range_str = answer{1};
        try
            time_range = str2num(strrep(current_range_str, '-', ' '));
            if length(time_range) ~= 2, error('Invalid range length'); end
            search_indices = find(st.data_time >= time_range(1) & st.data_time <= time_range(2));
        catch
            errordlg('Invalid format. Please enter as: Min - Max', 'Format Error'); continue;
        end
        
        if isempty(search_indices)
            errordlg('No data indices found within selected time window.', 'Range Error'); continue;
        end
        
        delete(findall(targetAx, 'Tag', 'calc_shade'));
        y_limits = ylim(targetAx);
        
        hold(targetAx, 'on');
        patch('Parent', targetAx, ...
            'XData', [time_range(1), time_range(2), time_range(2), time_range(1)], ...
            'YData', [y_limits(1), y_limits(1), y_limits(2), y_limits(2)], ...
            'FaceColor', [0, 0.45, 0.74], ...
            'FaceAlpha', 0.20, ...
            'EdgeColor', 'none', ...
            'Tag', 'calc_shade', ...
            'HandleVisibility', 'off', ...
            'XLimInclude', 'off', ...
            'YLimInclude', 'off');
        hold(targetAx, 'off');
        uistack(findall(targetAx, 'Tag', 'calc_shade'), 'bottom');
        drawnow;
        
        choice = uiconfirm(mainFigHandle, ...
            'Shaded range window visible on track. Accept limits or adjust endpoints?', ...
            'Confirm Window Range', ...
            'Options', {'Accept', 'Adjust Range'}, ...
            'DefaultOption', 1, 'Icon', 'question');
            
        if strcmp(choice, 'Accept')
            user_confirmed = true;
            success = true;
        end
    end
    delete(findall(targetAx, 'Tag', 'calc_shade'));
    drawnow;
end

%% --- Analysis & Data Modification Functions ---

function confirmAndResetData(mainFigHandle)
    st = get(mainFigHandle, 'UserData');
    selection = uiconfirm(mainFigHandle, ...
        'Are you sure you want to discard all filter modifications, normalizations, and baseline transformations? This will reload the raw data matrix.', ...
        'Confirm Data Reset', ...
        'Options', {'Reset Data', 'Cancel'}, ...
        'DefaultOption', 2, ...
        'CancelOption', 2, ...
        'Icon', 'warning');
        
    if strcmp(selection, 'Reset Data')
        st.data_signal = st.original_data_signal;
        set(mainFigHandle, 'UserData', st);
        updatePlotDisplay(mainFigHandle);
        title(st.t, "MatLabxoGraph v2 - Data Reset to Raw Original Matrix");
    end
end

function subtractBaseline(mainFigHandle)
    st = get(mainFigHandle, 'UserData');
    target_ax = st.ax(st.activeChan);
    prompt_str = sprintf('Enter baseline time range for %s:', st.chan_names{st.activeChan});
    default_str = '0.12 - 0.40';
    
    [time_range, success] = selectTimeRangeWithShading(mainFigHandle, target_ax, prompt_str, 'Subtract Baseline (Selected Channel)', default_str);
    if ~success, return; end
    
    time_indices = find(st.data_time >= time_range(1) & st.data_time <= time_range(2));
    chan_cols = st.activeChan : st.nChans : size(st.data_signal, 2);
    baselines = mean(st.data_signal(time_indices, chan_cols), 1);
    st.data_signal(:, chan_cols) = st.data_signal(:, chan_cols) - baselines;
    
    delete(findall(mainFigHandle, 'Tag', 'calc_shade'));
    drawnow;
    
    set(mainFigHandle, 'UserData', st);
    updatePlotDisplay(mainFigHandle);
    title(st.t, sprintf('%s: Baseline Subtracted (Range: %.2f - %.2f)', st.chan_names{st.activeChan}, time_range(1), time_range(2)));
end

function columnIdx = getTargetColumnIndex(swIdx, activeChan, nChans)
    columnIdx = (swIdx - 1) * nChans + activeChan;
end

function normalizeTraces(mainFigHandle)
    st = get(mainFigHandle, 'UserData');
    target_ax = st.ax(st.activeChan);
    prompt_str = sprintf('Enter time range to normalize %s:', st.chan_names{st.activeChan});
    default_str = '0.12 - 0.40';
    
    [time_range, success] = selectTimeRangeWithShading(mainFigHandle, target_ax, prompt_str, 'Normalize Traces (Selected Channel)', default_str);
    if ~success, return; end
    
    normType = listdlg('PromptString', 'Select normalization method:', ...
                       'SelectionMode', 'single', ...
                       'ListString', {'Average Value (Default)', 'Peak Amplitude'}, ...
                       'InitialValue', 1, ...
                       'Name', 'Normalization Method', ...
                       'ListSize', [250, 80]);
    if isempty(normType)
        delete(findall(mainFigHandle, 'Tag', 'calc_shade'));
        drawnow;
        return; 
    end 
    
    time_indices = find(st.data_time >= time_range(1) & st.data_time <= time_range(2));
    chan_cols = st.activeChan : st.nChans : size(st.data_signal, 2);
    
    if normType == 1
        scale_factors = mean(abs(st.data_signal(time_indices, chan_cols)), 1);
        method_str = 'Average Value';
    else
        scale_factors = max(abs(st.data_signal(time_indices, chan_cols)), [], 1);
        method_str = 'Peak Amplitude';
    end
    
    scale_factors(scale_factors == 0) = 1;
    st.data_signal(:, chan_cols) = st.data_signal(:, chan_cols) ./ scale_factors;
    
    delete(findall(mainFigHandle, 'Tag', 'calc_shade'));
    drawnow;
    
    set(mainFigHandle, 'UserData', st);
    updatePlotDisplay(mainFigHandle);
    title(st.t, sprintf('%s: Normalized to %s (Range: %.2f - %.2f)', st.chan_names{st.activeChan}, method_str, time_range(1), time_range(2)));
end

function lowPassFilter(mainFigHandle)
    st = get(mainFigHandle, 'UserData');
    default_freq_str = '500';
    answer = inputdlg({sprintf('Enter low pass filter cutoff frequency for %s (Hz):', st.chan_names{st.activeChan})}, ...
                      'Low Pass Filter (Selected Channel)', [1 50], {default_freq_str});
    if isempty(answer), return; end
    try
        cutoff_freq = str2double(answer{1});
        if isnan(cutoff_freq) || cutoff_freq <= 0
            error('Invalid entry');
        end
    catch
        errordlg('Please enter a valid positive frequency value.', 'Format Error'); return;
    end
    
    sampling_interval = mean(diff(st.data_time)); 
    fs = 1 / sampling_interval;                  
    nyquist = fs / 2;
    
    if cutoff_freq >= nyquist
        errordlg(sprintf('Cutoff frequency must be less than the Nyquist frequency (%.1f Hz).', nyquist), 'Filter Error');
        return;
    end
    
    [b, a] = butter(4, cutoff_freq / nyquist, 'low');
    chan_cols = st.activeChan : st.nChans : size(st.data_signal, 2);
    st.data_signal(:, chan_cols) = filtfilt(b, a, st.data_signal(:, chan_cols));
    
    set(mainFigHandle, 'UserData', st);
    updatePlotDisplay(mainFigHandle);
    title(st.t, sprintf('%s: Low Pass Filtered (Cutoff: %.1f Hz)', st.chan_names{st.activeChan}, cutoff_freq));
end

function calculatePeaks(mainFigHandle)
    st = get(mainFigHandle, 'UserData');
    current_chan_name = st.chan_names{st.activeChan};
    
    if contains(lower(current_chan_name), 'current') || contains(lower(current_chan_name), 'in')
        amp_unit = "pA";
    else
        amp_unit = "Units";
    end

    target_ax = st.ax(st.activeChan);
    prompt_str = sprintf('Enter time range to analyze peak/kinetics for %s:', current_chan_name);
    
    if st.is_previewing_average
        sweep_data = st.avgData(:, st.activeChan);
    else
        current_col = getTargetColumnIndex(st.i, st.activeChan, st.nChans);
        sweep_data = st.data_signal(:, current_col);
    end
    
    baseline_val = sweep_data(1);
    deviation_profile = sweep_data - baseline_val;
    [max_pos, pos_idx] = max(deviation_profile);
    [min_neg, neg_idx] = min(deviation_profile);
    
    if abs(max_pos) >= abs(min_neg)
        global_peak_idx = pos_idx;
    else
        global_peak_idx = neg_idx;
    end
    
    peak_time_center = st.data_time(global_peak_idx);
    window_start = max(st.data_time(1), peak_time_center - 1.0);
    window_end = min(st.data_time(end), peak_time_center + 1.0);
    
    default_range_str = sprintf('%.2f - %.2f', window_start, window_end);
    
    [time_range, success] = selectTimeRangeWithShading(mainFigHandle, target_ax, prompt_str, 'Calculate Peaks & Kinetics', default_range_str);
    if ~success, return; end
    
    search_indices = find(st.data_time >= time_range(1) & st.data_time <= time_range(2));
    sampling_interval = mean(diff(st.data_time)); 
    if st.data_time(end) < 10
        half_window_time = 0.0005; time_unit = "s"; tau_unit = "s";
    else
        half_window_time = 0.5; time_unit = "ms"; tau_unit = "ms";
    end
    points_half_window = round(half_window_time / sampling_interval);
    
    if st.is_previewing_average
        sweeps_to_process = 1; 
        windowTitle = sprintf('Metrics: Averaged Trace - Channel %s', current_chan_name);
        textW = 960; textH = 180;
    elseif st.is_overlay_mode
        sweeps_to_process = setdiff(1:st.nSweeps, st.exclude_sweeps);
        windowTitle = sprintf('Overlay Metrics: Channel %s', current_chan_name);
        textW = 960; textH = 340; 
    else
        sweeps_to_process = st.i;
        windowTitle = sprintf('Metrics: Sweep %d', st.i);
        textW = 960; textH = 180;
    end
    
    reportStr = string(""); 
    header_amp = sprintf('AVG PEAK AMP (%s)', amp_unit);
    header_time = sprintf('PEAK TIME (%s)', time_unit);
    header_rise = sprintf('10-90%% RISE (%s)', time_unit);
    header_hw = sprintf('HALF-WIDTH (%s)', time_unit);
    header_decay = sprintf('DECAY TIME (%s)', time_unit);
    header_tau = sprintf('TAU FIT (%s)', tau_unit);
    
    reportStr = reportStr + sprintf('SWEEP\t%s\t%s\t%s\t%s\t%s\t%s\n', ...
        header_amp, header_time, header_rise, header_hw, header_decay, header_tau);
    
    for swIdx = sweeps_to_process
        if st.is_previewing_average
            full_y_active = st.avgData(:, st.activeChan);
            row_label = "AVERAGE";
        else
            col_idx = getTargetColumnIndex(swIdx, st.activeChan, st.nChans);
            full_y_active = st.data_signal(:, col_idx);
            row_label = num2str(swIdx);
        end
        
        window_y_active = full_y_active(search_indices);
        
        local_baseline = window_y_active(1); 
        local_dev = window_y_active - local_baseline;
        
        [max_pos, pos_idx] = max(local_dev);
        [min_neg, neg_idx] = min(local_dev);
        
        if abs(max_pos) >= abs(min_neg)
            max_local_idx = pos_idx; is_positive_peak = true;
        else
            max_local_idx = neg_idx; is_positive_peak = false;
        end
        
        peak_global_idx = search_indices(max_local_idx);
        peak_time = st.data_time(peak_global_idx);
        
        win_start = max(1, peak_global_idx - points_half_window);
        win_end = min(length(full_y_active), peak_global_idx + points_half_window);
        peak_amplitude_avg = mean(full_y_active(win_start:win_end));
        
        rise_indices = search_indices(1):peak_global_idx;
        decay_indices = peak_global_idx:search_indices(end);
        
        rise_y = full_y_active(rise_indices); rise_t = st.data_time(rise_indices);
        decay_y = full_y_active(decay_indices); decay_t = st.data_time(decay_indices);
        
        [rise_duration, half_width, decay_time] = executeInterpolation(rise_y, rise_t, decay_y, decay_t, full_y_active(peak_global_idx), peak_time, is_positive_peak);
        
        if isnan(rise_duration) || isnan(half_width) || isnan(decay_time)
            if length(rise_y) >= 5,  rise_y_mod = movmean(rise_y, 5);   else, rise_y_mod = rise_y; end
            if length(decay_y) >= 5, decay_y_mod = movmean(decay_y, 5); else, decay_y_mod = decay_y; end
            
            if is_positive_peak
                rise_y_mod = cummax(rise_y_mod); decay_y_mod = cummin(decay_y_mod); 
            else
                rise_y_mod = cummin(rise_y_mod); decay_y_mod = cummax(decay_y_mod); 
            end
            
            [rise_duration_f, half_width_f, decay_time_f] = executeInterpolation(rise_y_mod, rise_t, decay_y_mod, decay_t, full_y_active(peak_global_idx), peak_time, is_positive_peak);
            if isnan(rise_duration), rise_duration = rise_duration_f; end
            if isnan(half_width),    half_width = half_width_f;       end
            if isnan(decay_time),    decay_time = decay_time_f;       end
        end
        
        tau_val = NaN;
        if length(decay_indices) > 3
            fit_t = st.data_time(decay_indices) - peak_time;
            fit_y = full_y_active(decay_indices);
            fit_y_zeroed = fit_y - fit_y(end); 
            if ~is_positive_peak, fit_y_zeroed = -fit_y_zeroed; end
            
            valid_fit_mask = fit_y_zeroed > (0.05 * max(fit_y_zeroed)); 
            if sum(valid_fit_mask) > 3
                fit_t_subset = fit_t(valid_fit_mask);
                fit_y_log = log(fit_y_zeroed(valid_fit_mask));
                p_fit = polyfit(fit_t_subset, fit_y_log, 1);
                if p_fit(1) < 0, tau_val = -1 / p_fit(1); end
            end
        end
        
        reportStr = reportStr + sprintf('%s\t%.6f\t%.4f\t%.4f\t%.4f\t%.4f\t%.4f\n', ...
            row_label, peak_amplitude_avg, peak_time, rise_duration, half_width, decay_time, tau_val);
    end
    
    delete(findall(mainFigHandle, 'Tag', 'calc_shade'));
    drawnow;
    
    mainPos = get(mainFigHandle, 'Position'); 
    textLeft = mainPos(1) + mainPos(3) + 10; 
    textBottom = mainPos(2) + (mainPos(4) - textH)/2; 
    
    metricsFig = uifigure('Name', windowTitle, 'Position', [textLeft, textBottom, textW, textH]);
    uitextarea(metricsFig, 'Value', reportStr, 'Position', [10, 10, textW-20, textH-20], ...
               'FontName', 'Courier', 'FontSize', 11, 'Editable', 'off');
end

%% --- NEW FUNCTION: MEASURE SIGNAL STANDARD DEVIATION & AREA UNDER THE CURVE ---
function measureSDAndAUC(mainFigHandle)
    st = get(mainFigHandle, 'UserData');
    current_chan_name = st.chan_names{st.activeChan};
    target_ax = st.ax(st.activeChan);
    
    % 1. Determine Output Metrics Structural Label Units
    if contains(lower(current_chan_name), 'current') || contains(lower(current_chan_name), 'in')
        sd_unit = "pA";
        auc_unit = "pA*s";
    else
        sd_unit = "Units";
        auc_unit = "Units*s";
    end

    % 2. Sequential Acquisition Prompt A: Standard Deviation (Noise Tracking) Window
    prompt_sd = sprintf('Enter time range to calculate Noise Standard Deviation for %s:', current_chan_name);
    [range_sd, success_sd] = selectTimeRangeWithShading(mainFigHandle, target_ax, prompt_sd, 'Select Standard Deviation Window', '0.12 - 0.40');
    if ~success_sd, return; end
    
    % 3. Sequential Acquisition Prompt B: Area Under the Curve (Charge Tracking) Window
    prompt_auc = sprintf('Enter time range to calculate Area Under the Curve (AUC) for %s:', current_chan_name);
    [range_auc, success_auc] = selectTimeRangeWithShading(mainFigHandle, target_ax, prompt_auc, 'Select Area Under Curve (AUC) Window', '0.60 - 1.00');
    if ~success_auc, return; end
    
    % Map targeted logic indices profiles across array structures
    sd_indices = find(st.data_time >= range_sd(1) & st.data_time <= range_sd(2));
    auc_indices = find(st.data_time >= range_auc(1) & st.data_time <= range_auc(2));
    
    % 4. Establish Application Mode View Iterations Matrix Processing 
    if st.is_previewing_average
        sweeps_to_process = 1; 
        windowTitle = sprintf('Statistical Metrics: Averaged Trace - Channel %s', current_chan_name);
        textW = 550; textH = 180;
    elseif st.is_overlay_mode
        sweeps_to_process = setdiff(1:st.nSweeps, st.exclude_sweeps);
        windowTitle = sprintf('Statistical Overlay Metrics: Channel %s', current_chan_name);
        textW = 550; textH = 340; 
    else
        sweeps_to_process = st.i;
        windowTitle = sprintf('Statistical Metrics: Sweep %d', st.i);
        textW = 550; textH = 180;
    end
    
    % Build output table buffer
    reportStr = string("");
    reportStr = reportStr + sprintf('TRACE\t\tSD (%s)\t\tAUC (%s)\n', sd_unit, auc_unit);
    reportStr = reportStr + sprintf('-------------------------------------------------------------\n');
    
    for swIdx = sweeps_to_process
        if st.is_previewing_average
            full_y_active = st.avgData(:, st.activeChan);
            row_label = "AVERAGE";
        else
            col_idx = getTargetColumnIndex(swIdx, st.activeChan, st.nChans);
            full_y_active = st.data_signal(:, col_idx);
            row_label = sprintf('Sweep %d', swIdx);
        end
        
        % Mathematical computation block
        val_sd = std(full_y_active(sd_indices));
        val_auc = trapz(st.data_time(auc_indices), full_y_active(auc_indices));
        
        reportStr = reportStr + sprintf('%s\t\t%.6f\t\t%.6f\n', row_label, val_sd, val_auc);
    end
    
    % Clear any dangling evaluation shadows and render data matrix
    delete(findall(mainFigHandle, 'Tag', 'calc_shade'));
    drawnow;
    
    % 5. Spawn Formatted Presentation View Terminal Windows Window
    mainPos = get(mainFigHandle, 'Position'); 
    textLeft = mainPos(1) + mainPos(3) + 10; 
    textBottom = mainPos(2) + (mainPos(4) - textH)/2; 
    
    metricsFig = uifigure('Name', windowTitle, 'Position', [textLeft, textBottom, textW, textH]);
    uitextarea(metricsFig, 'Value', reportStr, 'Position', [10, 10, textW-20, textH-20], ...
               'FontName', 'Courier', 'FontSize', 11, 'Editable', 'off');
end

%% --- Core Interpolation Sub-Routine Function ---
function [rise_duration, half_width, decay_time] = executeInterpolation(rise_y, rise_t, decay_y, decay_t, peak_amplitude, peak_time, is_positive_peak)
    rise_duration = NaN; half_width = NaN; decay_time = NaN;
    try
        if length(rise_y) > 1
            [u_rise_y, u_rise_idx] = unique(rise_y, 'stable');
            u_rise_t = rise_t(u_rise_idx);
            
            t_10 = interp1(u_rise_y, u_rise_t, 0.10 * peak_amplitude, 'linear', 'extrap');
            t_50_rise = interp1(u_rise_y, u_rise_t, 0.50 * peak_amplitude, 'linear', 'extrap');
            t_90 = interp1(u_rise_y, u_rise_t, 0.90 * peak_amplitude, 'linear', 'extrap');
            rise_duration = abs(t_90 - t_10);
        else
            t_50_rise = peak_time; rise_duration = 0;
        end
        
        if length(decay_y) > 1
            [u_decay_y, u_decay_idx] = unique(decay_y, 'stable');
            u_decay_t = decay_t(u_decay_idx);
            
            t_50_decay = interp1(u_decay_y, u_decay_t, 0.50 * peak_amplitude, 'linear', 'extrap');
            half_width = abs(t_50_decay - t_50_rise);
            decay_time = abs(t_50_decay - peak_time);
        else
            half_width = 0; decay_time = 0;
        end
    catch
    end
end

%% --- Utility Exporters & Average Computations ---
function exportCurrentSweepToCSV(data_time, data_signal, i, nChans, chan_names)
    [filename, pathname] = uiputfile('*.csv', 'Export Data to CSV', sprintf('AxoGraph_Sweep_%d.csv', i));
    if ~isequal(filename, 0)
        csvMatrix = data_time; headers = {'Time'};
        for chan = 1:nChans
            csvMatrix = [csvMatrix, data_signal(:, (i - 1) * nChans + chan)];
            headers{end+1} = chan_names{chan};
        end
        writecell(headers, fullfile(pathname, filename));
        writematrix(csvMatrix, fullfile(pathname, filename), 'WriteMode', 'append');
    end
end

function exportCurrentLayoutAsSVG(layoutHandle, sweepNumber)
    [filename, pathname] = uiputfile('*.svg', 'Export to SVG', sprintf('AxoGraph_Sweep_%d.svg', sweepNumber));
    if ~isequal(filename, 0)
        exportgraphics(layoutHandle, fullfile(pathname, filename), 'ContentType', 'vector', 'BackgroundColor', 'none');
    end
end

function [success, avgData] = computeSweepAverage(data_signal, exclude_sweeps, nSweeps, nChans)
    success = false; avgData = [];
    default_str = num2str(setdiff(1:nSweeps, exclude_sweeps)); 
    answer = inputdlg({'Enter ranges to average:'}, 'Average Sweeps', [1 50], {default_str});
    if isempty(answer), return; end
    try
        parsed_str = regexprep(answer{1}, '(\d+)-(\d+)', '$1:$2');
        requested_sweeps = setdiff(eval(['[' parsed_str ']']), exclude_sweeps);
        requested_sweeps(requested_sweeps < 1 | requested_sweeps > nSweeps) = [];
    catch
        return;
    end
    if isempty(requested_sweeps), return; end
    avgData = zeros(size(data_signal, 1), nChans);
    for chan = 1:nChans
        avgData(:, chan) = mean(data_signal(:, (requested_sweeps - 1) * nChans + chan), 2);
    end
    success = true;
end