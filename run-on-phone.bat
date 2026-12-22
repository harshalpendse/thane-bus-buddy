@echo off
cd /d "%~dp0"
set "ADB=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
set "PKG=io.github.harshalpendse.thanebusbuddy"
if not exist "%ADB%" (echo adb not found at %ADB% & pause & exit /b 1)
"%ADB%" install -r TmtNearby-flutter.apk
if errorlevel 1 (echo. & echo Install failed. Connect the phone, turn on USB debugging and tap Allow. & pause & exit /b 1)
"%ADB%" shell monkey -p %PKG% -c android.intent.category.LAUNCHER 1 >nul
echo Bus Buddy is open on your phone.
pause
