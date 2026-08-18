$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$payload = Join-Path $root 'payload'
$release = Join-Path $root 'release'

Remove-Item -LiteralPath $payload -Recurse -Force -ErrorAction SilentlyContinue
dotnet publish (Join-Path $root 'src\ArizonaSunshineNoVRLauncher.csproj') -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:DebugType=None -o $payload
Copy-Item -LiteralPath (Join-Path $root 'src\patch_freemove_only.ps1') -Destination (Join-Path $payload 'patch_freemove_only.ps1') -Force
$nugetRoot = if ($env:NUGET_PACKAGES) { $env:NUGET_PACKAGES } else { Join-Path $env:USERPROFILE '.nuget\packages' }
$cecil = Join-Path $nugetRoot 'mono.cecil\0.11.5\lib\netstandard2.0\Mono.Cecil.dll'
if (-not (Test-Path -LiteralPath $cecil)) { throw 'Mono.Cecil 0.11.5 was not restored. Run the build again while connected to NuGet.' }
New-Item -ItemType Directory -Force -Path (Join-Path $payload 'Support') | Out-Null
Copy-Item -LiteralPath $cecil -Destination (Join-Path $payload 'Support\Mono.Cecil.dll') -Force

$compiler = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'
if (-not (Test-Path -LiteralPath $compiler)) { throw 'Inno Setup 6 is required to build the installer.' }
& $compiler (Join-Path $root 'installer\ArizonaSunshineNoVRModKit.iss')
Write-Host "Built: $(Join-Path $release 'ArizonaSunshineNoVRModKit-Setup.exe')"
