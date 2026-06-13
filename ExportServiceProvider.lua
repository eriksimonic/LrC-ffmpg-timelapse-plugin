local LrView = import 'LrView'
local LrBinding = import 'LrBinding'
local LrDialogs = import 'LrDialogs'
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'
local LrTasks = import 'LrTasks'
local LrProgressScope = import 'LrProgressScope'

local bind = LrView.bind

local exportServiceProvider = {}

exportServiceProvider.exportPresetFields = {
    { key = 'ffmpegPath', default = 'ffmpeg' },
    { key = 'outputFilename', default = 'resolve_DNxHR_HQX_4K_24fps.mov' },
    { key = 'inputFps', default = '12' },
    { key = 'outputFps', default = '24' },
    { key = 'startNumber', default = '10000' },
    { key = 'width', default = '3840' },
    { key = 'height', default = '2160' },
    { key = 'deleteTiffs', default = true },
    { key = 'overwriteOutput', default = true },
}

local PLUGIN_VERSION = '2.3'


exportServiceProvider.allowFileFormats = { 'TIFF' }
exportServiceProvider.hidePrintResolution = true
exportServiceProvider.canExportVideo = false

local function isBlank(value)
    return value == nil or tostring(value):match('^%s*$') ~= nil
end

local function sanitizeFilename(name)
    if isBlank(name) then
        return 'resolve_DNxHR_HQX_4K_24fps.mov'
    end
    name = tostring(name)
    name = name:gsub('[\\/:*?"<>|]', '_')
    if not name:lower():match('%.mov$') then
        name = name .. '.mov'
    end
    return name
end

local function normalizeFolder(path)
    if isBlank(path) then return nil end
    return LrPathUtils.standardizePath(tostring(path))
end

local function quote(path)
    path = tostring(path)
    path = path:gsub('"', '\\"')
    return '"' .. path .. '"'
end

local function chooseFile(title, propertyTable, key)
    local result = LrDialogs.runOpenPanel {
        title = title,
        canChooseFiles = true,
        canChooseDirectories = false,
        allowsMultipleSelection = false,
    }
    if result and result[1] then
        propertyTable[key] = result[1]
    end
end

function exportServiceProvider.startDialog(propertyTable)
    if isBlank(propertyTable.ffmpegPath) then propertyTable.ffmpegPath = 'ffmpeg' end
    if isBlank(propertyTable.outputFilename) then propertyTable.outputFilename = 'resolve_DNxHR_HQX_4K_24fps.mov' end
    if isBlank(propertyTable.inputFps) then propertyTable.inputFps = '12' end
    if isBlank(propertyTable.outputFps) then propertyTable.outputFps = '24' end
    if isBlank(propertyTable.startNumber) then propertyTable.startNumber = '10000' end
    if isBlank(propertyTable.width) then propertyTable.width = '3840' end
    if isBlank(propertyTable.height) then propertyTable.height = '2160' end
    if propertyTable.deleteTiffs == nil then propertyTable.deleteTiffs = true end
    if propertyTable.overwriteOutput == nil then propertyTable.overwriteOutput = true end
end

function exportServiceProvider.sectionsForBottomOfDialog(f, propertyTable)
    return {
        {
            title = 'FFmpeg DNxHR Sequence',
            synopsis = bind 'outputFilename',
            f:row {
                f:static_text { title = 'FFmpeg executable', width = 140 },
                f:edit_field { value = bind 'ffmpegPath', width_in_chars = 55 },
                f:push_button {
                    title = 'Browse...',
                    action = function() chooseFile('Choose ffmpeg.exe', propertyTable, 'ffmpegPath') end,
                },
            },
            f:row {
                f:static_text { title = 'Output filename', width = 140 },
                f:edit_field { value = bind 'outputFilename', width_in_chars = 55 },
            },
            f:row {
                f:static_text { title = 'Input FPS', width = 140 },
                f:edit_field { value = bind 'inputFps', width_in_chars = 12 },
                f:static_text { title = 'Output FPS' },
                f:popup_menu {
                    value = bind 'outputFps',
                    items = {
                        { title = '24', value = '24' },
                        { title = '23.976 / 24000/1001', value = '24000/1001' },
                        { title = '25', value = '25' },
                        { title = '30', value = '30' },
                        { title = '29.97 / 30000/1001', value = '30000/1001' },
                    },
                },
            },
            f:row {
                f:static_text { title = 'Start number', width = 140 },
                f:edit_field { value = bind 'startNumber', width_in_chars = 12 },
                f:static_text { title = 'Width' },
                f:edit_field { value = bind 'width', width_in_chars = 8 },
                f:static_text { title = 'Height' },
                f:edit_field { value = bind 'height', width_in_chars = 8 },
            },
            f:row {
                f:checkbox { title = 'Overwrite existing MOV', value = bind 'overwriteOutput' },
                f:checkbox { title = 'Delete temporary TIFFs after successful encode', value = bind 'deleteTiffs' },
            },
            f:row {
                f:static_text {
                    title = "Use Lightroom's normal Export Location above. The plugin writes numbered TIFFs there, creates the MOV there, then deletes only its own TIFFs after successful encode.",
                    width_in_chars = 90,
                    height_in_lines = 2,
                },
            },
        },
    }
end

function exportServiceProvider.updateExportSettings(exportSettings)
    exportSettings.LR_format = 'TIFF'
    exportSettings.LR_tiff_bitDepth = 16
    exportSettings.LR_tiff_compressionMethod = 'compressionMethod_None'
    exportSettings.LR_size_doConstrain = true
    exportSettings.LR_size_resizeType = 'wh'
    exportSettings.LR_size_maxWidth = tonumber(exportSettings.width) or 3840
    exportSettings.LR_size_maxHeight = tonumber(exportSettings.height) or 2160
end

local function validateNumber(value, label)
    if isBlank(value) then error(label .. ' is required.') end
    local s = tostring(value)
    if not s:match('^%d+/?%d*$') then
        error(label .. ' must be a number or rational value, for example 24 or 24000/1001.')
    end
    return s
end

local function validateInteger(value, label)
    local n = tonumber(value)
    if not n or n < 0 or math.floor(n) ~= n then
        error(label .. ' must be a non-negative integer.')
    end
    return n
end

local function writeTextFile(path, text)
    local file, message = io.open(path, 'w')
    if not file then
        error('Could not write file: ' .. tostring(path) .. '\n' .. tostring(message))
    end
    file:write(text)
    file:close()
end


local function readTextFile(path)
    local file = io.open(path, 'r')
    if not file then return nil end
    local text = file:read('*a')
    file:close()
    return text
end

local function parseRationalNumber(value)
    local s = tostring(value or '')
    local a, b = s:match('^(%d+)/(%d+)$')
    if a and b then
        b = tonumber(b)
        if b and b ~= 0 then return tonumber(a) / b end
    end
    return tonumber(s)
end

local function latestProgressValue(text, key)
    local value = nil
    if not text then return nil end
    for v in text:gmatch(key .. '=([^\r\n]+)') do
        value = v
    end
    return value
end

local function readFfmpegProgress(progressPath, durationUs)
    local text = readTextFile(progressPath)
    if not text then return nil, nil end

    local progressState = latestProgressValue(text, 'progress')
    local outUs = latestProgressValue(text, 'out_time_us')
    if not outUs then outUs = latestProgressValue(text, 'out_time_ms') end

    local fraction = nil
    local outUsNumber = tonumber(outUs)
    if outUsNumber and durationUs and durationUs > 0 then
        fraction = outUsNumber / durationUs
        if fraction < 0 then fraction = 0 end
        if fraction > 1 then fraction = 1 end
    end

    return fraction, progressState
end

local function readExitCode(exitPath)
    local text = readTextFile(exitPath)
    if not text then return nil end
    return tonumber(text:match('(-?%d+)'))
end

local function finishProgressScope(scope)
    if scope then
        pcall(function() scope:done() end)
    end
end

local function deleteFileSafely(path)
    local ok = pcall(function()
        if LrFileUtils.exists(path) then
            LrFileUtils.delete(path)
        end
    end)
    return ok and not LrFileUtils.exists(path)
end

local function cleanupGeneratedFiles(paths)
    local failures = {}
    for _, path in ipairs(paths) do
        if LrFileUtils.exists(path) and not deleteFileSafely(path) then
            failures[#failures + 1] = path
        end
    end
    return failures
end

local function writeFfmpegBatch(p)
    local overwrite = p.overwriteOutput and '-y' or '-n'
    local logPath = LrPathUtils.child(p.tempDir, 'ffmpeg_encode.log')
    local progressPath = LrPathUtils.child(p.tempDir, 'ffmpeg_progress.txt')
    local exitPath = LrPathUtils.child(p.tempDir, 'ffmpeg_exit_code.txt')
    local batPath = LrPathUtils.child(p.tempDir, 'run_ffmpeg_encode.bat')

    local ffmpegExe = p.ffmpegPath
    if isBlank(ffmpegExe) then ffmpegExe = 'ffmpeg' end

    local ffmpegCommand = quote(ffmpegExe) .. ' ' .. overwrite ..
        ' -progress ' .. quote(progressPath) ..
        ' -stats_period 0.5' ..
        ' -nostats' ..
        ' -framerate ' .. p.inputFps ..
        ' -start_number ' .. tostring(p.startNumber) ..
        ' -i "%%05d.tif"' ..
        ' -vf "fps=' .. p.outputFps .. ',format=yuv422p10le"' ..
        ' -c:v dnxhd -profile:v dnxhr_hqx -threads 32 ' .. quote(p.outputPath)

    local bat = table.concat({
        '@echo off',
        'setlocal',
        'set "LOG=' .. logPath .. '"',
        'set "PROGRESS=' .. progressPath .. '"',
        'set "EXITFILE=' .. exitPath .. '"',
        'set "OUTPUT=' .. p.outputPath .. '"',
        'if exist "%PROGRESS%" del /q "%PROGRESS%" >nul 2>&1',
        'if exist "%EXITFILE%" del /q "%EXITFILE%" >nul 2>&1',
        'echo ===== Lightroom FFmpeg Sequence Export ===== > "%LOG%"',
        'echo Date: %DATE% %TIME% >> "%LOG%"',
        'echo Working directory: ' .. p.tempDir .. ' >> "%LOG%"',
        'echo Output: %OUTPUT% >> "%LOG%"',
        'echo Progress file: %PROGRESS% >> "%LOG%"',
        'echo Exit file: %EXITFILE% >> "%LOG%"',
        'echo FFmpeg command: >> "%LOG%"',
        'echo ' .. ffmpegCommand:gsub('%%', '%%%%') .. ' >> "%LOG%"',
        'echo. >> "%LOG%"',
        'echo Existing sequence files: >> "%LOG%"',
        'dir /b "*.tif" >> "%LOG%" 2>&1',
        'echo. >> "%LOG%"',
        'cd /d ' .. quote(p.tempDir),
        ffmpegCommand .. ' >> "%LOG%" 2>&1',
        'set "FFMPEG_EXIT=%ERRORLEVEL%"',
        'echo. >> "%LOG%"',
        'echo FFmpeg exit code: %FFMPEG_EXIT% >> "%LOG%"',
        'if not "%FFMPEG_EXIT%"=="0" (',
        '  > "%EXITFILE%" echo %FFMPEG_EXIT%',
        '  exit /b %FFMPEG_EXIT%',
        ')',
        'if not exist "%OUTPUT%" (',
        '  echo ERROR: FFmpeg returned success but output file was not found. >> "%LOG%"',
        '  > "%EXITFILE%" echo 2',
        '  exit /b 2',
        ')',
        'for %%A in ("%OUTPUT%") do if %%~zA LSS 1 (',
        '  echo ERROR: Output file exists but is empty. >> "%LOG%"',
        '  > "%EXITFILE%" echo 3',
        '  exit /b 3',
        ')',
        'for %%A in ("%OUTPUT%") do echo Output size: %%~zA bytes >> "%LOG%"',
        '> "%EXITFILE%" echo 0',
        'exit /b 0',
    }, '\r\n')

    writeTextFile(batPath, bat)
    local launchCommand = 'cmd.exe /C start "" /B ' .. quote(batPath)
    return launchCommand, logPath, batPath, progressPath, exitPath
end

function exportServiceProvider.processRenderedPhotos(functionContext, exportContext)
    local propertyTable = exportContext.propertyTable

    local inputFps = validateNumber(propertyTable.inputFps, 'Input FPS')
    local outputFps = validateNumber(propertyTable.outputFps, 'Output FPS')
    local startNumber = validateInteger(propertyTable.startNumber, 'Start number')
    local width = validateInteger(propertyTable.width, 'Width')
    local height = validateInteger(propertyTable.height, 'Height')

    -- Do NOT trust LR_export_destinationPathPrefix here. Lightroom can keep stale
    -- destination values for export plug-ins. The only reliable folder is the
    -- parent folder of the actual rendered TIFF path returned by waitForRender().
    local outputFilename = sanitizeFilename(propertyTable.outputFilename)

    local framePaths = {}
    local completed = 0
    local total = exportContext.exportSession:countRenditions()
    local actualExportFolder = nil
    local outputPath = nil

    local progressScope = exportContext:configureProgress {
        title = 'FFmpeg DNxHR Sequence Export',
        renderPortion = 0.80,
    }

    progressScope:setCaption('Rendering TIFF files from Lightroom...')

    local renditionOptions = {
        stopIfCanceled = true,
    }

    for _, rendition in exportContext:renditions(renditionOptions) do
        if progressScope:isCanceled() then
            error('Export canceled.')
        end

        local success, renderedPathOrMessage = rendition:waitForRender()

        if not success then
            error('Lightroom render failed: ' .. tostring(renderedPathOrMessage))
        end

        local renderedPath = normalizeFolder(renderedPathOrMessage)
        local renderedFolder = normalizeFolder(LrPathUtils.parent(renderedPath))

        if not actualExportFolder then
            actualExportFolder = renderedFolder
            outputPath = LrPathUtils.child(actualExportFolder, outputFilename)
        elseif renderedFolder ~= actualExportFolder then
            error('Lightroom rendered files into more than one folder. This plugin requires one export folder only.\nFirst folder:\n' .. tostring(actualExportFolder) .. '\nOther folder:\n' .. tostring(renderedFolder))
        end

        local frameNumber = startNumber + completed
        local framePath = LrPathUtils.child(actualExportFolder, string.format('%05d.tif', frameNumber))

        if renderedPath ~= framePath then
            -- Only delete an existing target when it is NOT the freshly rendered file.
            -- In some Lightroom configurations the rendition already arrives as 10000.tif,
            -- 10001.tif, etc. v1.6 deleted that valid source file before verification.
            -- Copy, verify, then delete the original rendered file instead.
            if LrFileUtils.exists(framePath) then
                LrFileUtils.delete(framePath)
            end

            local copyResult = LrFileUtils.copy(renderedPath, framePath)
            if copyResult == false or not LrFileUtils.exists(framePath) then
                local fallbackCommand = 'cmd.exe /C copy /Y ' .. quote(renderedPath) .. ' ' .. quote(framePath)
                local fallbackResult = LrTasks.execute(fallbackCommand)
                if fallbackResult ~= 0 or not LrFileUtils.exists(framePath) then
                    error('Could not copy rendered TIFF to sequence frame:\n' .. tostring(renderedPath) .. '\n->\n' .. tostring(framePath) .. '\nFallback copy exit code: ' .. tostring(fallbackResult))
                end
            end

            if LrFileUtils.exists(renderedPath) then
                LrFileUtils.delete(renderedPath)
            end
        end

        if not LrFileUtils.exists(framePath) then
            error('Sequence frame was not created on disk:\n' .. tostring(framePath) .. '\nSource rendered path was:\n' .. tostring(renderedPath))
        end

        framePaths[#framePaths + 1] = framePath
        completed = completed + 1
        progressScope:setPortionComplete(completed, total)
    end

    if #framePaths == 0 then
        error('No frames were rendered. Make sure still photos are selected and export is started from this export service, not from a post-processing action.')
    end

    local missingFrames = {}
    for _, path in ipairs(framePaths) do
        if not LrFileUtils.exists(path) then
            missingFrames[#missingFrames + 1] = path
        end
    end
    if #missingFrames > 0 then
        local diagnosticPath = LrPathUtils.child(actualExportFolder or '', 'lightroom_sequence_missing_frames.txt')
        writeTextFile(diagnosticPath, 'Plugin version: ' .. PLUGIN_VERSION .. '\nMissing sequence frames before FFmpeg:\n' .. table.concat(missingFrames, '\n') .. '\n')
        error('The plugin rendered photos, but sequence TIFFs are missing before FFmpeg starts. Diagnostic file:\n' .. diagnosticPath)
    end

    progressScope:setCaption('Starting FFmpeg encode...')
    progressScope:setPortionComplete(80, 100)

    local command, logPath, batPath, progressPath, exitPath = writeFfmpegBatch {
        ffmpegPath = tostring(propertyTable.ffmpegPath or 'ffmpeg'),
        inputFps = inputFps,
        outputFps = outputFps,
        startNumber = startNumber,
        tempDir = actualExportFolder,
        outputPath = outputPath,
        overwriteOutput = propertyTable.overwriteOutput,
    }

    -- Add a Lightroom destination diagnostic beside the FFmpeg log. This helps
    -- prove which folder Lightroom really rendered to.
    local diagnosticPath = LrPathUtils.child(actualExportFolder, 'lightroom_export_destination.txt')
    writeTextFile(diagnosticPath,
        'Plugin version:\n' .. PLUGIN_VERSION .. '\n\n' ..
        'Actual rendered folder used by plugin:\n' .. tostring(actualExportFolder) .. '\n\n' ..
        'Stale/nominal Lightroom property LR_export_destinationPathPrefix:\n' .. tostring(propertyTable.LR_export_destinationPathPrefix or '') .. '\n\n' ..
        'Output MOV path:\n' .. tostring(outputPath) .. '\n\n' ..
        'Sequence frames created by plugin:\n' .. table.concat(framePaths, '\n') .. '\n'
    )

    local inputFpsNumber = parseRationalNumber(inputFps) or 12
    local durationUs = (#framePaths / inputFpsNumber) * 1000000
    local ffmpegProgressScope = LrProgressScope {
        title = 'FFmpeg is converting the MOV',
        functionContext = functionContext,
    }
    ffmpegProgressScope:setCaption('Starting FFmpeg in the background...')
    ffmpegProgressScope:setPortionComplete(0, 100)

    local launchExitCode = LrTasks.execute(command)
    if launchExitCode ~= 0 then
        finishProgressScope(ffmpegProgressScope)
        LrDialogs.message('FFmpeg launch failed', 'Could not start FFmpeg batch file.\n\nLaunch exit code: ' .. tostring(launchExitCode) .. '\n\nLog file:\n' .. logPath .. '\n\nBatch file:\n' .. tostring(batPath), 'critical')
        error('FFmpeg launch failed. See batch file: ' .. batPath)
    end

    ffmpegProgressScope:setCaption('FFmpeg is running in the background...')
    local exitCode = readExitCode(exitPath)

    while exitCode == nil do
        if progressScope:isCanceled() or ffmpegProgressScope:isCanceled() then
            finishProgressScope(ffmpegProgressScope)
            LrDialogs.message('Cancel requested', 'Lightroom cannot reliably stop an already-running FFmpeg process from here. If FFmpeg continues, close it from Task Manager.\n\nLog file:\n' .. logPath, 'warning')
            error('Export canceled while FFmpeg was running. See log: ' .. logPath)
        end

        local fraction, progressState = readFfmpegProgress(progressPath, durationUs)
        if fraction then
            local percent = math.floor(fraction * 100 + 0.5)
            progressScope:setCaption('Encoding DNxHR HQX MOV with FFmpeg... ' .. tostring(percent) .. '%')
            progressScope:setPortionComplete(80 + (fraction * 20), 100)
            ffmpegProgressScope:setCaption('FFmpeg is converting... ' .. tostring(percent) .. '%')
            ffmpegProgressScope:setPortionComplete(percent, 100)
        else
            if progressState == 'end' then
                progressScope:setCaption('Encoding DNxHR HQX MOV with FFmpeg... finalizing')
                ffmpegProgressScope:setCaption('FFmpeg is finalizing the MOV...')
            else
                progressScope:setCaption('Encoding DNxHR HQX MOV with FFmpeg... waiting for progress data')
                ffmpegProgressScope:setCaption('FFmpeg is running in the background... waiting for progress data')
            end
        end

        if progressState == 'end' then
            progressScope:setPortionComplete(100, 100)
            ffmpegProgressScope:setPortionComplete(100, 100)
        end

        LrTasks.sleep(0.5)
        exitCode = readExitCode(exitPath)
    end

    ffmpegProgressScope:setCaption('FFmpeg finished.')
    ffmpegProgressScope:setPortionComplete(100, 100)

    if exitCode ~= 0 then
        finishProgressScope(ffmpegProgressScope)
        LrDialogs.message('FFmpeg failed', 'Exit code: ' .. tostring(exitCode) .. '\n\nThe TIFFs were not deleted.\n\nLog file:\n' .. logPath .. '\n\nProgress file:\n' .. tostring(progressPath) .. '\n\nExit file:\n' .. tostring(exitPath) .. '\n\nBatch file:\n' .. tostring(batPath), 'critical')
        error('FFmpeg failed. See log: ' .. logPath)
    end

    if not LrFileUtils.exists(outputPath) then
        finishProgressScope(ffmpegProgressScope)
        LrDialogs.message('FFmpeg output missing', 'FFmpeg returned success, but the MOV file was not found.\n\nExpected output:\n' .. outputPath .. '\n\nThe TIFFs were not deleted.\n\nLog file:\n' .. logPath, 'critical')
        error('FFmpeg output missing. See log: ' .. logPath)
    end

    local deleteFailures = {}
    if propertyTable.deleteTiffs then
        progressScope:setCaption('Deleting TIFF frames...')
        ffmpegProgressScope:setCaption('Deleting temporary TIFF frames...')
        for index, path in ipairs(framePaths) do
            if deleteFileSafely(path) then
                progressScope:setPortionComplete(80 + ((index / #framePaths) * 20), 100)
                ffmpegProgressScope:setPortionComplete(index, #framePaths)
            else
                deleteFailures[#deleteFailures + 1] = path
            end
        end
    end

    finishProgressScope(ffmpegProgressScope)
    finishProgressScope(progressScope)

    if #deleteFailures > 0 then
        local deleteFailurePath = LrPathUtils.child(actualExportFolder, 'lightroom_tiff_delete_failures.txt')
        writeTextFile(deleteFailurePath, table.concat(deleteFailures, '\n') .. '\n')
        LrDialogs.message('FFmpeg export complete, but TIFF cleanup was incomplete', 'Created:\n' .. outputPath .. '\n\nSome temporary TIFFs could not be deleted by Lightroom. Failure list:\n' .. deleteFailurePath .. '\n\nFFmpeg log:\n' .. logPath, 'warning')
    else
        local generatedCleanupFailures = cleanupGeneratedFiles {
            logPath,
            progressPath,
            exitPath,
            batPath,
            diagnosticPath,
            LrPathUtils.child(actualExportFolder, 'lightroom_tiff_delete_failures.txt'),
        }

        if #generatedCleanupFailures > 0 then
            local cleanupFailurePath = LrPathUtils.child(actualExportFolder, 'lightroom_generated_file_delete_failures.txt')
            writeTextFile(cleanupFailurePath, table.concat(generatedCleanupFailures, '\n') .. '\n')
            LrDialogs.message('FFmpeg export complete, but generated-file cleanup was incomplete', 'Created:\n' .. outputPath .. '\n\nSome generated diagnostic files could not be deleted. Failure list:\n' .. cleanupFailurePath, 'warning')
        else
            LrDialogs.message('FFmpeg export complete', 'Created:\n' .. outputPath, 'info')
        end
    end
end

return exportServiceProvider
