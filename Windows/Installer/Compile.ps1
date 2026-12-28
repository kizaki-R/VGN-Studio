# Build a WPF front end against Windows .NET Framework using the .NET SDK.
param(
    [Parameter(Mandatory)][string]$Staging,
    [Parameter(Mandatory)][string]$Assets,
    [Parameter(Mandatory)][string]$Version,
    [switch]$VerifySetup
)
$ErrorActionPreference='Stop'
if ($Version -notmatch '^\d+\.\d+\.\d+$') {throw 'Invalid version'}
$framework = Join-Path $env:windir 'Microsoft.NET\Framework64\v4.0.30319'
$sdk = dotnet --version
$base = dotnet --list-sdks | Where-Object { $_.StartsWith("$sdk [") } | Select-Object -First 1
$csc = Join-Path ($base.Split('[')[1].TrimEnd(']')) "$sdk\Roslyn\bincore\csc.dll"
Set-Content -LiteralPath "$Staging\PackageInfo.cs" -Encoding utf8 -Value "static class PackageInfo { public const string Version = ""$Version""; }"
$output = "$Staging\VGN-Studio-$Version-Windows-x64-Setup.exe"
$flags = @('/target:winexe','/platform:x64','/noconfig','/nostdlib+','/nologo','/optimize+','/debug-','/deterministic+','/utf8output',
    "/win32icon:$PSScriptRoot\..\App\Studio.ico","/win32manifest:$PSScriptRoot\..\App\app.manifest",
    "/out:$output","/resource:$Staging\Engine.exe,Engine","/resource:$Assets\Logo1024.png,Art",
    "/resource:$PSScriptRoot\Window.xaml,View","/resource:$Staging\LICENSE.txt,License")
foreach ($lib in 'mscorlib','System','System.Core','System.Xml','System.Xaml','WPF\PresentationCore','WPF\WindowsBase','WPF\PresentationFramework') {
    $flags += "/reference:$framework\$lib.dll"
}
if ($VerifySetup) { $flags+='/define:QA' }
dotnet $csc @flags "$PSScriptRoot\Setup.cs" "$Staging\PackageInfo.cs"
if ($LASTEXITCODE -ne 0) {throw 'Failed to compile the setup window.'}
