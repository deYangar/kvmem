@echo off
rem Start-24G.cmd - one-click launch of the KVMem server, 24 GB configuration.
rem
rem All-VRAM long context (plan docs/long-context-vram-16g-24g-plan-20261130.md, section 4.1):
rem the full 256K window sits in VRAM (about 19.3 GiB for the process), draft length 5.
rem Requires a 24 GB card with 2-3 GB left for the desktop.
rem
rem Model lookup: the KVMEM_MODEL and KVMEM_MMPROJ environment variables win; otherwise a
rem start-local.cmd next to this script may set them; otherwise models\ next to this script.
rem start-local.cmd may also set KVMEM_PORT and KVMEM_EXTRA (extra server arguments).
setlocal EnableExtensions
title KVMem server - 24G (all VRAM, draft 5)

set "HERE=%~dp0"
if exist "%HERE%start-local.cmd" call "%HERE%start-local.cmd"

set "EXE=%HERE%bin\llama-kvmem-server.exe"
if not exist "%EXE%" (
  echo [Start-24G] missing %EXE%
  echo Keep this script in the package root, next to bin\.
  goto :fail
)

if "%KVMEM_MODEL%"=="" set "KVMEM_MODEL=%HERE%models\Qwen3.8-27B-GSQ-RCO-IQ3_S-mtp.gguf"
if "%KVMEM_MMPROJ%"=="" set "KVMEM_MMPROJ=%HERE%models\mmproj-Qwen3.8-27B-Q5_K-MIX.gguf"
if not exist "%KVMEM_MODEL%" (
  echo [Start-24G] model not found: %KVMEM_MODEL%
  echo Put the model gguf into models\ next to this script, or set KVMEM_MODEL.
  goto :fail
)
if not exist "%KVMEM_MMPROJ%" set "KVMEM_MMPROJ="
if "%KVMEM_PORT%"=="" set "KVMEM_PORT=18200"

tasklist /fi "imagename eq llama-kvmem-server.exe" | find /i "llama-kvmem-server.exe" >nul && (
  echo [Start-24G] a llama-kvmem-server.exe is already running - stop it first.
  goto :fail
)

rem 24 GB keeps the whole KV cache in VRAM: no LLAMA_KV_HYBRID_* variables here.
rem GGML_CUDA_FA_VEC_MAX_Q=6 sends the 6-token MTP verification batch to the vector
rem kernel, which reads quantized K/V directly instead of dequantizing the history.
set "CUDA_VISIBLE_DEVICES=0"
set "CUDA_DEVICE_ORDER=PCI_BUS_ID"
set "GGML_CUDA_FA_VEC_MAX_Q=6"
set "LLAMA_KV_HYBRID_KEEP="
set "LLAMA_KV_HYBRID_DRAFT_KEEP="

set "MM="
if not "%KVMEM_MMPROJ%"=="" set "MM=--mmproj %KVMEM_MMPROJ% "

echo [Start-24G] starting server on port %KVMEM_PORT% ...
"%EXE%" -m "%KVMEM_MODEL%" %MM%--no-mmproj-offload --host 127.0.0.1 --port %KVMEM_PORT% ^
 -c 262144 -n 16384 -b 512 -ub 512 --kvmem-budget 245760 --kvmem-gen-reserve 16384 ^
 --kvmem-block-tokens 128 --kvmem-query-policy user -ctk q4_0 -ctv q4_0 ^
 --spec-type draft-mtp --spec-draft-n-max 5 --spec-draft-p-min 0.3 ^
 --enable-thinking --reasoning-budget 4096 --kvmem-method recency --kvmem-sink-tokens 28672 ^
 %KVMEM_EXTRA%
goto :eof

:fail
pause
exit /b 1
