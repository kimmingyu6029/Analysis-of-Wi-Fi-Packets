$ErrorActionPreference = 'Stop'

$tshark = 'C:\Program Files\Wireshark\tshark.exe'
$capture = Join-Path $PSScriptRoot 'traffic_experiment.pcapng'
$measurements = Import-Csv (Join-Path $PSScriptRoot 'traffic_measurements.csv')

$streamLines = & $tshark -r $capture -Y 'tls.handshake.extensions_server_name == "speed.cloudflare.com"' -T fields -e tcp.stream
$targetStreams = [System.Collections.Generic.HashSet[int]]::new()
foreach ($line in $streamLines) {
    if ($line -match '^\d+$') { [void]$targetStreams.Add([int]$line) }
}

$packetLines = & $tshark -r $capture -Y 'tcp' -T fields -E 'separator=|' -E 'occurrence=f' `
    -e frame.time_epoch -e tcp.stream -e frame.len -e tcp.analysis.retransmission -e tcp.analysis.fast_retransmission -e tcp.analysis.ack_rtt

$packets = foreach ($line in $packetLines) {
    $fields = $line -split '\|', 6
    if ($fields.Count -ge 3 -and $fields[1] -match '^\d+$' -and $targetStreams.Contains([int]$fields[1])) {
        [pscustomobject]@{
            epoch = [double]::Parse($fields[0], [Globalization.CultureInfo]::InvariantCulture)
            stream = [int]$fields[1]
            bytes = [int]$fields[2]
            retransmission = (-not [string]::IsNullOrWhiteSpace($fields[3])) -or (-not [string]::IsNullOrWhiteSpace($fields[4]))
            ack_rtt = if ([string]::IsNullOrWhiteSpace($fields[5])) { $null } else { [double]::Parse($fields[5], [Globalization.CultureInfo]::InvariantCulture) }
        }
    }
}

$enriched = foreach ($measurement in $measurements) {
    $end = [DateTimeOffset]::Parse($measurement.measured_at).ToUnixTimeMilliseconds() / 1000.0
    $start = $end - [double]$measurement.duration_seconds - 0.10
    $finish = $end + 0.10
    $selected = @($packets | Where-Object { $_.epoch -ge $start -and $_.epoch -le $finish })
    $rttValues = @($selected | Where-Object { $null -ne $_.ack_rtt } | ForEach-Object ack_rtt)
    $packetBytes = ($selected | Measure-Object bytes -Sum).Sum
    $retransmissions = @($selected | Where-Object retransmission).Count

    [pscustomobject]@{
        activity = $measurement.activity
        trial = [int]$measurement.trial
        measured_at = $measurement.measured_at
        duration_seconds = [double]$measurement.duration_seconds
        application_bytes = [long]$measurement.application_bytes
        packet_bytes = [long]$packetBytes
        average_mbps = [double]$measurement.average_mbps
        packet_count = $selected.Count
        average_packet_bytes = if ($selected.Count) { [math]::Round($packetBytes / $selected.Count, 2) } else { 0 }
        tcp_retransmissions = $retransmissions
        retransmission_rate_percent = if ($selected.Count) { [math]::Round(100 * $retransmissions / $selected.Count, 4) } else { 0 }
        mean_tcp_ack_rtt_ms = if ($rttValues.Count) { [math]::Round(1000 * ($rttValues | Measure-Object -Average).Average, 3) } else { '' }
        tcp_stream_count = @($selected.stream | Sort-Object -Unique).Count
    }
}

$enriched | Export-Csv (Join-Path $PSScriptRoot 'traffic_packet_measurements.csv') -NoTypeInformation -Encoding utf8

$summary = $enriched | Group-Object activity | ForEach-Object {
    $group = $_.Group
    [pscustomobject]@{
        activity = $_.Name
        trials = $group.Count
        mean_mbps = [math]::Round(($group.average_mbps | Measure-Object -Average).Average, 4)
        mean_packet_count = [math]::Round(($group.packet_count | Measure-Object -Average).Average, 2)
        mean_packet_bytes = [math]::Round(($group.packet_bytes | Measure-Object -Average).Average, 2)
        mean_packet_size_bytes = [math]::Round(($group.average_packet_bytes | Measure-Object -Average).Average, 2)
        total_retransmissions = ($group.tcp_retransmissions | Measure-Object -Sum).Sum
        mean_retransmission_rate_percent = [math]::Round(($group.retransmission_rate_percent | Measure-Object -Average).Average, 4)
        mean_tcp_ack_rtt_ms = [math]::Round((@($group.mean_tcp_ack_rtt_ms | Where-Object { $_ -ne '' }) | Measure-Object -Average).Average, 3)
    }
}
$summary | Export-Csv (Join-Path $PSScriptRoot 'traffic_packet_summary.csv') -NoTypeInformation -Encoding utf8

$enriched | Format-Table activity,trial,packet_count,packet_bytes,average_packet_bytes,tcp_retransmissions,retransmission_rate_percent,mean_tcp_ack_rtt_ms -AutoSize
Write-Host "Target TLS streams: $($targetStreams.Count)"
