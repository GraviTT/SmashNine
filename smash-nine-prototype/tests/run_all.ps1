# Runs every headless test and a bot-only match soak, and fails on any engine error.
# Usage (from smash-nine-prototype/):  powershell -ExecutionPolicy Bypass -File tests/run_all.ps1 [-SoakSeconds 480] [-SoakRuns 1] [-SkipSoak]
# Set $env:GODOT_BIN to override the Godot console executable.
param(
	[int]$SoakSeconds = 480,
	[int]$SoakRuns = 1,
	[switch]$SkipSoak
)

$ErrorActionPreference = "Stop"
$godot = $env:GODOT_BIN
if (-not $godot) {
	$godot = Join-Path $env:USERPROFILE "Downloads\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64_console.exe"
}
if (-not (Test-Path $godot)) {
	Write-Output "Godot console executable not found: $godot (set GODOT_BIN)"
	exit 2
}
$project = Split-Path -Parent $PSScriptRoot
# The translation tables (assets/i18n/*.translation) come from an import and are not tracked;
# a fresh checkout has none, so import once before the tests read them.
$needsImport = @(@("strings.en.translation", "strings.ko.translation", "story.en.translation", "story.ko.translation") | Where-Object { -not (Test-Path (Join-Path $project "assets/i18n/$_")) }).Count -gt 0
$tests = @("test_character_architecture", "test_frey_sprite", "test_luna_prototype", "test_nova_kit", "test_rio_kit", "test_xion_kit", "test_ultimates", "test_match_rules", "test_hazards", "test_realm_gimmicks", "test_soul_crystals", "test_art", "test_sprite_frames", "test_offscreen_markers", "test_relocation_active", "test_bot_panel", "test_skill_bar", "test_bot_brain", "test_talisman_burst", "test_flash_art", "test_ultimate_armor", "test_sprite_pose", "test_motion_speeds", "test_game_speed", "test_frey_kit", "test_luna_kit", "test_skill_fx_art", "test_effect_layout", "test_defeat_motion", "test_realm_monsters", "test_monster_ecology", "test_monster_options", "test_moves_sheet", "test_hit_sparks", "test_hud_frames", "test_frontend_flow", "test_language", "test_font_coverage", "test_story_data", "test_story_flow", "test_story_late_flow", "test_story_presentation", "test_restart", "test_bugfix_review", "visual_preview")
$tests += @("test_story_rewards", "test_story_exit_reload", "test_story_text_fit", "test_story_atomic_reload")
$tests += @("test_fighter_motion", "test_monster_motion", "test_victory_screens")
$tests += @("test_audio")
$tests += @("test_projectile_art")
$tests += @("test_story_faces")
$tests += @("test_motion_fx")
$tests += @("test_import_modes")
$tests += @("test_hud_layout", "test_menu_text", "test_backdrop_edges")
$tests += @("test_bot_kits")
$tests += @("test_yuki_objects", "test_hittable_bodies")
$tests += @("test_soul_cards")
$tests += @("test_practice_mode")
$tests += @("test_freed_targets")
$tests += @("test_gamepad")
$tests += @("test_fighter_names")
$tests += @("test_phase15_state_integrity", "test_phase15_combat_input")
$tests += @("test_phase15_rng_perf", "test_phase15_systems_polish")
$failed = @()
$missing = 0
$executed = 0
$passed = 0
$total = $tests.Count
if (-not $SkipSoak) { $total += $SoakRuns }
$certificateNoise = 0

function Invoke-Godot([string[]]$GodotArgs) {
	$psi = New-Object System.Diagnostics.ProcessStartInfo
	$psi.FileName = $godot
	# Finish the real scene start-up before test_audio opens a second engine.
	# Pass its raw output just to this test. The same assertions run in both modes.
	if ($GodotArgs -contains "tests/test_audio.gd") {
		$startup = Invoke-Godot @("--headless", "--path", ".", "-s", "tests/audio_startup_probe.gd", "res://scenes/Main.tscn")
		if ($startup.Code -ne 0 -or (Get-EngineErrors $startup.Output).Count -gt 0) { return $startup }
		$psi.EnvironmentVariables["SMASH_NINE_AUDIO_STARTUP_LOG"] = $startup.Output
	}
	$psi.Arguments = ($GodotArgs | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
	$psi.WorkingDirectory = $project
	$psi.RedirectStandardOutput = $true
	$psi.RedirectStandardError = $true
	$psi.UseShellExecute = $false
	$process = [System.Diagnostics.Process]::Start($psi)
	$stdoutTask = $process.StandardOutput.ReadToEndAsync()
	$stderr = $process.StandardError.ReadToEnd()
	$process.WaitForExit()
	$output = $stdoutTask.Result + "`n" + $stderr
	if ($GodotArgs -contains "tests/test_audio.gd") { $output = $startup.Output + "`n" + $output }
	if ($env:GODOT_TEST_LOG_DIR) {
		New-Item -ItemType Directory -Force -Path $env:GODOT_TEST_LOG_DIR | Out-Null
		$stem = ($GodotArgs | Where-Object { $_ -match '\.gd$' } | Select-Object -First 1)
		$stem = [IO.Path]::GetFileNameWithoutExtension($stem)
		if (-not $stem) { $stem = "import" }
		[IO.File]::WriteAllText((Join-Path $env:GODOT_TEST_LOG_DIR "$stem.log"), $output)
	}
	return @{ Code = $process.ExitCode; Output = $output }
}

function Get-EngineErrors([string]$Text) {
	return @($Text -split "`n" | Where-Object { $_ -match '^\s*(SCRIPT ERROR|ERROR|Parse Error)' -and $_.Trim() -ne 'ERROR: Failed to read the root certificate store.' })
}

function Test-SoakFinished([string]$Summary) {
	if ($Summary -notmatch '^SOAK_RESULT\s+(.+)$') { return $false }
	try { $data = $Matches[1] | ConvertFrom-Json -ErrorAction Stop }
	catch { return $false }
	if ($data.match_over -isnot [bool] -or -not $data.match_over -or $data.PSObject.Properties.Name -notcontains "winner") { return $false }
	# soak_match serializes a null winner as an empty name. Only a simultaneous KO is a draw.
	if ($null -eq $data.winner -or ($data.winner -is [string] -and $data.winner -ceq "")) { return $data.reason -ceq "double KO" }
	return $data.winner -is [string] -and -not [string]::IsNullOrWhiteSpace($data.winner) -and $data.reason -cne "double KO"
}

if ($needsImport) {
	# Godot loads the translation list before it imports the CSVs, so this first import
	# reports the tables it is about to create as missing. That output is not a test
	# result: check the generated tables instead (project.godot is never rewritten).
	# Invoke-Godot reads stderr itself; a plain `& $godot ... *> $null` turns that stderr
	# into a terminating NativeCommandError under $ErrorActionPreference = "Stop".
	$null = Invoke-Godot @("--headless", "--path", $project, "--import")
	$stillMissing = @(@("strings.en.translation", "strings.ko.translation", "story.en.translation", "story.ko.translation") | Where-Object { -not (Test-Path (Join-Path $project "assets/i18n/$_")) })
	if ($stillMissing.Count -gt 0) {
		Write-Output "FAIL translation import (missing: $($stillMissing -join ', '))"
		exit 1
	}
	Write-Output "PASS translation import (strings + story)"
}

foreach ($test in $tests) {
	if (-not (Test-Path -LiteralPath (Join-Path $project "tests\$test.gd") -PathType Leaf)) {
		$missing++
		$failed += $test
		Write-Output "MISSING / FAIL tests/$test.gd"
		continue
	}
	$executed++
	$result = Invoke-Godot @("--headless", "--path", ".", "-s", "tests/$test.gd")
	$errors = Get-EngineErrors $result.Output
	$certificateNoise += @($result.Output -split "`n" | Where-Object { $_.Trim() -eq "ERROR: Failed to read the root certificate store." }).Count
	if ($result.Code -ne 0 -or $errors.Count -gt 0) {
		$failed += $test
		Write-Output "FAIL $test (exit $($result.Code))"
		$result.Output -split "`n" | Select-Object -Last 25 | ForEach-Object { Write-Output "    $_" }
	} else {
		$passed++
		$last = ($result.Output -split "`n" | Where-Object { $_.Trim() -ne "" -and $_ -notmatch '^Godot Engine|^\s*at: get_system_ca_certificates' -and $_.Trim() -ne 'ERROR: Failed to read the root certificate store.' } | Select-Object -Last 1)
		Write-Output "PASS $test  $last"
	}
}

if (-not $SkipSoak) {
	for ($run = 1; $run -le $SoakRuns; $run++) {
		$seed = 1000 + $run
		if (-not (Test-Path -LiteralPath (Join-Path $project "tests\soak_match.gd") -PathType Leaf)) {
			$missing++
			$failed += "soak#$run"
			Write-Output "MISSING / FAIL tests/soak_match.gd (run $run)"
			continue
		}
		$executed++
		$result = Invoke-Godot @("--headless", "--path", ".", "--fixed-fps", "60", "-s", "tests/soak_match.gd", "--", "--seconds=$SoakSeconds", "--seed=$seed")
		$certificateNoise += @($result.Output -split "`n" | Where-Object { $_.Trim() -eq "ERROR: Failed to read the root certificate store." }).Count
		$errors = Get-EngineErrors $result.Output
		$summary = ($result.Output -split "`n" | Where-Object { $_ -match '^SOAK_RESULT' } | Select-Object -Last 1)
		$finished = Test-SoakFinished $summary
		if ($result.Code -ne 0 -or $errors.Count -gt 0 -or -not $finished) {
			$failed += "soak#$run"
			Write-Output "FAIL soak run $run seed $seed (exit $($result.Code), $($errors.Count) engine errors)"
			$errors | Select-Object -First 10 | ForEach-Object { Write-Output "    $_" }
		} else {
			$passed++
			Write-Output "PASS soak run $run seed $seed  $summary"
		}
	}
}

# Missing entries count as failures, not executions. Each requested soak counts once.
Write-Output "Total: $total / Executed: $executed / Passed: $passed / Failed: $($failed.Count) / Missing: $missing"
if ($failed.Count -gt 0) {
	Write-Output "FAILED: $($failed -join ', ')"
	exit 1
}
if ($certificateNoise -gt 0) { Write-Output "NOTE: ignored $certificateNoise known sandbox certificate-store errors; every other engine error still fails." }
Write-Output "ALL PASSED"
exit 0
