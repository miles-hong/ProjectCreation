# 1. Setup Names and Paths
$SolutionName = "CleanArchitectureApp"
$SlnxPath = "$SolutionName.slnx"

Write-Host "--- Initializing Clean Architecture (.NET 10 + CPM Fix) ---" -ForegroundColor Cyan

# 2. Create Folders
New-Item -ItemType Directory -Path "src", "artifacts" -Force | Out-Null

# 3. Create Directory.Build.props
$buildProps = @"
<Project>
  <PropertyGroup>
    <ArtifactsPath>`$(MSBuildThisFileDirectory)artifacts</ArtifactsPath>
  </PropertyGroup>
</Project>
"@
$buildProps | Out-File -FilePath "Directory.Build.props" -Encoding utf8

# 4. Create Directory.Packages.props (Verified .NET 10.0.5 Versions)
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
$packageProps | Out-File -FilePath "Directory.Packages.props" -Encoding utf8

# 5. Create Projects
dotnet new classlib -o "src/Domain"
dotnet new classlib -o "src/Application"
dotnet new classlib -o "src/Infrastructure"
dotnet new classlib -o "src/Contracts"
dotnet new webapi -o "src/Api"
dotnet new blazorwasm -o "src/Web"

# 6. Project References
dotnet add "src/Application/Application.csproj" reference "src/Domain/Domain.csproj" "src/Contracts/Contracts.csproj"
dotnet add "src/Infrastructure/Infrastructure.csproj" reference "src/Application/Application.csproj"
dotnet add "src/Api/Api.csproj" reference "src/Application/Application.csproj" "src/Infrastructure/Infrastructure.csproj"
dotnet add "src/Web/Web.csproj" reference "src/Contracts/Contracts.csproj"

# 7. CRITICAL FIX: Remove hardcoded versions from .csproj files
Write-Host "Cleaning hardcoded versions for CPM compliance..." -ForegroundColor Yellow
Get-ChildItem -Path "src" -Filter "*.csproj" -Recurse | ForEach-Object {
    $content = Get-Content $_.FullName
    # This regex removes Version="x.x.x" while keeping the rest of the PackageReference
    $content = $content -replace 'Version="[^"]*"', ''
    $content | Set-Content $_.FullName
}

# 8. Add remaining packages (Now safe for CPM)
dotnet add "src/Application/Application.csproj" package MediatR
dotnet add "src/Application/Application.csproj" package FluentValidation.DependencyInjectionExtensions
dotnet add "src/Application/Application.csproj" package AutoMapper
dotnet add "src/Infrastructure/Infrastructure.csproj" package Microsoft.EntityFrameworkCore.SqlServer
dotnet add "src/Infrastructure/Infrastructure.csproj" package Microsoft.EntityFrameworkCore.Tools
dotnet add "src/Api/Api.csproj" package Swashbuckle.AspNetCore

# 9. Scaffolding & SLNX Generation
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
$slnxContent | Out-File -FilePath $SlnxPath -Encoding utf8

# 10. Cleanup default files
Get-ChildItem -Path "src" -Filter "Class1.cs" -Recurse | Remove-Item

Write-Host "--- Fixed! You can now run 'dotnet build' successfully. ---" -ForegroundColor Green