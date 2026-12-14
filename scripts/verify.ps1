param(
	[string]$Filter = "",
	[switch]$VerboseOutput,
	[switch]$SkipFormat,
	[switch]$SkipContentCheck,
	[switch]$Fix
)

$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $root

try {
	$rokitBin = Join-Path $env:USERPROFILE ".rokit\bin"
	if (Test-Path $rokitBin) {
		$env:PATH = "$rokitBin;$env:PATH"
	}

	foreach ($tool in @("lune", "selene", "stylua")) {
		if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
			Write-Error "Required tool '$tool' not found. Run 'rokit install' in $root first."
			exit 1
		}
	}

	$luauTargets = @(
		"src/ReplicatedFirst",
		"src/ReplicatedStorage",
		"src/ServerScriptService",
		"src/StarterPlayer",
		"tests",
		"scripts"
	)
	$lintTargets = @(
		"src/ReplicatedFirst",
		"src/ReplicatedStorage",
		"src/ServerScriptService",
		"src/StarterPlayer"
	)

	# 1. Format check / fix (excludes vendored ServerStorage/Packages)
	if ($Fix) {
		& stylua @luauTargets
		if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
	} elseif (-not $SkipFormat) {
		$fmtOut = & stylua --check @luauTargets 2>&1
		if ($LASTEXITCODE -ne 0) {
			Write-Host "FAIL [stylua] formatting issues found (run scripts/verify.ps1 -Fix):"
			$fmtOut | ForEach-Object { Write-Host $_ }
			exit $LASTEXITCODE
		}
	}

	# 2. Static lint (excludes vendored ServerStorage/Packages)
	$lintOut = & selene @lintTargets 2>&1
	if ($LASTEXITCODE -ne 0) {
		Write-Host "FAIL [selene] lint issues found:"
		$lintOut | ForEach-Object { Write-Host $_ }
		exit $LASTEXITCODE
	}

	# 3. Content pipeline integrity (Excel .xlsx <-> .txt sync + EN/KO localization checks)
	if (-not $SkipContentCheck) {
		$tableCheckOut = python scripts/sync_tables.py --check 2>&1
		if ($LASTEXITCODE -ne 0) {
			$tableCheckOut | ForEach-Object { Write-Host $_ }
			exit $LASTEXITCODE
		}

		$locCheckOut = python scripts/sync_localization.py --check 2>&1
		if ($LASTEXITCODE -ne 0) {
			$locCheckOut | ForEach-Object { Write-Host $_ }
			exit $LASTEXITCODE
		}
	}

	# 4. Unit & simulation tests (Lune)
	$luneArgs = @("run", "scripts/run-tests")
	if ($Filter -ne "" -or $VerboseOutput) {
		$luneArgs += "--"
		if ($Filter -ne "") { $luneArgs += $Filter }
		if ($VerboseOutput) { $luneArgs += "--verbose" }
	}

	$testOut = & lune @luneArgs 2>&1
	$testCode = $LASTEXITCODE
	$testOut | ForEach-Object { Write-Host $_ }
	if ($testCode -ne 0) { exit $testCode }

	Write-Host "VERIFY OK (stylua + selene + content-check + lune)"
} finally {
	Pop-Location
}
