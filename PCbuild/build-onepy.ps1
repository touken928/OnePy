# Builds the single-file onepy executable and leaves it in .\dist.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

function Invoke-Native {
    param([string]$File, [string[]]$Arguments)
    & $File @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$File $($Arguments -join ' ') failed with exit code $LASTEXITCODE"
    }
}

# --- 1. External dependencies -------------------------------------------------
Write-Host '==> Fetching externals'
cmd /c 'PCbuild\get_externals.bat'
if ($LASTEXITCODE -ne 0) { throw 'get_externals.bat failed' }

if (-not (Test-Path 'externals\openssl-src')) {
    Invoke-Native git @('clone','--depth','1','--branch','openssl-3.5.10',
        'https://github.com/python/cpython-source-deps','externals\openssl-src')
}
if (-not (Test-Path 'externals\libffi-src')) {
    Invoke-Native git @('clone','--depth','1','--branch','libffi-3.4.4',
        'https://github.com/python/cpython-source-deps','externals\libffi-src')
}

# --- 2. Static OpenSSL --------------------------------------------------------
Write-Host '==> Building static OpenSSL'
Push-Location 'externals\openssl-src'
try {
    $perl = (Get-Command perl -ErrorAction SilentlyContinue).Source
    if (-not $perl) { throw 'perl.exe not found on PATH' }

    # Drop the -x64 suffix so the output is libcrypto.lib / libssl.lib.
    $conf = Get-Content 'Configurations\10-main.conf' -Raw
    $conf = $conf -replace 'multilib\s*=>\s*"-x64"', 'multilib         => ""'
    Set-Content 'Configurations\10-main.conf' -Value $conf -NoNewline

    Remove-Item 'makefile','Makefile','builddata.pm' -ErrorAction SilentlyContinue
    $env:CONFIGURE_INSIST = '1'
    Invoke-Native $perl @('Configure','VC-WIN64A','no-shared','no-tests','no-apps','no-asm','no-uplink')

    $mf = Get-Content 'makefile' -Raw
    $mf = $mf -replace '(?m)^PERL=.*$', "PERL=$perl"
    Set-Content 'makefile' -Value $mf -NoNewline
    Remove-Item 'builddata.pm' -ErrorAction SilentlyContinue

    Invoke-Native nmake @('/NOLOGO','build_libs')
    Copy-Item 'libcrypto.lib','libssl.lib' '..\openssl-bin-3.5.10\amd64\' -Force
}
finally {
    Pop-Location
}

# --- 3. Static libffi ---------------------------------------------------------
Write-Host '==> Building static libffi'
$ffiSrc = 'externals\libffi-src'
$ffiInc = 'externals\libffi-3.4.4\amd64\include'
$ffiOut = 'externals\libffi-3.4.4\amd64'
$ffiObj = Join-Path $env:TEMP 'onepy-libffi'
New-Item -ItemType Directory -Force $ffiObj | Out-Null

$ffiIncludes = @("/I$ffiInc", "/I$ffiSrc\include", "/I$ffiSrc\src", "/I$ffiSrc\src\x86")
$ffiDefines  = @('/D_AMD64_','/DX86_WIN64','/DFFI_BUILDING_DLL','/DNDEBUG','/D_CRT_SECURE_NO_WARNINGS')
$ffiCFlags   = @('/nologo','/c','/O2','/MD')

$ffiSources = @('prep_cif','types','raw_api','java_raw_api','closures','tramp')
foreach ($name in $ffiSources) {
    Invoke-Native cl ($ffiCFlags + $ffiIncludes + $ffiDefines + @("/Fo$ffiObj\$name.obj", "$ffiSrc\src\$name.c"))
}
Invoke-Native cl ($ffiCFlags + $ffiIncludes + $ffiDefines + @("/Fo$ffiObj\ffiw64.obj", "$ffiSrc\src\x86\ffiw64.c"))

$asm = Join-Path $ffiObj 'win64.asm'
$asmArgs = @('/nologo','/EP') + $ffiIncludes + $ffiDefines + @("$ffiSrc\src\x86\win64_intel.S")
& cl @asmArgs > $asm
if ($LASTEXITCODE -ne 0) { throw 'preprocessing win64_intel.S failed' }
Invoke-Native ml64 @('/nologo','/c',"/Fo$ffiObj\win64.obj",$asm)

$ffiObjects = (Get-ChildItem $ffiObj -Filter *.obj | ForEach-Object FullName)
Invoke-Native lib (@('/nologo',"/out:$ffiOut\libffi-8.lib") + $ffiObjects)

# --- 4. Build CPython (first pass bootstraps _freeze_module) --------------------
Write-Host '==> Building CPython (bootstrap)'
cmd /c 'PCbuild\build.bat -p x64 -c Release -k'
if ($LASTEXITCODE -ne 0) { throw 'bootstrap build failed' }

Write-Host '==> Regenerating frozen stdlib'
$py = Join-Path $root 'PCbuild\amd64\python.exe'
Invoke-Native $py @('-X','utf8','Tools\build\freeze_modules.py')

Write-Host '==> Building CPython (final)'
cmd /c 'PCbuild\build.bat -p x64 -c Release -t Rebuild -k'
if ($LASTEXITCODE -ne 0) { throw 'final build failed' }

# --- 5. Link the core statically into python.exe -------------------------------
Write-Host '==> Linking static core'
$objRsp = Join-Path $root 'build\onepy-objs.rsp'
New-Item -ItemType Directory -Force (Split-Path $objRsp) | Out-Null
$coreObjs = Get-ChildItem 'PCbuild\obj\314amd64_Release\pythoncore' -Filter *.obj |
    ForEach-Object { '"' + $_.FullName + '"' }
$coreObjs += '"' + (Resolve-Path 'PCbuild\obj\314amd64_Release\python\python.obj').Path + '"'
$coreObjs | Set-Content $objRsp -Encoding ASCII

$linkArgs = @(
    '/NOLOGO',
    '/OUT:PCbuild\amd64\python.exe',
    '/SUBSYSTEM:CONSOLE',
    '/MACHINE:X64',
    '/IMPLIB:PCbuild\amd64\python314.lib',
    '/NODEFAULTLIB:vcruntime.lib',
    "@$objRsp",
    'PCbuild\obj\314amd64_Release\python\python_exe.res',
    'PCbuild\amd64\zlib-ng.lib',
    'PCbuild\amd64\liblzma.lib',
    'externals\libffi-3.4.4\amd64\libffi-8.lib',
    'externals\openssl-bin-3.5.10\amd64\libcrypto.lib',
    'externals\openssl-bin-3.5.10\amd64\libssl.lib',
    'version.lib','ws2_32.lib','pathcch.lib','bcrypt.lib','advapi32.lib',
    'shell32.lib','ole32.lib','oleaut32.lib','crypt32.lib','iphlpapi.lib',
    'Rpcrt4.lib','wbemuuid.lib','propsys.lib','winmm.lib','user32.lib',
    'gdi32.lib','libvcruntime.lib'
)
Invoke-Native link $linkArgs

# --- 6. Package the executable ------------------------------------------------
Write-Host '==> Packaging'
$version = (& $py -c "import sys; print('%d.%d.%d' % sys.version_info[:3])").Trim()
$date = if ($env:ONEPY_DATE) { $env:ONEPY_DATE } else { [DateTime]::UtcNow.ToString('yyyyMMdd') }
$asset = if ($env:ONEPY_ASSET) { $env:ONEPY_ASSET } else { "onepy-$date.exe" }

New-Item -ItemType Directory -Force 'dist' | Out-Null
Copy-Item 'PCbuild\amd64\python.exe' "dist\$asset" -Force

Write-Host '==> Compressing with UPX'
Invoke-Native upx @('--best','--lzma',"dist\$asset")
Invoke-Native upx @('-t',"dist\$asset")

Write-Host '==> Smoke test'
& "dist\$asset" -c "import ssl, sqlite3, ctypes, hashlib, compression.zstd; print('onepy ok')"
if ($LASTEXITCODE -ne 0) { throw 'smoke test failed' }

Write-Host "Built dist\$asset"
