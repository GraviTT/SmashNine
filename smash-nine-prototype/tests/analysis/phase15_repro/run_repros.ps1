param([switch]$Details)
# Four foreground Godot executions, no import, no files written by the runner.
$ErrorActionPreference = 'Stop'
$godot = 'C:/Users/TH/Downloads/Godot_v4.7-stable_win64.exe/Godot_v4.7-stable_win64_console.exe'
$project = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../..')).Path
$groups = [ordered]@{
    state_integrity = @('P0-1', 'P0-2a', 'P0-2b', 'P0-2c')
    combat_rules = @('P0-3a', 'P0-3b', 'P0-3c', 'P0-3d')
    input_economy = @('P0-4a', 'P0-4b', 'P0-5')
    match_systems = @('P0-6a', 'P0-6b', 'P1-mid', 'P1-16', 'P1-17', 'P1-18', 'P1-extra')
}
$totals = @{CONFIRMED=0; CONDITIONAL=0; NOT_REPRODUCED=0}
$data = @{}
$times = @()
$noise = 0
foreach ($group in $groups.Keys) {
    $script = "tests/analysis/phase15_repro/repro_$group.gd"
    if (-not (Test-Path -LiteralPath (Join-Path $project $script))) { throw "Missing $script" }
    $start = New-Object System.Diagnostics.ProcessStartInfo
    $start.FileName = $godot
    $start.WorkingDirectory = $project
    $start.Arguments = "--headless --path . --fixed-fps 60 -s $script"
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $proc = [System.Diagnostics.Process]::Start($start)
    try {
        $stdout = $proc.StandardOutput.ReadToEndAsync()
        $stderr = $proc.StandardError.ReadToEndAsync()
        $proc.WaitForExit()
        $clock.Stop()
        $rc = $proc.ExitCode
        $log = $stdout.Result + [Environment]::NewLine + $stderr.Result
    } finally {
        $proc.Dispose()
    }
    $times += ('{0:N2}' -f $clock.Elapsed.TotalSeconds)
    $lines = $log -split '\r?\n'
    if ($Details) { Write-Output $log }
    $cert = 'ERROR: Failed to read the root certificate store.'
    $noise += @($lines | Where-Object { $_.Trim() -eq $cert }).Count
    $errors = @($lines | Where-Object { $_ -match '^\s*(SCRIPT ERROR|ERROR|Parse Error)' -and $_.Trim() -ne $cert })
    $end = @($lines | Where-Object { $_ -match '^PHASE15_END ' })
    if ($rc -ne 0 -or $errors.Count -or $end.Count -ne 1 -or $log -notmatch 'Godot Engine v4\.7\.stable') {
        throw "$group failed (exit $rc) $log"
    }
    $summary = ($end[0] -replace '^PHASE15_END ', '') | ConvertFrom-Json
    $rows = @($lines | Where-Object { $_ -match '^PHASE15 ' })
    if ($rows.Count -ne $groups[$group].Count -or $summary.errors -ne 0) { throw "Incomplete $group" }
    foreach ($line in $rows) {
        $row = ($line -replace '^PHASE15 ', '') | ConvertFrom-Json
        $id = $row.id
        if ($id -notin $groups[$group] -or $data.ContainsKey($id) -or
            -not $totals.ContainsKey($row.verdict) -or $summary.cases.$id -ne $row.verdict) {
            throw "Invalid or duplicate observation $line"
        }
        $totals[$row.verdict]++
        $data[$id] = $row.observed
    }
}
# Keep the default stdout to fifteen lines. -Details also emits the machine-readable evidence.
"01  Godot 4.7 | 60 Hz | 4개 순차 실행 | {0}건" -f $data.Count
"02  CONFIRMED {0} | CONDITIONAL {1} | NOT_REPRODUCED {2}" -f $totals.CONFIRMED,$totals.CONDITIONAL,$totals.NOT_REPRODUCED
"03  A/B/C/D {0}초 | 실행 오류 0 | 별도 인증서 메시지 {1}건" -f ($times -join ' / '),$noise
$d = $data['P0-1']
"04  P0-1  허수아비 피해 {0} | 소울 {1} | 카드 {2} | KO {3} | 회복 {4}" -f $d.loss,$d.souls,$d.chosen,$d.score_delta,$d.heal
"05  P0-2a  구체에 잡힌 채 이동 후 링아웃 {0}회" -f $data['P0-2a'].respawns
$d = $data['P0-2b']
"06  P0-2b  이동 후 탄창 {0}발 | 추격자 {1:N2}배 | 다음 카드 뒤 {2:N2}배" -f $d.ammo_reload_roll[1][0],($d.speed_base_fast_140f[2]/$d.speed_base_fast_140f[0]),$d.post_card_ratio
"07  P0-2c  리오 I 이동 {0:N1}px | 시간 만료 피해 {1:N3}" -f $data['P0-2c'].I.travel,$data['P0-2c'].timeout.loss
"08  P0-3a/b  루나 변신 유지 {0} | 프레이 충격파 대조 {1}개, 광선 피격 {2}개" -f $data['P0-3a'].flags[0],$data['P0-3b'].control.waves,$data['P0-3b'].laser.waves
"09  P0-3c/d  시온 속도 {0:P2} | 두 번째 유키 피해 {1} | 덮어쓴 경직 {2:N3}초" -f $data['P0-3c'].xion.j.speed_ratio,$data['P0-3d'].A_then_B.hits.b,$data['P0-3d'].mark_pre_post[2]
"10  P0-4a/b  W 다음 틱 J {0} | 대각선 가드 {1} | K 예약 {2}초" -f $data['P0-4a'].one_later.type,$data['P0-4b'].diagonal.guard_result,$data['P0-4b'].K.buffer
"11  P0-5  링아웃 추가 소울 {0} | 방벽 KO {1} | 광선 한 타 {2:N3} → {3}" -f $data['P0-5'].early.souls,$data['P0-5'].shield.KO,$data['P0-5'].beam.raw,$data['P0-5'].beam.loss
"12  P0-6a/b  좌표 변화 {0:N3}px | 유키와 시작 {1}/5 | 시온 출전 {2}/5" -f $data['P0-6a'].distance,$data['P0-6b'].pairs,$data['P0-6b'].xion
"13  P1-mid/16  155초·185초 출구 {0}·{1}개 | 별 속도 {2}" -f $data['P1-mid'].'155'.total,$data['P1-mid'].'185'.total,$data['P1-16'].velocity
"14  P1-17/18  120초 수정 교체 {0} | 종료 직후 단계 {1}" -f $data['P1-17'].new_instance,$data['P1-18'].final
"15  P1-extra  공중 점프 {0} | 밀림 감소 {1:N2}% | 보스 상승 {2:N2}px" -f ($data['P1-extra'].jumps -join '→'),$data['P1-extra'].reduction_pct,$data['P1-extra'].rise
