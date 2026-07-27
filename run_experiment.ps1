$ErrorActionPreference = 'Stop'

$outputPath = Join-Path $PSScriptRoot 'traffic_measurements.csv'
$endpoint = 'https://speed.cloudflare.com/__down'
$results = [System.Collections.Generic.List[object]]::new()

function Invoke-Transfer {
    param(
        [string]$Url,
        [string[]]$ExtraArguments = @()
    )

    $format = '{"http_code":%{http_code},"bytes":%{size_download},"seconds":%{time_total},"speed_Bps":%{speed_download}}'
    $arguments = @('-L', '--fail', '--silent', '--show-error', '--output', 'NUL', '--write-out', $format)
    $arguments += $ExtraArguments
    $arguments += $Url
    $json = & curl.exe @arguments
    if ($LASTEXITCODE -ne 0) { throw "curl failed for $Url" }
    return ($json | ConvertFrom-Json)
}

function Add-Result {
    param([string]$Activity, [int]$Trial, [long]$Bytes, [double]$Seconds, [int]$Requests)

    $results.Add([pscustomobject]@{
        activity = $Activity
        trial = $Trial
        measured_at = (Get-Date).ToString('o')
        duration_seconds = [math]::Round($Seconds, 6)
        application_bytes = $Bytes
        average_mbps = [math]::Round(($Bytes * 8 / $Seconds / 1000000), 4)
        request_count = $Requests
        packet_count = ''
        tcp_retransmissions = ''
        retransmission_rate_percent = ''
    })
}

$schedule = @(
    @{ Activity = 'web_browsing_simulation'; Trial = 1 },
    @{ Activity = 'video_1080p_simulation'; Trial = 1 },
    @{ Activity = 'file_download'; Trial = 1 },
    @{ Activity = 'file_download'; Trial = 2 },
    @{ Activity = 'web_browsing_simulation'; Trial = 2 },
    @{ Activity = 'video_1080p_simulation'; Trial = 2 },
    @{ Activity = 'video_1080p_simulation'; Trial = 3 },
    @{ Activity = 'file_download'; Trial = 3 },
    @{ Activity = 'web_browsing_simulation'; Trial = 3 }
)

foreach ($item in $schedule) {
    $activity = $item.Activity
    $trial = $item.Trial
    Write-Host "Running $activity trial $trial..."

    if ($activity -eq 'web_browsing_simulation') {
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $totalBytes = 0L
        for ($request = 1; $request -le 10; $request++) {
            $nonce = [guid]::NewGuid().ToString('N')
            $measurement = Invoke-Transfer "$endpoint`?bytes=100000&r=$nonce"
            $totalBytes += [long]$measurement.bytes
            if ($request -lt 10) { Start-Sleep -Milliseconds 300 }
        }
        $watch.Stop()
        Add-Result $activity $trial $totalBytes $watch.Elapsed.TotalSeconds 10
    }
    elseif ($activity -eq 'video_1080p_simulation') {
        $nonce = [guid]::NewGuid().ToString('N')
        $measurement = Invoke-Transfer "$endpoint`?bytes=5000000&r=$nonce" @('--limit-rate', '625000')
        Add-Result $activity $trial ([long]$measurement.bytes) ([double]$measurement.seconds) 1
    }
    else {
        $nonce = [guid]::NewGuid().ToString('N')
        $measurement = Invoke-Transfer "$endpoint`?bytes=5000000&r=$nonce"
        Add-Result $activity $trial ([long]$measurement.bytes) ([double]$measurement.seconds) 1
    }

    Start-Sleep -Seconds 2
}

$results | Export-Csv -Path $outputPath -NoTypeInformation -Encoding utf8
$results | Format-Table activity, trial, duration_seconds, application_bytes, average_mbps, request_count -AutoSize
Write-Host "Saved: $outputPath"
