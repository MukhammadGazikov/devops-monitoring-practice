$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
Set-Location $PSScriptRoot

$cfg=(Resolve-Path 'prometheus').Path
$image='prom/prometheus:v2.53.0'
$compose=@('compose','-f','docker-compose.monitoring.yml')
docker @compose config -q
docker run --rm --entrypoint /bin/promtool --mount "type=bind,source=$cfg,target=/etc/prometheus,readonly" $image check config /etc/prometheus/prometheus.yml
docker run --rm --entrypoint /bin/promtool --mount "type=bind,source=$cfg,target=/etc/prometheus,readonly" $image check rules /etc/prometheus/alerts/availability.yml

if ($env:P6_CONFIG_DIR) {
    # Other workflows reuse the runner checkout, so keep active mounts outside it.
    $runtime = (New-Item -ItemType Directory -Force $env:P6_CONFIG_DIR).FullName
    foreach ($path in 'docker-compose.monitoring.yml','prometheus','grafana','dashboards') {
        Copy-Item -LiteralPath $path -Destination $runtime -Force -Recurse
    }
    $compose=@('compose','-f',(Join-Path $runtime 'docker-compose.monitoring.yml'))
}
docker @compose up -d --remove-orphans

$header=@{Authorization='Basic '+[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("admin:$($env:GRAFANA_PASSWORD)"))}
$containerQuery = [Uri]::EscapeDataString('count by(name) (container_last_seen{name!=""})')
$expectedContainers = 'app','app-db','practice4-mattermost-mattermost-1','practice4-mattermost-postgres-1'
for ($i=0; $i -lt 80; $i++) {
    try {
        $targets=(Invoke-RestMethod 'http://127.0.0.1:9090/api/v1/targets' -TimeoutSec 3).data.activeTargets
        $grafana=Invoke-RestMethod 'http://127.0.0.1:3000/api/health' -TimeoutSec 3
        $dash=Invoke-RestMethod 'http://127.0.0.1:3000/api/search?type=dash-db' -Headers $header -TimeoutSec 3
        $pg=(Invoke-RestMethod 'http://127.0.0.1:9090/api/v1/query?query=pg_up' -TimeoutSec 3).data.result
        $containers=(Invoke-RestMethod "http://127.0.0.1:9090/api/v1/query?query=$containerQuery" -TimeoutSec 3).data.result.metric.name
        $missingContainers = @($expectedContainers | Where-Object { $_ -notin $containers })
        if ($targets.Count -eq 4 -and @($targets | Where-Object health -ne up).Count -eq 0 -and
            $grafana.database -eq 'ok' -and $dash.Count -ge 3 -and $missingContainers.Count -eq 0 -and
            @($pg | Where-Object {$_.value[1] -eq '1'}).Count -ge 1) {
            $targets | ForEach-Object { Write-Host "$($_.labels.job): $($_.health)" }
            Write-Host "Grafana healthy, $($dash.Count) dashboards, pg_up=1."
            Write-Host "cAdvisor monitored containers: $($expectedContainers -join ', ')."
            return
        }
    } catch { }
    Start-Sleep -Seconds 3
}
throw 'The stack did not reach four healthy scrape targets, three dashboards, healthy PostgreSQL and metrics for both applications.'
