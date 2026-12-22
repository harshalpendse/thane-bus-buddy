@echo off
setlocal
cd /d "%~dp0"
where flutter >nul 2>nul && goto found
for %%D in ("%USERPROFILE%\flutter\bin" "%USERPROFILE%\develop\flutter\bin" "C:\flutter\bin" "C:\src\flutter\bin") do (
  if exist "%%~D\flutter.bat" set "PATH=%%~D;%PATH%" & goto found
)
echo Flutter was not found. Installing it to %USERPROFILE%\flutter ...
where git >nul 2>nul && goto clone
if exist "%ProgramFiles%\Git\cmd\git.exe" goto addgit
winget install --id Git.Git -e --source winget || goto failed
:addgit
set "PATH=%ProgramFiles%\Git\cmd;%PATH%"
:clone
git clone --depth 1 -b stable https://github.com/flutter/flutter.git "%USERPROFILE%\flutter" || goto failed
set "PATH=%USERPROFILE%\flutter\bin;%PATH%"

:found
echo If asked about Android licenses, read them and type y to accept.
call flutter doctor --android-licenses
if not exist android\app\src\main\AndroidManifest.xml call flutter create --platforms=android --org io.github.harshalpendse --project-name tmt_nearby . || goto failed
if exist test\widget_test.dart del test\widget_test.dart
powershell -NoProfile -Command "$m='android\app\src\main\AndroidManifest.xml'; $t=Get-Content -Raw $m; if($t -notmatch 'ACCESS_FINE_LOCATION'){ $p=''; foreach($n in 'INTERNET','ACCESS_FINE_LOCATION','ACCESS_COARSE_LOCATION'){ $p+=[char]10+'    <uses-permission android:name=\"android.permission.'+$n+'\"/>' }; $t=$t -replace '(<manifest[^>]*>)',('$1'+$p) }; $t=$t.Replace('android:label=\"tmt_nearby\"','android:label=\"Bus Buddy\"'); Set-Content -Path $m -Value $t -Encoding ASCII" || goto failed
call flutter pub get || goto failed
call flutter build apk --release || goto failed
copy /y build\app\outputs\flutter-apk\app-release.apk TmtNearby-flutter.apk >nul || goto failed
echo.
echo DONE: %~dp0TmtNearby-flutter.apk
goto end

:failed
echo.
echo BUILD FAILED. Copy the error above and send it to Claude.

:end
pause
