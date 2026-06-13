LR FFmpeg Sequence Export v2.3

This Lightroom Classic export plugin renders selected photos as TIFF frames, renames them to a numbered sequence, runs FFmpeg once to create a DNxHR HQX MOV, and optionally deletes the temporary TIFFs after a successful encode.

Important v1.6 change:
The plugin no longer trusts Lightroom's LR_export_destinationPathPrefix value because Lightroom can return a stale folder for export-service plugins. Instead, the plugin uses the parent folder of the actual rendered TIFF path returned by Lightroom. That is the folder where the numbered TIFFs, MOV, logs, and diagnostics are written.

Files written in the selected/exported folder:
- 10000.tif, 10001.tif, ... temporary numbered frames
- resolve_DNxHR_HQX_4K_24fps.mov or your chosen output filename
- ffmpeg_encode.log
- ffmpeg_progress.txt
- ffmpeg_exit_code.txt
- run_ffmpeg_encode.bat
- lightroom_export_destination.txt

Recommended Lightroom export setup:
- Crop images to 16:9 before export
- Export destination: choose the folder where you want the MOV
- File settings can be left to plugin defaults; the plugin forces TIFF, 16-bit, no compression
- Size defaults to 3840 x 2160

If something goes wrong, open ffmpeg_encode.log and lightroom_export_destination.txt in the export folder and copy their contents when asking for debugging help.


1.8 fix: if Lightroom already renders a frame directly as 10000.tif/10001.tif, the plugin no longer deletes that valid file before verification.

1.9 change: FFmpeg is launched in the background and writes ffmpeg_exit_code.txt when it finishes, allowing Lightroom Classic to keep updating the export progress dialog from ffmpeg_progress.txt during encoding.

2.0 change: the FFmpeg phase now opens its own Lightroom Classic progress task titled "FFmpeg is converting the MOV" so the background encode is visible even when Lightroom's export progress display does not show caption updates after rendering.

2.1 change: TIFF cleanup now records lightroom_tiff_delete_failures.txt instead of aborting the export after a successful FFmpeg encode.

2.2 change: TIFF cleanup uses only Lightroom's file delete API. No shell delete command is used.

2.3 change: after a fully successful export, generated plugin diagnostics are removed so only the MOV remains. Logs and diagnostics are kept when cleanup is incomplete or an error occurs.
