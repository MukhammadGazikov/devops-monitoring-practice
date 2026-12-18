$ErrorActionPreference = 'Stop'
$api='http://127.0.0.1:8065/api/v4'
if (!$env:MM_ADMIN_PASSWORD) { throw 'Mattermost secret is required.' }
$login=Invoke-WebRequest "$api/users/login" -Method Post -ContentType 'application/json' -Body (@{
    login_id='devops-admin';password=$env:MM_ADMIN_PASSWORD
} | ConvertTo-Json)
$headers=@{Authorization="Bearer $(@($login.Headers['Token'])[0])"}
$channel=Invoke-RestMethod "$api/teams/name/devops/channels/name/migration" -Headers $headers
$hook=(Invoke-RestMethod "$api/hooks/incoming?channel_id=$($channel.id)" -Headers $headers) |
    Where-Object display_name -eq 'Practice 6 Grafana' | Select-Object -First 1
if (!$hook) {
    $hook=Invoke-RestMethod "$api/hooks/incoming" -Headers $headers -Method Post -ContentType 'application/json' -Body (@{
        channel_id=$channel.id;display_name='Practice 6 Grafana';description='Local Docker monitoring alerts'
    } | ConvertTo-Json)
}
if (!$hook.id) { throw 'Mattermost did not return an incoming webhook.' }
return "http://mattermost:8065/hooks/$($hook.id)"
