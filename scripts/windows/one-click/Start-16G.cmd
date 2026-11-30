@echo off
rem Start-16G.cmd - one-click launch of the KVMem server, 16 GB configuration.
rem
rem Hybrid KV long context (plan docs/long-context-vram-16g-24g-plan-20261130.md, section 4.2):
rem the full 256K window stays visible; the newest 65536 positions plus the frontier unit
rem sit in VRAM (about 15.7 GiB for the process), the rest is read over PCIe from RAM.
rem Short conversations run at full speed; the process stays under the 15,900 MiB budget.
rem
rem Model lookup: the KVMEM_MODEL and KVMEM_MMPROJ environment variables win; otherwise a
rem start-local.cmd next to this script may set them; otherwise models\ next to this script.
rem start-local.cmd may also set KVMEM_PORT and KVMEM_EXTRA (extra server arguments).
setlocal EnableExtensions
title KVMem server - 16G (hybrid KV, draft 5)

set "HERE=%~dp0"
if exist "%HERE%start-local.cmd" call "%HERE%start-local.cmd"

set "EXE=%HERE%bin\llama-kvmem-server.exe"
if not exist "%EXE%" (
  echo [Start-16G] missing %EXE%
  echo Keep this script in the package root, next to bin\.
  goto :fail
)

if "%KVMEM_MODEL%"=="" set "KVMEM_MODEL=%HERE%models\Qwen3.8-27B-GSQ-RCO-IQ3_S-mtp.gguf"
if "%KVMEM_MMPROJ%"=="" set "KVMEM_MMPROJ=%HERE%models\mmproj-Qwen3.8-27B-Q5_K-MIX.gguf"
if not exist "%KVMEM_MODEL%" (
  echo [Start-16G] model not found: %KVMEM_MODEL%
  echo Put the model gguf into models\ next to this script, or set KVMEM_MODEL.
  goto :fail
)
if not exist "%KVMEM_MMPROJ%" set "KVMEM_MMPROJ="
if "%KVMEM_PORT%"=="" set "KVMEM_PORT=18200"

tasklist /fi "imagename eq llama-kvmem-server.exe" | find /i "llama-kvmem-server.exe" >nul && (
  echo [Start-16G] a llama-kvmem-server.exe is already running - stop it first.
  goto :fail
)

rem Hybrid KV: keep the newest 65536 positions in VRAM and quantize the draft KV to
rem q4_0 so it stays in VRAM entirely. No GGML_CUDA_FA_VEC_MAX_Q: at draft length 5
rem the vector kernel measured 16-22% slower than the MMA path at 100K/241K (plan 2.2).
rem If VRAM runs out on this machine, the tested fallback is:
rem   set "LLAMA_KV_HYBRID_KEEP=32768"
rem   set "LLAMA_KV_HYBRID_DRAFT_KEEP=196608"
rem   (and remove the --spec-kv-dtype q4_0 below) - measured peak 15,607 MiB.
set "CUDA_VISIBLE_DEVICES=0"
set "CUDA_DEVICE_ORDER=PCI_BUS_ID"
set "LLAMA_KV_HYBRID_KEEP=65536"
set "LLAMA_KV_HYBRID_DRAFT_KEEP="

set "MM="
if not "%KVMEM_MMPROJ%"=="" set "MM=--mmproj %KVMEM_MMPROJ% "

echo [Start-16G] starting server on port %KVMEM_PORT% ...
"%EXE%" -m "%KVMEM_MODEL%" %MM%--no-mmproj-offload --host 127.0.0.1 --port %KVMEM_PORT% ^
 -c 262144 -n 16384 -b 512 -ub 512 --kvmem-budget 245760 --kvmem-gen-reserve 16384 ^
 --kvmem-block-tokens 128 --kvmem-query-policy user -ctk q4_0 -ctv q4_0 ^
 --spec-type draft-mtp --spec-draft-n-max 5 --spec-draft-p-min 0.3 --spec-kv-dtype q4_0 ^
 --enable-thinking --reasoning-budget 4096 --kvmem-method recency --kvmem-sink-tokens 28672 ^
 %KVMEM_EXTRA%
goto :eof

:fail
pause
exit /b 1
