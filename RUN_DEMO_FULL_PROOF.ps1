$ErrorActionPreference = "Continue"
Set-Location "C:\Users\EMMANUEL\DOWNLOADS\ICTU20233726-TAMBI_EMMANUEL_TAMBI-helep"

function Section($name) {
  Write-Host ""
  Write-Host "================ $name ================" -ForegroundColor Cyan
}

function Start-PF($svc, $local, $remote) {
  $job = Start-Job -ScriptBlock { param($s,$l,$r) kubectl port-forward -n helep "svc/$s" "$($l):$($r)" } -ArgumentList $svc,$local,$remote
  Start-Sleep -Seconds 4
  return $job
}

function Stop-PF($job) {
  if ($null -ne $job) {
    Stop-Job $job -ErrorAction SilentlyContinue | Out-Null
    Remove-Job $job -Force -ErrorAction SilentlyContinue | Out-Null
  }
}

Section "8. Kubernetes resources, PV and PVC"
kubectl get all -n helep
kubectl get pv,pvc -n helep
kubectl get kafka,kafkanodepool,kafkatopic -n helep
helm list -n helep

Section "9. Trigger full SOS via curl.exe and tail notification-service logs"
$logJob = Start-Job -ScriptBlock { kubectl logs -n helep deployment/notification-service -f --tail=20 }
Start-Sleep -Seconds 2
$userPf = Start-PF user-service 18001 8001
$phone = "+237600" + (Get-Random -Minimum 300000 -Maximum 999999)
$signupBody = "{`"phone`":`"$phone`",`"password`":`"hunter22`",`"role`":`"citizen`"}"
Write-Host "Signup body: $signupBody"
$signupRaw = curl.exe -s -X POST http://localhost:18001/signup -H "Content-Type: application/json" --data-raw $signupBody
Write-Host $signupRaw
$signup = $signupRaw | ConvertFrom-Json
$token = $signup.token
Stop-PF $userPf

$sosPf = Start-PF sos-service 18002 8002
$sosBody = '{"lat":4.0500,"lon":9.7700,"mode":"online"}'
$sosRaw = curl.exe -s -X POST http://localhost:18002/sos -H "Content-Type: application/json" -H "Authorization: Bearer $token" --data-raw $sosBody
Write-Host $sosRaw
$sos = $sosRaw | ConvertFrom-Json
$incident = $sos.incident_id
Start-Sleep -Seconds 10
Write-Host "Notification logs after SOS:"
Receive-Job $logJob -Keep | Select-Object -Last 40

Section "10. Cancel SOS and show responder released"
$cancelRaw = curl.exe -s -X POST "http://localhost:18002/sos/$incident/cancel" -H "Authorization: Bearer $token"
Write-Host $cancelRaw
Start-Sleep -Seconds 8
$dispatchPod = kubectl get pod -n helep -l app.kubernetes.io/name=dispatch-service -o jsonpath="{.items[0].metadata.name}"
Write-Host "Dispatch pod queried: $dispatchPod"
kubectl exec -n helep $dispatchPod -- python -c "import sqlite3; c=sqlite3.connect('/data/dispatch.db'); c.row_factory=sqlite3.Row; print('assignments=', [dict(r) for r in c.execute('select incident_id,responder_id,status from assignments order by created_at desc limit 5')]); print('responders=', [dict(r) for r in c.execute('select id,busy from responders order by id')])"
Stop-PF $sosPf

Section "11. Chaos: delete dispatch pods and prove saga still works"
kubectl delete pod -n helep -l app.kubernetes.io/name=dispatch-service
kubectl rollout status deployment/dispatch-service -n helep --timeout=180s
kubectl get pods -n helep -l app.kubernetes.io/name=dispatch-service
$userPf2 = Start-PF user-service 18101 8001
$phone2 = "+237600" + (Get-Random -Minimum 300000 -Maximum 999999)
$signupBody2 = "{`"phone`":`"$phone2`",`"password`":`"hunter22`",`"role`":`"citizen`"}"
$signupRaw2 = curl.exe -s -X POST http://localhost:18101/signup -H "Content-Type: application/json" --data-raw $signupBody2
Write-Host $signupRaw2
$token2 = ($signupRaw2 | ConvertFrom-Json).token
Stop-PF $userPf2
$sosPf2 = Start-PF sos-service 18102 8002
$sosRaw2 = curl.exe -s -X POST http://localhost:18102/sos -H "Content-Type: application/json" -H "Authorization: Bearer $token2" --data-raw $sosBody
Write-Host $sosRaw2
Stop-PF $sosPf2
Start-Sleep -Seconds 10
$analyticsPf = Start-PF analytics-service 18005 8005
Write-Host "Analytics events after chaos recovery:"
Invoke-RestMethod http://localhost:18005/stats/events | Format-Table -AutoSize
Write-Host "Analytics zones after chaos recovery:"
Invoke-RestMethod http://localhost:18005/stats/zones | Format-Table -AutoSize
Stop-PF $analyticsPf

Section "12. Grafana dashboard / non-zero metrics proof"
Write-Host "Open Grafana and show non-zero HELEP metrics. Use Explore or a dashboard panel with these PromQL queries:"
Write-Host "helep_sos_triggers_total"
Write-Host "helep_dispatch_assigned_total"
Write-Host "helep_notifications_sent_total"
Write-Host "helep_analytics_events_total"
$promPf = Start-PF helep-prometheus 19090 9090
$grafPf = Start-PF helep-grafana 13001 3000
Start-Process "http://localhost:19090/graph?g0.expr=helep_sos_triggers_total&g0.tab=1"
Start-Process "http://localhost:13001"

Section "13. CI/CD pipeline proof"
Write-Host "Local file proof: .github/workflows/ci-cd.yml"
Get-Content .github/workflows/ci-cd.yml | Select-Object -First 80
Write-Host "For a final green run, push this project to GitHub and open Actions. This cannot be made green locally without a remote GitHub run."

Section "Demo proof complete"
Write-Host "Keep OBS recording while you show Prometheus/Grafana, PDFs, and GitHub Actions if available."
Write-Host "Press ENTER when finished to stop log tail and monitoring port-forwards."
Read-Host | Out-Null
Stop-PF $promPf
Stop-PF $grafPf
Stop-Job $logJob -ErrorAction SilentlyContinue | Out-Null
Remove-Job $logJob -Force -ErrorAction SilentlyContinue | Out-Null
