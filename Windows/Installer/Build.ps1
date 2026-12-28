#requires -Version 7.0
[CmdletBinding()]
param(
    [string]$Compiler,
    [switch]$VerifySetup,
    [string]$LicenseFile
)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$standalone = Test-Path -LiteralPath "$root\Windows\Assets\LogoMark.png"
$work = if ($standalone) { "$root\Windows\obj\win-setup" } else { "$root\_scratch\win-setup" }
if (!$Compiler) {
    $Compiler = @(
        "$work\inno\ISCC.exe"
        "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
        "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
        (Get-Command ISCC.exe -ErrorAction SilentlyContinue).Source
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
}
if (!$Compiler) { throw 'Inno Setup 6.7.3 is required. Supply -Compiler with the ISCC.exe path.' }
if (!$LicenseFile) {
    $LicenseFile = Join-Path $root 'Windows\LICENSE'
}
$assets = Join-Path $root 'Windows\Assets'
if (!(Test-Path -LiteralPath $assets)) { $assets = Join-Path $root 'Resources' }
$license = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $LicenseFile))
$staging = Join-Path $work ("payload-" + [Guid]::NewGuid().ToString('N'))
$destination = if ($VerifySetup) { "$work\QA" } elseif ($standalone) { "$root\Windows\bin\Setup" } else { "$root\dist\Windows\Setup" }
foreach ($dir in $staging,$destination) { [IO.Directory]::CreateDirectory($dir) | Out-Null }

# The language file is build input, never executed. Pin it to the reviewed revision.
$translation = Join-Path $work 'ChineseTraditional.isl'
if (!(Test-Path -LiteralPath $translation)) {
    Invoke-WebRequest 'https://raw.githubusercontent.com/jrsoftware/issrc/is-6_7_3/Files/Languages/Unofficial/ChineseTraditional.isl' -OutFile $translation
}
if ((Get-FileHash -LiteralPath $translation).Hash -ne 'AB22B0EBF82969D1C9A7208E0E9F60E5119C0C95B9DACC00EB8E5582C7D3C604') {
    throw 'Unexpected Traditional Chinese language file.'
}
$simplified = Join-Path $work 'ChineseSimplified.isl'
if (!(Test-Path -LiteralPath $simplified)) {
    Invoke-WebRequest 'https://raw.githubusercontent.com/jrsoftware/issrc/is-6_7_3/Files/Languages/Unofficial/ChineseSimplified.isl' -OutFile $simplified
}
if ((Get-FileHash -LiteralPath $simplified).Hash -ne '7D544B9BB1D142CFA11F2E5D3CC8ABE2E55F8E066C5124E3772675AA236E1278') {
    throw 'Unexpected Simplified Chinese language file.'
}
$project = Join-Path $root 'Windows\App\VgnStudio.csproj'
$version = ([xml](Get-Content -LiteralPath $project -Raw)).Project.PropertyGroup.Version
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw 'Expected major.minor.patch' }
# Keep the packaging checkout's repository URL and commit out of the distributed app.
dotnet publish $project -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:EnableCompressionInSingleFile=false `
    -p:EnableSourceControlManagerQueries=false -p:IncludeSourceRevisionInInformationalVersion=false -p:PublishRepositoryUrl=false -o $staging
if ($LASTEXITCODE -ne 0) { throw 'dotnet publish failed' }
$exe = Join-Path $staging 'VGNStudio.exe'
$info = (Get-Item $exe).VersionInfo
if ($info.FileVersion -ne "$version.0" -or $info.ProductVersion -ne $version) { throw 'Unexpected payload version' }
[IO.File]::WriteAllText("$staging\LICENSE.txt",$license,[Text.UTF8Encoding]::new($true))
$packages = (Get-Content "$root\Windows\App\obj\project.assets.json" -Raw | ConvertFrom-Json -AsHashtable).packageFolders.Keys
$tfm = ([xml](Get-Content -LiteralPath $project -Raw)).Project.PropertyGroup.TargetFramework
$config = Get-Content "$root\Windows\App\bin\Release\$tfm\win-x64\VGNStudio.runtimeconfig.json" -Raw | ConvertFrom-Json
$notices = foreach ($fw in $config.runtimeOptions.includedFrameworks) {
    $relative = $fw.name.ToLowerInvariant()+'.runtime.win-x64\'+$fw.version
    $dir = $packages | ForEach-Object { Join-Path $_ $relative } | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (!$dir) { throw "Missing runtime license for $relative" }
    $files = Get-ChildItem -LiteralPath $dir -File | Where-Object Name -In 'LICENSE','LICENSE.TXT','THIRD-PARTY-NOTICES.TXT'
    if (!$files) { throw "Missing license text for $relative" }
    foreach ($file in $files) {
        "$relative / $($file.Name)"
        Get-Content -LiteralPath $file.FullName -Raw
    }
}
$notices += @('', 'Windows SDK for .NET (Windows Runtime projections)', 'Copyright Microsoft Corporation. All rights reserved.', 'https://aka.ms/WinSDKLicenseURL')
[IO.File]::WriteAllLines("$staging\THIRD-PARTY-NOTICES.txt",[string[]]$notices,[Text.UTF8Encoding]::new($true))

$flags = @('/Q',"/DPayload=$staging","/DDestination=$staging","/DTranslation=$translation","/DSimplified=$simplified")
if ($VerifySetup) { $flags += '/DVerifySetup' }
& $Compiler @flags "$PSScriptRoot\Studio.iss"
if ($LASTEXITCODE -ne 0) { throw 'Inno Setup build failed' }
& "$PSScriptRoot\Compile.ps1" -Staging $staging -Assets $assets -Version $version -VerifySetup:$VerifySetup
$name = "VGN-Studio-$version-Windows-x64-Setup.exe"
$hash = (Get-FileHash -LiteralPath "$staging\$name" -Algorithm SHA256).Hash.ToLowerInvariant()
Copy-Item -LiteralPath "$staging\$name" -Destination "$destination\$name"
if ((Get-FileHash "$destination\$name").Hash -ne $hash) { throw 'Output hash mismatch' }
Set-Content -LiteralPath "$destination\$name.sha256" -Value "$hash  $name" -Encoding ascii
Write-Host "Setup: $destination\$name"
Write-Host "SHA-256: $hash"
