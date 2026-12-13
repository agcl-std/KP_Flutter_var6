@echo off
cd /d "%~dp0"
if not exist env.json goto noenv
flutter build windows --release --dart-define-from-file=env/prod.json --dart-define-from-file=env.json %*
if errorlevel 1 goto fail
echo Done: build\windows\x64\runner\Release\study_materials_catalog.exe
pause
exit /b 0
:noenv
echo env.json not found. Copy env.example.json to env.json and fill in the keys.
pause
exit /b 1
:fail
echo Build failed.
pause
exit /b 1
