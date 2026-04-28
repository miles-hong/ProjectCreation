param(
    [string]$SolutionName = "CleanArchitectureApp",
    [switch]$Force,
    [switch]$NoRestore
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$SlnxPath = "$SolutionName.slnx"
$SrcPath = 'src'
$ArtifactsPath = 'artifacts'

function Write-Step {
    param(
        [string]$Message,
        [ConsoleColor]$Color = [ConsoleColor]::Cyan
    )
    Write-Host $Message -ForegroundColor $Color
}

function Safe-OutFile {
    param(
        [string]$Path,
        [string]$Content
    )
    $directory = Split-Path -Path $Path
    if ($directory -and -not (Test-Path $directory)) {
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
    }
    $Content | Out-File -FilePath $Path -Encoding utf8 -Force
}

Write-Step "--- Initializing Clean Architecture (.NET 10 + CPM Fix) ---"

if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) {
    throw 'The .NET CLI is not available on PATH. Install .NET SDK 10 or later and try again.'
}

$projectFolders = @(
    "$SrcPath/Domain",
    "$SrcPath/Application",
    "$SrcPath/Infrastructure",
    "$SrcPath/Contracts",
    "$SrcPath/Api",
    "$SrcPath/Web"
)

if ($Force) {
    Write-Step 'Force mode enabled: removing existing artifacts and folders...' ([ConsoleColor]::Yellow)
    foreach ($folder in $projectFolders + @($ArtifactsPath)) {
        if (Test-Path $folder) {
            Remove-Item -Path $folder -Recurse -Force
        }
    }

    foreach ($file in @('Directory.Build.props', 'Directory.Packages.props', $SlnxPath)) {
        if (Test-Path $file) {
            Remove-Item -Path $file -Force
        }
    }
}

New-Item -ItemType Directory -Path $SrcPath, $ArtifactsPath -Force | Out-Null

$buildProps = @"
<Project>
  <PropertyGroup>
    <ArtifactsPath>`$(MSBuildThisFileDirectory)artifacts</ArtifactsPath>
  </PropertyGroup>
</Project>
"@
Safe-OutFile 'Directory.Build.props' $buildProps

$packageProps = @"
<Project>
  <PropertyGroup>
    <ManagePackageVersionsCentrally>true</ManagePackageVersionsCentrally>
    <CentralPackageTransitivePinningEnabled>true</CentralPackageTransitivePinningEnabled>
  </PropertyGroup>
  <ItemGroup>
    <PackageVersion Include="Microsoft.AspNetCore.OpenApi" Version="10.0.5" />
    <PackageVersion Include="Swashbuckle.AspNetCore" Version="10.1.4" />
    <PackageVersion Include="MediatR" Version="14.1.0" />
    <PackageVersion Include="FluentValidation.DependencyInjectionExtensions" Version="12.1.1" />
    <PackageVersion Include="AutoMapper" Version="16.1.1" />
    <PackageVersion Include="Microsoft.EntityFrameworkCore.SqlServer" Version="10.0.5" />
    <PackageVersion Include="Microsoft.EntityFrameworkCore.Tools" Version="10.0.5" />
    <PackageVersion Include="Microsoft.AspNetCore.Components.WebAssembly" Version="10.0.5" />
    <PackageVersion Include="Microsoft.AspNetCore.Components.WebAssembly.DevServer" Version="10.0.5" />
    <PackageVersion Include="Microsoft.Extensions.Http" Version="10.0.5" />
  </ItemGroup>
</Project>
"@
Safe-OutFile 'Directory.Packages.props' $packageProps

Write-Step 'Creating projects...' ([ConsoleColor]::Yellow)

$projects = @(
    @{ Path = "$SrcPath/Domain"; Template = 'classlib' },
    @{ Path = "$SrcPath/Application"; Template = 'classlib' },
    @{ Path = "$SrcPath/Infrastructure"; Template = 'classlib' },
    @{ Path = "$SrcPath/Contracts"; Template = 'classlib' },
    @{ Path = "$SrcPath/Api"; Template = 'webapi' },
    @{ Path = "$SrcPath/Web"; Template = 'blazorwasm' }
)

foreach ($project in $projects) {
    dotnet new $project.Template -o $project.Path --no-restore
}

Write-Step 'Adding project references...' ([ConsoleColor]::Yellow)

dotnet add "$SrcPath/Application/Application.csproj" reference "$SrcPath/Domain/Domain.csproj" "$SrcPath/Contracts/Contracts.csproj"
dotnet add "$SrcPath/Infrastructure/Infrastructure.csproj" reference "$SrcPath/Application/Application.csproj"
dotnet add "$SrcPath/Api/Api.csproj" reference "$SrcPath/Application/Application.csproj" "$SrcPath/Infrastructure/Infrastructure.csproj"
dotnet add "$SrcPath/Web/Web.csproj" reference "$SrcPath/Contracts/Contracts.csproj"

Write-Step 'Removing hardcoded PackageReference versions for CPM compliance...' ([ConsoleColor]::Yellow)
Get-ChildItem -Path $SrcPath -Filter '*.csproj' -Recurse | ForEach-Object {
    $content = Get-Content -Raw -Path $_.FullName
    $updated = $content -replace '(?<=<PackageReference[^>]*?)\s+Version="[^"]*"', ''
    if ($updated -ne $content) {
        $updated | Set-Content -Path $_.FullName -Encoding utf8
    }
}

Write-Step 'Adding package references without version pinning...' ([ConsoleColor]::Yellow)

dotnet add "$SrcPath/Application/Application.csproj" package MediatR --no-restore
dotnet add "$SrcPath/Application/Application.csproj" package FluentValidation.DependencyInjectionExtensions --no-restore
dotnet add "$SrcPath/Application/Application.csproj" package AutoMapper --no-restore
dotnet add "$SrcPath/Infrastructure/Infrastructure.csproj" package Microsoft.EntityFrameworkCore.SqlServer --no-restore
dotnet add "$SrcPath/Infrastructure/Infrastructure.csproj" package Microsoft.EntityFrameworkCore.Tools --no-restore
dotnet add "$SrcPath/Api/Api.csproj" package Swashbuckle.AspNetCore --no-restore

Write-Step 'Stripping package reference Version attributes for CPM compatibility...' ([ConsoleColor]::Yellow)
Get-ChildItem -Path $SrcPath -Filter '*.csproj' -Recurse | ForEach-Object {
    $content = Get-Content -Raw -Path $_.FullName
    $updated = $content -replace '(?<=<PackageReference[^>]*?)\s+Version="[^"]*"', ''
    if ($updated -ne $content) {
        $updated | Set-Content -Path $_.FullName -Encoding utf8
    }
}

$slnxContent = @"
<Solution>
  <Folder Name="/src/">
    <Project Path="src/Domain/Domain.csproj" />
    <Project Path="src/Application/Application.csproj" />
    <Project Path="src/Infrastructure/Infrastructure.csproj" />
    <Project Path="src/Contracts/Contracts.csproj" />
    <Project Path="src/Api/Api.csproj" />
    <Project Path="src/Web/Web.csproj" />
  </Folder>
</Solution>
"@
Safe-OutFile $SlnxPath $slnxContent

Get-ChildItem -Path $SrcPath -Filter 'Class1.cs' -Recurse | Remove-Item -Force

if (-not $NoRestore) {
    Write-Step 'Restoring packages...' ([ConsoleColor]::Yellow)
    dotnet restore
}

Write-Step '--- Fixed! Run "dotnet build" to verify. ---' ([ConsoleColor]::Green)
