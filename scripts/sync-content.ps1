param(
	[switch]$TablesOnly,
	[switch]$LocalizationOnly,
	[switch]$AtlasesOnly,
	[string]$AtlasCategory = ""
)

$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $root

try {
	$runAll = -not ($TablesOnly -or $LocalizationOnly -or $AtlasesOnly)

	if ($runAll -or $TablesOnly) {
		python scripts/sync_tables.py
		if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
	}

	if ($runAll -or $LocalizationOnly) {
		python scripts/sync_localization.py
		if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
	}

	if ($runAll -or $AtlasesOnly) {
		$atlasArgs = @("scripts/build_atlases.py")
		if ($AtlasCategory -ne "") {
			$atlasArgs += @("--only", $AtlasCategory)
		}
		& python @atlasArgs
		if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
	}

	Write-Host "CONTENT SYNC OK"
} finally {
	Pop-Location
}
