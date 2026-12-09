param(
    [string]$ProjectName = "server-operations-lab-v2",
    [string]$Image = "ghcr.io/google/cadvisor:v0.61.1"
)

$ErrorActionPreference = "Stop"

$containerName = "$ProjectName-cadvisor-host"
$networkName = "${ProjectName}_monitoring"

Write-Host "Checking Docker Engine..."
docker info --format '{{.ServerVersion}}' | Out-Host
if ($LASTEXITCODE -ne 0) {
    throw "Docker Engine is unavailable. Start Docker Desktop and retry."
}

Write-Host "Checking Compose monitoring network: $networkName"
docker network inspect $networkName *> $null
if ($LASTEXITCODE -ne 0) {
    throw "Network '$networkName' does not exist. Start the Compose stack first, then rerun this script."
}

Write-Host "Pulling cAdvisor image: $Image"
docker pull $Image
if ($LASTEXITCODE -ne 0) {
    throw "Failed to pull cAdvisor image '$Image'."
}

Write-Host "Replacing only the dedicated cAdvisor helper container..."
docker rm -f $containerName 2>$null | Out-Null

docker run -d `
    --name $containerName `
    --hostname cadvisor `
    --network $networkName `
    --network-alias cadvisor `
    --restart unless-stopped `
    --privileged `
    --memory 128m `
    --cpus 0.15 `
    --log-driver json-file `
    --log-opt max-size=10m `
    --log-opt max-file=3 `
    --volume "/:/rootfs:ro" `
    --volume "/var/run:/var/run:rw" `
    --volume "/sys:/sys:ro" `
    --volume "/var/lib/docker:/var/lib/docker:ro" `
    --volume "/dev/disk:/dev/disk:ro" `
    --volume "/etc/machine-id:/etc/machine-id:ro" `
    $Image `
    --docker_only=true `
    --housekeeping_interval=15s

if ($LASTEXITCODE -ne 0) {
    throw "Failed to start cAdvisor container '$containerName'."
}

Write-Host ""
Write-Host "cAdvisor launched. Check its health and logs:"
docker ps --filter "name=$containerName"
Write-Host ""
Write-Host "Prometheus scrape target: cadvisor:8080 (job=containers)"
