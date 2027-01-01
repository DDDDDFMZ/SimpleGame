param(
	[string]$GodotExe = "D:/Godot_v4.7/Godot_v4.7-stable_win64_console.exe",
	[string]$ProjectDir = (Split-Path -Parent $PSScriptRoot),
	[switch]$SkipAutoplay,
	[switch]$ParallelAutoplay,
	[switch]$WithExportSmoke,
	[string]$ExportExePath = "",
	[int]$EndlessWarnThreshold = 30,
	[switch]$FailOnEndlessWarn
)

$ErrorActionPreference = "Stop"

function Invoke-ProcessCaptured {
	param(
		[string]$FilePath,
		[string]$Arguments,
		[string]$WorkingDirectory
	)
	$psi = New-Object System.Diagnostics.ProcessStartInfo
	$psi.FileName = $FilePath
	$psi.Arguments = $Arguments
	$psi.WorkingDirectory = $WorkingDirectory
	$psi.UseShellExecute = $false
	$psi.RedirectStandardOutput = $true
	$psi.RedirectStandardError = $true
	$psi.CreateNoWindow = $true
	$psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
	$psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8

	$proc = New-Object System.Diagnostics.Process
	$proc.StartInfo = $psi
	$null = $proc.Start()
	$outTask = $proc.StandardOutput.ReadToEndAsync()
	$errTask = $proc.StandardError.ReadToEndAsync()
	$proc.WaitForExit()
	[System.Threading.Tasks.Task]::WaitAll(@($outTask, $errTask))

	return @{
		ExitCode = $proc.ExitCode
		StdOut = $outTask.Result
		StdErr = $errTask.Result
	}
}

function Find-LogViolations {
	param(
		[string]$TestName,
		[string]$CombinedText
	)
	$violations = New-Object System.Collections.Generic.List[string]
	if ([string]::IsNullOrEmpty($CombinedText)) { return $violations }

	$hardPatterns = @(
		"SCRIPT ERROR:",
		"Parse Error:",
		"ObjectDB instances leaked",
		"resources still in use",
		"\bLeaked\b",
		"GetBufferSize",
		"Start failed"
	)
	$lines = $CombinedText -split "`r?`n"
	foreach ($line in $lines) {
		$trimmed = $line.Trim()
		if ($trimmed -eq "") { continue }
		foreach ($pat in $hardPatterns) {
			if ($trimmed -match $pat) {
				$violations.Add("[$pat] $trimmed")
			}
		}
		if ($trimmed -match "^ERROR:") {
			if ($TestName -eq "test_data.gd" -and $trimmed -match "^ERROR: GameData: user://test_(unknown_guild_units|bad_balance|bad_origins)\.json") {
				continue
			}
			$violations.Add("[ERROR] $trimmed")
		}
	}
	return $violations
}

if (-not (Test-Path $GodotExe)) {
	Write-Error "Godot console executable not found: $GodotExe"
	exit 2
}

$swTotal = [System.Diagnostics.Stopwatch]::StartNew()
$failedCount = 0
$warnCount = 0

Write-Host "=== SimpleGame QA Gate ===" -ForegroundColor Cyan
Write-Host "Project: $ProjectDir"
Write-Host "Godot:   $GodotExe"

# Stage 1: Data validation
Write-Host "`n[Stage 1] validate_data.gd" -ForegroundColor Yellow
$valRes = Invoke-ProcessCaptured -FilePath $GodotExe -Arguments "--headless --path `"$ProjectDir`" --script tools/validate_data.gd" -WorkingDirectory $ProjectDir
$valViolations = Find-LogViolations -TestName "validate_data.gd" -CombinedText ($valRes.StdOut + "`n" + $valRes.StdErr)
$hasDataValid = $valRes.StdOut -match "(?m)^DATA VALID:"
if ($valRes.ExitCode -ne 0 -or -not $hasDataValid -or $valViolations.Count -gt 0) {
	Write-Host "FAIL validate_data.gd (exit=$($valRes.ExitCode), valid=$hasDataValid)" -ForegroundColor Red
	foreach ($v in $valViolations) { Write-Host "  $v" -ForegroundColor Red }
	if (-not $hasDataValid) { Write-Host $valRes.StdOut }
	if ($valRes.StdErr) { Write-Host $valRes.StdErr -ForegroundColor DarkRed }
	$failedCount++
} else {
	$validLine = ($valRes.StdOut -split "`r?`n" | Where-Object { $_ -match "^DATA VALID:" } | Select-Object -First 1)
	Write-Host "PASS $validLine" -ForegroundColor Green
}

# Stage 2: Headless unit test suite
Write-Host "`n[Stage 2] Headless test suite (tests/test_*.gd)" -ForegroundColor Yellow
$tests = Get-ChildItem -Path (Join-Path $ProjectDir "tests") -Filter "test_*.gd" | Sort-Object Name
$passedTests = 0
foreach ($t in $tests) {
	$relPath = "tests/" + $t.Name
	$res = Invoke-ProcessCaptured -FilePath $GodotExe -Arguments "--headless --path `"$ProjectDir`" --script $relPath" -WorkingDirectory $ProjectDir
	$viol = Find-LogViolations -TestName $t.Name -CombinedText ($res.StdOut + "`n" + $res.StdErr)
	if ($res.ExitCode -ne 0 -or $viol.Count -gt 0) {
		Write-Host "FAIL $($t.Name) (exit=$($res.ExitCode), violations=$($viol.Count))" -ForegroundColor Red
		foreach ($v in $viol) { Write-Host "  $v" -ForegroundColor Red }
		if ($res.ExitCode -ne 0) {
			$tail = ($res.StdOut -split "`r?`n" | Select-Object -Last 8) -join "`n"
			Write-Host $tail
			if ($res.StdErr) { Write-Host $res.StdErr -ForegroundColor DarkRed }
		}
		$failedCount++
	} else {
		$passedTests++
		Write-Host "PASS $($t.Name)" -ForegroundColor Green
	}
}
Write-Host "Unit tests: $passedTests / $($tests.Count) passed"

# Stage 3: 3-origin autoplay
if (-not $SkipAutoplay) {
	Write-Host "`n[Stage 3] 3-Origin Autoplay" -ForegroundColor Yellow
	$expectedNodes = 5
	$campaignPath = Join-Path $ProjectDir "data\campaign.json"
	if (Test-Path $campaignPath) {
		try {
			$campaignObj = Get-Content -Path $campaignPath -Raw -Encoding UTF8 | ConvertFrom-Json
			if ($null -ne $campaignObj.nodes -and $campaignObj.nodes.Count -gt 0) {
				$expectedNodes = [int]$campaignObj.nodes.Count
			}
		} catch {
			$expectedNodes = 5
		}
	}
	$origins = @("iron_veteran", "verdant_ranger", "arcane_scholar")
	$autoResults = @()
	if ($ParallelAutoplay) {
		$running = @()
		foreach ($o in $origins) {
			$psi = New-Object System.Diagnostics.ProcessStartInfo
			$psi.FileName = $GodotExe
			$psi.Arguments = "--headless --path `"$ProjectDir`" --script tests/autoplay.gd -- --origin=$o"
			$psi.WorkingDirectory = $ProjectDir
			$psi.UseShellExecute = $false
			$psi.RedirectStandardOutput = $true
			$psi.RedirectStandardError = $true
			$psi.CreateNoWindow = $true
			$psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
			$psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
			$p = New-Object System.Diagnostics.Process
			$p.StartInfo = $psi
			$null = $p.Start()
			$running += @{
				Origin = $o
				Proc = $p
				OutTask = $p.StandardOutput.ReadToEndAsync()
				ErrTask = $p.StandardError.ReadToEndAsync()
			}
		}
		foreach ($item in $running) {
			$item.Proc.WaitForExit()
			[System.Threading.Tasks.Task]::WaitAll(@($item.OutTask, $item.ErrTask))
			$autoResults += @{
				Origin = $item.Origin
				ExitCode = $item.Proc.ExitCode
				StdOut = $item.OutTask.Result
				StdErr = $item.ErrTask.Result
			}
		}
	} else {
		foreach ($o in $origins) {
			$r = Invoke-ProcessCaptured -FilePath $GodotExe -Arguments "--headless --path `"$ProjectDir`" --script tests/autoplay.gd -- --origin=$o" -WorkingDirectory $ProjectDir
			$autoResults += @{
				Origin = $o
				ExitCode = $r.ExitCode
				StdOut = $r.StdOut
				StdErr = $r.StdErr
			}
		}
	}

	foreach ($ar in $autoResults) {
		$viol = Find-LogViolations -TestName "autoplay.gd:$($ar.Origin)" -CombinedText ($ar.StdOut + "`n" + $ar.StdErr)
		$nodeLines = @()
		$wins = 0
		$endlessWave = 0
		foreach ($line in ($ar.StdOut -split "`r?`n")) {
			if ($line -match "node\s+(\d+).*winner=(\d+).*base=\[(\d+),\s*(\d+)\]") {
				$n = $Matches[1]; $w = [int]$Matches[2]; $hp = $Matches[3]
				if ($w -eq 0) { $wins++ }
				$nodeLines += "N${n}:${hp}(w=$w)"
			} elseif ($line -match "endless:.*waves=(\d+)") {
				$endlessWave = [int]$Matches[1]
			}
		}
		if ($ar.ExitCode -ne 0 -or $viol.Count -gt 0 -or $wins -lt $expectedNodes -or $endlessWave -lt 10) {
			Write-Host "FAIL autoplay [$($ar.Origin)] exit=$($ar.ExitCode) wins=$wins/$expectedNodes endless=$endlessWave [$($nodeLines -join ', ')]" -ForegroundColor Red
			foreach ($v in $viol) { Write-Host "  $v" -ForegroundColor Red }
			if ($ar.ExitCode -ne 0 -or $wins -lt $expectedNodes) {
				Write-Host (($ar.StdOut -split "`r?`n" | Select-Object -Last 20) -join "`n")
			}
			$failedCount++
		} elseif ($endlessWave -gt $EndlessWarnThreshold) {
			$warnCount++
			Write-Host "WARN autoplay [$($ar.Origin)] endless=$endlessWave exceeds inflation threshold ($EndlessWarnThreshold) [$($nodeLines -join ', ')]" -ForegroundColor Yellow
			if ($FailOnEndlessWarn) {
				$failedCount++
			}
		} else {
			Write-Host "PASS autoplay [$($ar.Origin)] wins=$wins/$expectedNodes endless=$endlessWave [$($nodeLines -join ', ')]" -ForegroundColor Green
		}
	}
}

# Stage 4: Exported executable smoke test
if ($WithExportSmoke) {
	Write-Host "`n[Stage 4] Export smoke test" -ForegroundColor Yellow
	$exe = if ($ExportExePath -ne "") { $ExportExePath } else { Join-Path $ProjectDir "SimpleGame.exe" }
	if (-not (Test-Path $exe)) {
		Write-Host "FAIL export exe not found: $exe" -ForegroundColor Red
		$failedCount++
	} else {
		$smokeDir = Join-Path ([System.IO.Path]::GetTempPath()) ("SimpleGame_smoke_" + [guid]::NewGuid().ToString("N"))
		New-Item -ItemType Directory -Force -Path $smokeDir | Out-Null
		try {
			$smokeExe = Join-Path $smokeDir "SimpleGame.exe"
			Copy-Item -Path $exe -Destination $smokeExe -Force
			$p1 = Start-Process -FilePath $smokeExe -ArgumentList "--headless","--quit-after","180" -WorkingDirectory $smokeDir -Wait -PassThru
			$p2 = Start-Process -FilePath $smokeExe -ArgumentList "--headless","--map-editor","--quit-after","60" -WorkingDirectory $smokeDir -Wait -PassThru
			if ($p1.ExitCode -ne 0 -or $p2.ExitCode -ne 0) {
				Write-Host "FAIL export smoke (main=$($p1.ExitCode), editor=$($p2.ExitCode))" -ForegroundColor Red
				$failedCount++
			} else {
				Write-Host "PASS export smoke (main=0, editor=0)" -ForegroundColor Green
			}
		} finally {
			Remove-Item -Path $smokeDir -Recurse -Force -ErrorAction SilentlyContinue
		}
	}
}

$swTotal.Stop()
Write-Host "`n=== QA Gate Done in $([math]::Round($swTotal.Elapsed.TotalSeconds, 1))s | Failures=$failedCount | Warnings=$warnCount ===" -ForegroundColor $(if ($failedCount -eq 0) { if ($warnCount -gt 0) { "Yellow" } else { "Green" } } else { "Red" })
if ($failedCount -gt 0) { exit 1 }
exit 0
