$ErrorActionPreference = "Continue"
Set-Location "C:\Users\EMMANUEL\DOWNLOADS\ICTU20233726-TAMBI_EMMANUEL_TAMBI-helep"

function Section($name) {
  Write-Host ""
  Write-Host "================ $name ================" -ForegroundColor Cyan
}

Section "HELEP Kubernetes Resources"
kubectl get pods -n helep
kubectl get svc -n helep
kubectl get kafka,kafkanodepool,kafkatopic -n helep
helm list -n helep

Section "Port-forward user-service and sign up citizen"
$userPf = Start-Job -ScriptBlock { kubectl port-forward -n helep svc/user-service 18001:8001 }
Start-Sleep -Seconds 4
$phone = "+237600" + (Get-Random -Minimum 100000 -Maximum 999999)
$response = Invoke-RestMethod -Method POST http://localhost:18001/signup -ContentType "application/json" -Body (@{phone=$phone;password="hunter22";role="citizen"} | ConvertTo-Json)
$response | Format-List
$token = $response.token
Stop-Job $userPf -ErrorAction SilentlyContinue | Out-Null
Remove-Job $userPf -Force -ErrorAction SilentlyContinue | Out-Null

Section "Port-forward sos-service and trigger SOS"
$sosPf = Start-Job -ScriptBlock { kubectl port-forward -n helep svc/sos-service 18002:8002 }
Start-Sleep -Seconds 4
$sos = Invoke-RestMethod -Method POST http://localhost:18002/sos -Headers @{ Authorization = "Bearer $token" } -ContentType "application/json" -Body '{"lat":4.0500,"lon":9.7700,"mode":"online"}'
$sos | Format-List
Stop-Job $sosPf -ErrorAction SilentlyContinue | Out-Null
Remove-Job $sosPf -Force -ErrorAction SilentlyContinue | Out-Null

Section "Wait for Kafka consumers"
Start-Sleep -Seconds 8

Section "Port-forward analytics-service and show stats"
$analyticsPf = Start-Job -ScriptBlock { kubectl port-forward -n helep svc/analytics-service 18005:8005 }
Start-Sleep -Seconds 4
Write-Host "Events:"
Invoke-RestMethod http://localhost:18005/stats/events | Format-Table -AutoSize
Write-Host "Zones:"
Invoke-RestMethod http://localhost:18005/stats/zones | Format-Table -AutoSize
Write-Host "Crime map:"
Invoke-RestMethod http://localhost:18005/stats/crime | Format-Table -AutoSize
Stop-Job $analyticsPf -ErrorAction SilentlyContinue | Out-Null
Remove-Job $analyticsPf -Force -ErrorAction SilentlyContinue | Out-Null

Section "Monitoring URLs"
$promPf = Start-Job -ScriptBlock { kubectl port-forward -n helep svc/helep-prometheus 19090:9090 }
$grafPf = Start-Job -ScriptBlock { kubectl port-forward -n helep svc/helep-grafana 13001:3000 }
Start-Sleep -Seconds 4
Write-Host "Prometheus: http://localhost:19090"
Write-Host "Grafana:    http://localhost:13001  login admin/admin"
Start-Process "http://localhost:19090"
Start-Process "http://localhost:13001"

Section "Deliverable Files"
Get-ChildItem design.pdf,patterns.pdf,SUBMISSION_README.md,DEMO_SCRIPT.md | Select-Object Name,Length,LastWriteTime | Format-Table -AutoSize
Write-Host ""
Write-Host "Demo proof complete. Keep this window and browser pages visible for the recording."
Write-Host "Press ENTER to stop monitoring port-forwards and finish."
Read-Host | Out-Null
Stop-Job $promPf,$grafPf -ErrorAction SilentlyContinue | Out-Null
Remove-Job $promPf,$grafPf -Force -ErrorAction SilentlyContinue | Out-Null
