@echo off
rem protoc-gen-matlab  Plugin that lets protoc write MATLAB code (Windows).
rem
rem Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
rem
rem Experimental: this script has never been run, and the plugin is not part of
rem what a major version keeps stable. protogen.generate is the tested way to
rem generate code.
rem
rem Usage, with this folder on the PATH:
rem   protoc --matlab_out=generated person.proto
rem or without:
rem   protoc --plugin=protoc-gen-matlab=C:\path\to\toolbox\bin\protoc-gen-matlab.cmd ^
rem       --matlab_out=generated person.proto
rem
rem protoc writes a CodeGeneratorRequest to the standard input of this script
rem and reads a CodeGeneratorResponse from its standard output. MATLAB cannot
rem read binary data from standard input, so both travel through temporary
rem files, see protogen.plugin. PowerShell copies them, because cmd has no
rem command that passes binary data on unchanged.
rem
rem The script starts MATLAB with the command in the environment variable
rem PROTOGEN_MATLAB, else with matlab from the PATH. PROTOGEN_MATLAB may name
rem matlab-batch, the program that licenses MATLAB with a batch licensing token
rem in build pipelines.
setlocal

set "TOOLBOX=%~dp0.."
if not defined PROTOGEN_MATLAB set "PROTOGEN_MATLAB=matlab"

set "WORK_FOLDER=%TEMP%\protoc-gen-matlab-%RANDOM%%RANDOM%"
mkdir "%WORK_FOLDER%" || exit /b 1
set "PROTOGEN_REQUEST=%WORK_FOLDER%\request.binpb"
set "PROTOGEN_RESPONSE=%WORK_FOLDER%\response.binpb"

powershell -NoProfile -Command "$source = [Console]::OpenStandardInput(); $target = [IO.File]::Create($env:PROTOGEN_REQUEST); $source.CopyTo($target); $target.Close()"
if errorlevel 1 goto failed

rem The file names travel through the environment, so that they need no quoting.
set "STATEMENT=protogen.plugin(getenv('PROTOGEN_REQUEST'), getenv('PROTOGEN_RESPONSE'))"
rem matlab-batch takes the statement as last argument, without the option -batch.
set "BATCH_OPTION=-wait -batch"
for %%F in ("%PROTOGEN_MATLAB%") do if /i "%%~nF"=="matlab-batch" set "BATCH_OPTION="
rem Standard output is the response, so what MATLAB prints must not get there.
rem It is only shown if MATLAB fails; a startup.m may print a lot on every start.
call "%PROTOGEN_MATLAB%" -sd "%TOOLBOX%" %BATCH_OPTION% "%STATEMENT%" < nul > "%WORK_FOLDER%\matlab.log" 2>&1
if errorlevel 1 (
    type "%WORK_FOLDER%\matlab.log" 1>&2
    goto failed
)

powershell -NoProfile -Command "$source = [IO.File]::OpenRead($env:PROTOGEN_RESPONSE); $target = [Console]::OpenStandardOutput(); $source.CopyTo($target); $source.Close()"
if errorlevel 1 goto failed

rmdir /s /q "%WORK_FOLDER%"
exit /b 0

:failed
rmdir /s /q "%WORK_FOLDER%"
exit /b 1
