param([string]$CandidateRoot = $PSScriptRoot)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $CandidateRoot).Path

foreach ($line in Get-Content -LiteralPath (Join-Path $root 'SHA256SUMS.txt')) {
    if ($line -notmatch '^([a-f0-9]{64})  ([A-Za-z0-9._/+\-]+)$' -or
        $Matches[2].StartsWith('/') -or ($Matches[2].Split('/') -contains '..')) {
        throw 'Invalid candidate checksum manifest'
    }
    $expected = $Matches[1]
    $relative = $Matches[2]
    $hash = Get-FileHash -LiteralPath (Join-Path $root $relative) -Algorithm SHA256
    if ($hash.Hash.ToLowerInvariant() -ne $expected) {
        throw "Checksum mismatch for $relative"
    }
}

$out = Join-Path ([System.IO.Path]::GetTempPath()) ('htm-n01c-' + [Guid]::NewGuid().ToString('n'))
New-Item -ItemType Directory -Path $out | Out-Null
$wanted = '862b508dbc5c7dbf1580236db902719549d81d22fa017e72ee7462fa8cdeb4bb'
$fixture = Join-Path $root 'workloads/bench-02.json'
$cli = Join-Path $root 'civ-science.exe'
$bench = & $cli --bench BENCH-02 --settlements 6 --quarters 2000 --worlds 1 --threads 1 --workload $fixture
if ($LASTEXITCODE -ne 0) { throw 'Native CLI could not run the benchmark' }
$bench | Set-Content -LiteralPath (Join-Path $out 'cli.json') -Encoding utf8
$measurement = $bench | ConvertFrom-Json
if ($measurement.final_snapshot_hashes[0] -ne $wanted -or $measurement.peak_rss_bytes -le 0 -or
    $measurement.max_ledger_errors[0][0] -ne 0 -or $measurement.max_ledger_errors[0][1] -ne 0) {
    throw 'Native CLI differs from the reference benchmark'
}

$capture = Join-Path $out 'godot.json'
$godot = Join-Path $root 'Humanity-N01C.exe'
$arguments = '--headless -- --capture "' + $capture + '"'
$process = Start-Process -FilePath $godot -WorkingDirectory $root -ArgumentList $arguments -PassThru
if (-not $process.WaitForExit(60000)) {
    $process.Kill()
    throw 'Godot did not return a scientific result within 60 seconds'
}
if ($process.ExitCode -ne 0) { throw "Godot failed with exit code $($process.ExitCode)" }
$result = Get-Content -LiteralPath $capture -Raw | ConvertFrom-Json
if ($result.tick -ne 2000 -or $result.population -ne 2757 -or $result.hash -ne $wanted -or
    $result.ledger.pop_err -ne 0 -or $result.ledger.grain_err_g -ne 0) {
    throw 'Godot extension differs from the reference benchmark'
}

[pscustomobject]@{
    os = [System.Environment]::OSVersion.VersionString
    process_architecture = $env:PROCESSOR_ARCHITECTURE
    result_dir = $out
    science_sha256 = (Get-FileHash -LiteralPath $cli).Hash.ToLowerInvariant()
    godot_sha256 = (Get-FileHash -LiteralPath $godot).Hash.ToLowerInvariant()
    h_snapshot = $wanted
} | ConvertTo-Json | Tee-Object -FilePath (Join-Path $out 'receipt.json')
