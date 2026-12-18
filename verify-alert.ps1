$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$true
$api='http://127.0.0.1:8065/api/v4'
$login=Invoke-WebRequest "$api/users/login" -Method Post -ContentType 'application/json' -Body (@{
    login_id='devops-admin';password=$env:MM_ADMIN_PASSWORD
} | ConvertTo-Json)
$headers=@{Authorization="Bearer $(@($login.Headers['Token'])[0])"}
$channel=Invoke-RestMethod "$api/teams/name/devops/channels/name/migration" -Headers $headers

function Wait-Post($pattern, $after) {
    for ($i=0; $i -lt 24; $i++) {
        $result=Invoke-RestMethod "$api/channels/$($channel.id)/posts?per_page=30" -Headers $headers -TimeoutSec 5
        $post=$result.posts.PSObject.Properties.Value | Where-Object {
            $_.create_at -ge $after -and ($_ | ConvertTo-Json -Depth 9 -Compress) -match $pattern
        } | Select-Object -First 1
        if ($post) { return $post }
        Start-Sleep -Seconds 5
    }
    throw "No matching Mattermost notification within two minutes: $pattern"
}

$container=docker inspect app-db --format '{{index .Config.Labels "com.docker.compose.project"}}'
if ($container -ne 'practice6') { throw 'Refusing to stop a database outside the practice6 Compose project.' }
$grafanaHeaders=@{Authorization='Basic '+[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("admin:$($env:GRAFANA_PASSWORD)"))}
$testDefinition=@{
    receivers=@(@{
        name='Mattermost'
        grafana_managed_receiver_configs=@(@{
            uid='practice6-mm'; name='Mattermost'; type='slack'; disableResolveMessage=$false
            settings=@{url=$env:MATTERMOST_WEBHOOK_URL; recipient='migration'}
        })
    })
}
$testStarted=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
$test=Invoke-WebRequest 'http://127.0.0.1:3000/api/alertmanager/grafana/config/api/v1/receivers/test' `
    -Method Post -Headers $grafanaHeaders -ContentType 'application/json' `
    -Body ($testDefinition | ConvertTo-Json -Depth 8) -SkipHttpErrorCheck -TimeoutSec 30
if ($test.StatusCode -ne 200) { throw "Grafana contact-point test returned HTTP $($test.StatusCode)." }
$testResult=$test.Content | ConvertFrom-Json
if ($testResult.receivers[0].grafana_managed_receiver_configs[0].status -ne 'ok') {
    throw 'Grafana could not send the test notification.'
}
[void](Wait-Post 'TestAlert' $testStarted)
Write-Host 'Grafana test notification received in Mattermost.'

$start=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
docker stop app-db | Out-Null
try {
    $alert=Wait-Post '(?=.*FIRING)(?=.*Practice 2 PostgreSQL unavailable)' $start
    $elapsed=[Math]::Round(($alert.create_at-$start)/1000,1)
    Write-Host "Grafana firing notification delivered by Mattermost after ${elapsed}s."
} finally {
    $restart=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    docker start app-db | Out-Null
}
$resolved=Wait-Post '(?=.*RESOLVED)(?=.*Practice 2 PostgreSQL unavailable)' $restart
$elapsed=[Math]::Round(($resolved.create_at-$restart)/1000,1)
Write-Host "Grafana resolved notification delivered by Mattermost after ${elapsed}s."
