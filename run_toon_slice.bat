@echo off
cd /d "%~dp0"
echo Launching Wings of the Brotherhood - Stylized 3D Visual Slice (Godot 4.3 Vulkan Forward+)...
"tools\godot\Godot_v4.3-stable_win64.exe" --path "." --rendering-method forward_plus "res://scenes/ToonVisualSlice.tscn"
