param([int]$TimeoutSeconds = 180, [switch]$SidebarStress)
$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$engine = Join-Path $projectRoot 'Godot_v4.7.2-stable_win64_console.exe'
$results = Join-Path $projectRoot '.test-results'
New-Item -ItemType Directory -Force -Path $results | Out-Null
$suites = @(
    @{ Scene = 'dev_smoke_test'; Marker = 'SMOKE TEST OK' },
    @{ Scene = 'dev_regression_test'; Marker = 'REGRESSION TEST OK' }
)
if ($SidebarStress) {
    $suites = @(@{ Scene = 'sidebar_stress_test'; Marker = 'SIDEBAR STRESS OK' })
}
foreach ($suite in $suites) {
    $log = Join-Path $results ($suite.Scene + '.log')
    $arguments = @('--headless', '--path', ('"' + $projectRoot + '"'), '--scene', ('res://scenes/' + $suite.Scene + '.tscn'), '--log-file', ('"' + $log + '"'), '--', '--test-run')
    $process = Start-Process -FilePath $engine -ArgumentList $arguments -WindowStyle Hidden -PassThru
    if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
        Stop-Process -Id $process.Id -Force
        throw "Délai dépassé : $($suite.Scene). Voir $log"
    }
    $process.Refresh()
    $output = Get-Content -LiteralPath $log -Raw
    # L'unique erreur injectée volontairement vérifie le signal d'échec.
    $unexpected = $output -replace '(?ms)^EXPECTED_SAVE_FAILURE_BEGIN\r?\nERROR: SaveManager:.*?^EXPECTED_SAVE_FAILURE_END\r?\n', ''
    # En headless Windows, Godot signale parfois l'absence d'accès au magasin
    # de certificats système ; cela n'affecte pas ces tests locaux sans réseau.
    $unexpected = $unexpected -replace '(?m)^ERROR: Failed to read the root certificate store\.\r?\n\s+at: get_system_ca_certificates \(platform/windows/os_windows\.cpp:\d+\)\r?\n?', ''
    if ($process.ExitCode -ne 0 -or -not $output.Contains($suite.Marker) -or $unexpected -match '(?m)^(SCRIPT ERROR:|ERROR:|FAIL:)') {
        Write-Output $output
        throw "Échec : $($suite.Scene), code $($process.ExitCode). Voir $log"
    }
    Write-Output ($output -split "`n" | Where-Object { $_ -match 'TEST OK|SIDEBAR STRESS' })
}
Write-Output 'Toutes les suites ont réussi. Sauvegardes isolées sous .test-results.'
