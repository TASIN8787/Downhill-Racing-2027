@echo off
title Downhill Racing 2027 - Ultra RTX (Forward+)
echo Launching Downhill Racing 2027 with Forward+ renderer for dedicated RTX/RX GPUs...
echo Note: Do NOT use on Intel Iris Xe integrated GPUs (use default GL Compatibility launch instead).
cd /d "%~dp0"
godot-console --path "." --rendering-method forward_plus
pause
