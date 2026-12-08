# One-time setup for Windows.
# Installs vcpkg globally in C:\vcpkg so it can be shared between projects,
# and sets VCPKG_ROOT so CMake finds the vcpkg toolchain automatically.

$vcpkgRoot = "C:\vcpkg"

if (-not (Test-Path $vcpkgRoot)) {
    git clone https://github.com/Microsoft/vcpkg.git $vcpkgRoot
}

Push-Location $vcpkgRoot
.\bootstrap-vcpkg.bat
.\vcpkg integrate install
Pop-Location

# Persist VCPKG_ROOT for the current user (restart CLion/terminals afterwards)
[Environment]::SetEnvironmentVariable("VCPKG_ROOT", $vcpkgRoot, "User")
$env:VCPKG_ROOT = $vcpkgRoot

Write-Host "vcpkg installed at $vcpkgRoot and VCPKG_ROOT set."
