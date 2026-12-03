# Builds the single-file OnePy x64 executable and places it in .\dist.
[CmdletBinding()]
param(
    [switch]$RebuildExternals,
    [switch]$Rebuild,
    [string]$Output
)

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

function Initialize-MsvcEnv {
    if ((Get-Command cl -ErrorAction SilentlyContinue) -and
        (Get-Command msbuild -ErrorAction SilentlyContinue)) {
        return
    }
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path $vswhere)) {
        throw 'MSVC tools not on PATH and vswhere.exe not found'
    }
    $vsPath = (& $vswhere -property installationPath -latest -prerelease -products * `
        -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 | Select-Object -First 1)
    if (-not $vsPath) {
        throw 'Visual Studio with x64 C++ build tools not found'
    }
    $vcvars = Join-Path $vsPath 'VC\Auxiliary\Build\vcvars64.bat'
    if (-not (Test-Path $vcvars)) {
        throw "vcvars64.bat not found at $vcvars"
    }
    Write-Host "==> Initializing MSVC x64 environment ($vsPath)"
    $envLines = cmd /c "`"$vcvars`" >nul && set"
    if ($LASTEXITCODE -ne 0) { throw 'vcvars64.bat failed' }
    foreach ($line in $envLines) {
        if ($line -match '^([^=]+)=(.*)$') {
            [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process')
        }
    }
}

function Get-UpstreamVersions {
    $props = Get-Content 'PCbuild\python.props' -Raw
    $patch = Get-Content 'Include\patchlevel.h' -Raw

    $match = {
        param([string]$Text, [string]$Pattern, [string]$Name)
        if ($Text -notmatch $Pattern) { throw "Failed to parse $Name from upstream files" }
        return $Matches[1]
    }

    return @{
        PyMajor    = & $match $patch 'define\s+PY_MAJOR_VERSION\s+(\d+)' 'PY_MAJOR_VERSION'
        PyMinor    = & $match $patch 'define\s+PY_MINOR_VERSION\s+(\d+)' 'PY_MINOR_VERSION'
        OpenSSL    = & $match $props '<opensslDir[^>]*>\$\(ExternalsDir\)(openssl-[^\\<]+)' 'opensslDir'
        OpenSSLBin = & $match $props '<opensslOutDir[^>]*>\$\(ExternalsDir\)(openssl-bin-[^\\<]+)' 'opensslOutDir'
        Libffi     = & $match $props '<libffiDir[^>]*>\$\(ExternalsDir\)(libffi-[^\\<]+)' 'libffiDir'
    }
}

Initialize-MsvcEnv
$ver = Get-UpstreamVersions
$pyVer = "$($ver.PyMajor)$($ver.PyMinor)"
$opensslSrcDir = "externals\$($ver.OpenSSL)"
$opensslBinDir = "externals\$($ver.OpenSSLBin)\amd64"
$libffiSrcDir  = 'externals\libffi-src'
$libffiOutDir  = "externals\$($ver.Libffi)\amd64"

$opensslMarker = Join-Path $opensslBinDir '.onepy-static'
$needOpenSSL = $RebuildExternals -or -not (Test-Path $opensslMarker) -or ((Get-Content $opensslMarker -Raw).Trim() -ne $ver.OpenSSL)
$libffiMarker = Join-Path $libffiOutDir '.onepy-static'
$needLibffi = $RebuildExternals -or -not (Test-Path $libffiMarker) -or ((Get-Content $libffiMarker -Raw).Trim() -ne $ver.Libffi)

# --- 1. External dependencies -------------------------------------------------
Write-Host '==> Fetching externals'
$extArgs = '--no-tkinter --no-llvm'
if ($needOpenSSL) { $extArgs += ' --openssl-src' }
cmd /c "PCbuild\get_externals.bat $extArgs"
if ($LASTEXITCODE -ne 0) { throw 'get_externals.bat failed' }

if ($needLibffi) {
    $libffiTagFile = Join-Path $libffiSrcDir '.onepy-tag'
    $curLibffiTag = if (Test-Path $libffiTagFile) { (Get-Content $libffiTagFile -Raw).Trim() } else { '' }
    if (-not (Test-Path $libffiSrcDir) -or ($curLibffiTag -and $curLibffiTag -ne $ver.Libffi)) {
        Remove-Item -Recurse -Force $libffiSrcDir -ErrorAction SilentlyContinue
        Invoke-Native git @('clone','--depth','1','--branch',$ver.Libffi,
            'https://github.com/python/cpython-source-deps',$libffiSrcDir)
        Set-Content $libffiTagFile -Value $ver.Libffi -NoNewline
    }
}

# --- 2. Static OpenSSL --------------------------------------------------------
if ($needOpenSSL) {
    Write-Host "==> Building static $($ver.OpenSSL)"
    Push-Location $opensslSrcDir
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
        Copy-Item 'libcrypto.lib','libssl.lib' (Join-Path $root $opensslBinDir) -Force
    }
    finally {
        Pop-Location
    }
    Set-Content $opensslMarker -Value $ver.OpenSSL -NoNewline
}
else {
    Write-Host "==> Reusing static $($ver.OpenSSL)"
}

# --- 3. Static libffi ---------------------------------------------------------
if ($needLibffi) {
    Write-Host "==> Building static $($ver.Libffi)"
    $ffiInc = Join-Path $libffiOutDir 'include'
    $ffiObj = 'build\onepy\libffi'
    Remove-Item -Recurse -Force $ffiObj -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force $ffiObj | Out-Null

    $ffiIncludes = @("/I$ffiInc", "/I$libffiSrcDir\include", "/I$libffiSrcDir\src", "/I$libffiSrcDir\src\x86")
    $ffiDefines  = @('/D_AMD64_','/DX86_WIN64','/DFFI_BUILDING_DLL','/DNDEBUG','/D_CRT_SECURE_NO_WARNINGS')
    $ffiCFlags   = @('/nologo','/c','/O2','/MD')

    $ffiObjects = @()
    foreach ($name in @('prep_cif','types','raw_api','java_raw_api','closures','tramp')) {
        $obj = "$ffiObj\$name.obj"
        Invoke-Native cl ($ffiCFlags + $ffiIncludes + $ffiDefines + @("/Fo$obj", "$libffiSrcDir\src\$name.c"))
        $ffiObjects += $obj
    }
    $w64Obj = "$ffiObj\ffiw64.obj"
    Invoke-Native cl ($ffiCFlags + $ffiIncludes + $ffiDefines + @("/Fo$w64Obj", "$libffiSrcDir\src\x86\ffiw64.c"))
    $ffiObjects += $w64Obj

    $asm = "$ffiObj\win64.asm"
    & cl (@('/nologo','/EP') + $ffiIncludes + $ffiDefines + @("$libffiSrcDir\src\x86\win64_intel.S")) > $asm
    if ($LASTEXITCODE -ne 0) { throw 'preprocessing win64_intel.S failed' }
    $asmObj = "$ffiObj\win64.obj"
    Invoke-Native ml64 @('/nologo','/c',"/Fo$asmObj",$asm)
    $ffiObjects += $asmObj

    Invoke-Native lib (@('/nologo',"/out:$libffiOutDir\libffi-8.lib") + $ffiObjects)
    Set-Content $libffiMarker -Value $ver.Libffi -NoNewline
}
else {
    Write-Host "==> Reusing static $($ver.Libffi)"
}

# --- 4. Generate frozen stdlib metadata ---------------------------------------
Write-Host '==> Generating frozen stdlib metadata'
cmd /v:on /c 'call PCbuild\find_python.bat -q >nul && !PYTHON! -X utf8 onepy\freeze.py'
if ($LASTEXITCODE -ne 0) { throw 'onepy\freeze.py failed' }

# --- 5. Compile CPython core, frozen stdlib, and OnePy entry point ------------
Write-Host '==> Building CPython objects'
$targetsPath = Join-Path $PSScriptRoot 'onepy.targets'
$msCommon = @(
    '/m', '/nologo', '/v:m', '/clp:summary',
    '/p:Configuration=Release',
    '/p:Platform=x64',
    "/p:ForceImportBeforeCppTargets=$targetsPath"
)
$buildTarget = if ($Rebuild) { 'Rebuild' } else { 'Build' }
$compileTarget = if ($Rebuild) { 'Clean;BuildCompile' } else { 'BuildCompile' }

Invoke-Native msbuild (@('PCbuild\_freeze_module.vcxproj', "/t:$buildTarget") + $msCommon)
Invoke-Native msbuild (@('PCbuild\zlib-ng.vcxproj', "/t:$buildTarget") + $msCommon)
Invoke-Native msbuild (@('PCbuild\liblzma.vcxproj', "/t:$buildTarget") + $msCommon)
Invoke-Native msbuild (@('PCbuild\pythoncore.vcxproj', "/t:$compileTarget", '/p:BuildProjectReferences=false') + $msCommon)
Invoke-Native msbuild (@('PCbuild\python.vcxproj', "/t:$compileTarget", '/p:BuildProjectReferences=false') + $msCommon)

# --- 6. Link single-file executable -------------------------------------------
Write-Host '==> Linking static executable'
$exe = if ($Output) {
    $Output
} else {
    $asset = if ($env:ONEPY_ASSET) { $env:ONEPY_ASSET } else { 'onepy.exe' }
    Join-Path 'dist' $asset
}
New-Item -ItemType Directory -Force (Split-Path $exe -Parent) | Out-Null

$objBase = "PCbuild\obj\${pyVer}amd64_Release"
$objRsp = 'build\onepy\objs.rsp'
New-Item -ItemType Directory -Force (Split-Path $objRsp -Parent) | Out-Null

$coreObjs = Get-ChildItem "$objBase\pythoncore" -Filter *.obj |
    ForEach-Object { '"' + $_.FullName + '"' }
$coreObjs += '"' + (Resolve-Path "$objBase\python\main.obj").Path + '"'
$coreObjs | Set-Content $objRsp -Encoding ASCII

$linkArgs = @(
    '/NOLOGO',
    "/OUT:$exe",
    '/IMPLIB:build\onepy\onepy.lib',
    '/SUBSYSTEM:CONSOLE',
    '/MACHINE:X64',
    '/STACK:2000000',
    '/DYNAMICBASE',
    '/NXCOMPAT',
    '/OPT:REF,NOICF',
    '/LTCG',
    '/NODEFAULTLIB:vcruntime.lib',
    "@$objRsp",
    "$objBase\python\python_exe.res",
    'PCbuild\amd64\zlib-ng.lib',
    'PCbuild\amd64\liblzma.lib',
    "$libffiOutDir\libffi-8.lib",
    "$opensslBinDir\libcrypto.lib",
    "$opensslBinDir\libssl.lib",
    'version.lib','ws2_32.lib','pathcch.lib','bcrypt.lib','advapi32.lib',
    'shell32.lib','ole32.lib','oleaut32.lib','crypt32.lib','iphlpapi.lib',
    'Rpcrt4.lib','wbemuuid.lib','propsys.lib','winmm.lib','user32.lib',
    'gdi32.lib','libvcruntime.lib'
)
Invoke-Native link $linkArgs

# --- 7. Smoke test (standalone outside source tree) ---------------------------
Write-Host '==> Smoke test'
$smokeDir = Join-Path $env:TEMP "onepy-smoke-$PID"
$smokeCwd = Join-Path $smokeDir 'cwd'
New-Item -ItemType Directory -Force $smokeDir, $smokeCwd | Out-Null
try {
    $smokeExe = Join-Path $smokeDir (Split-Path $exe -Leaf)
    Copy-Item $exe $smokeExe -Force
    Push-Location $smokeCwd
    try {
        $smokeCode = @'
import os, sys, ssl, sqlite3, ctypes, hashlib, decimal, bz2, lzma
import compression.zstd, xml.etree.ElementTree, multiprocessing, asyncio, zoneinfo, winsound, unicodedata
assert os.path.normcase(sys.prefix) == os.path.normcase(os.path.dirname(sys.executable)), (sys.prefix, sys.executable)
assert sys.dllhandle != 0, sys.dllhandle
assert ctypes.pythonapi.Py_GetVersion is not None
print('onepy ok', sys.version.split()[0])
'@
        $out = & $smokeExe -c $smokeCode 2>&1
        if ($LASTEXITCODE -ne 0) { throw "smoke test failed: $out" }
        Write-Host $out
    }
    finally {
        Pop-Location
    }
}
finally {
    Remove-Item -Recurse -Force $smokeDir -ErrorAction SilentlyContinue
}

Write-Host "Built $exe"
